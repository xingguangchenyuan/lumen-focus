import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Injection boundary for foreground-timer tests. Implementations must serialize
/// the complete callback, including every persisted read/write and native call.
abstract interface class AtomicTimerGuard {
  Future<T> run<T>(Future<T> Function() action);
}

/// A process-local cross-engine Android lease, not a file lock. It is explicitly
/// non-reentrant. A native/plugin failure on Android never runs unguarded work.
abstract final class TimerServiceGuard {
  static final Object _activeZone = Object();
  static const AtomicTimerGuard _android = AndroidTimerServiceGuard();
  static const AtomicTimerGuard _direct = _DirectTimerGuard();

  static Future<T> run<T>(
    Future<T> Function() action, {
    AtomicTimerGuard? guard,
  }) {
    final inheritedScope = Zone.current[_activeZone];
    if (inheritedScope is _GuardScope && inheritedScope.active) {
      return Future<T>.error(
        StateError(
          'TimerServiceGuard is not reentrant. Guard only the outer transaction.',
        ),
      );
    }
    final selected =
        guard ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? _android
            : _direct);
    final scope = _GuardScope();
    return runZoned(() async {
      try {
        return await selected.run(action);
      } finally {
        scope.active = false;
      }
    }, zoneValues: {_activeZone: scope});
  }
}

/// Public for MethodChannel mocks; production callers use TimerServiceGuard.run.
final class AndroidTimerServiceGuard implements AtomicTimerGuard {
  const AndroidTimerServiceGuard({
    this.channel = const MethodChannel('lumen_focus/timer_guard'),
  });

  final MethodChannel channel;

  @override
  Future<T> run<T>(Future<T> Function() action) async {
    final String? token;
    try {
      token = await channel.invokeMethod<String>('acquire');
    } on MissingPluginException {
      throw const TimerServiceGuardException('native_guard_unavailable');
    } on PlatformException {
      throw const TimerServiceGuardException('native_guard_acquire_failed');
    }
    if (token == null || token.isEmpty) {
      throw const TimerServiceGuardException('native_guard_invalid_token');
    }
    try {
      return await action();
    } finally {
      final bool? released;
      try {
        released = await channel.invokeMethod<bool>('release', {
          'token': token,
        });
      } on MissingPluginException {
        throw const TimerServiceGuardException(
          'native_guard_release_unavailable',
        );
      } on PlatformException {
        throw const TimerServiceGuardException('native_guard_release_failed');
      }
      if (released != true) {
        throw const TimerServiceGuardException('native_guard_stale_release');
      }
    }
  }
}

final class TimerServiceGuardException implements Exception {
  const TimerServiceGuardException(this.code);
  final String code;
  @override
  String toString() => 'TimerServiceGuardException($code)';
}

final class _GuardScope {
  bool active = true;
}

final class _DirectTimerGuard implements AtomicTimerGuard {
  const _DirectTimerGuard();
  @override
  Future<T> run<T>(Future<T> Function() action) => action();
}
