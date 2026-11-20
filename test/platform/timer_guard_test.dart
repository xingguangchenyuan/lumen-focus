import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_timer_guard/lumen_timer_guard.dart';

final class _FakeGuard implements AtomicTimerGuard {
  int entries = 0;
  int exits = 0;
  @override
  Future<T> run<T>(Future<T> Function() action) async {
    entries++;
    try {
      return await action();
    } finally {
      exits++;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('lumen_focus/timer_guard');
  const native = AndroidTimerServiceGuard(channel: channel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('non-Android default runs directly without a native channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(await TimerServiceGuard.run(() async => 7), 7);
  });

  test(
    'injected AtomicTimerGuard retains result and finally semantics',
    () async {
      final fake = _FakeGuard();
      expect(await TimerServiceGuard.run(() async => 'ok', guard: fake), 'ok');
      expect(fake.entries, 1);
      expect(fake.exits, 1);
    },
  );

  test(
    'native lease spans the entire callback then releases its token',
    () async {
      final events = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        events.add(call.method);
        if (call.method == 'acquire') return 'lease-1';
        expect(call.arguments, {'token': 'lease-1'});
        return true;
      });
      final value = await TimerServiceGuard.run(() async {
        events.add('read');
        await Future<void>.delayed(Duration.zero);
        events.add('write');
        return 42;
      }, guard: native);
      expect(value, 42);
      expect(events, ['acquire', 'read', 'write', 'release']);
    },
  );

  test('callback failure still releases the native token', () async {
    final events = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      events.add(call.method);
      return call.method == 'acquire' ? 'lease-error' : true;
    });
    await expectLater(
      TimerServiceGuard.run<void>(() async {
        throw StateError('work failed');
      }, guard: native),
      throwsStateError,
    );
    expect(events, ['acquire', 'release']);
  });

  test(
    'Android missing-plugin failure never executes unguarded work',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var invoked = false;
      await expectLater(
        TimerServiceGuard.run(() async {
          invoked = true;
        }),
        throwsA(isA<TimerServiceGuardException>()),
      );
      expect(invoked, isFalse);
    },
  );

  test('acquire errors and malformed tokens fail closed', () async {
    var invoked = false;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    await expectLater(
      TimerServiceGuard.run(() async {
        invoked = true;
      }, guard: native),
      throwsA(isA<TimerServiceGuardException>()),
    );
    expect(invoked, isFalse);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'engine_detached');
    });
    await expectLater(
      TimerServiceGuard.run(() async {
        invoked = true;
      }, guard: native),
      throwsA(isA<TimerServiceGuardException>()),
    );
    expect(invoked, isFalse);
  });

  test(
    'stale releases surface failure without retrying or inflating a permit',
    () async {
      var releases = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'acquire') return 'stale-lease';
        releases++;
        return false;
      });
      await expectLater(
        TimerServiceGuard.run(() async => 1, guard: native),
        throwsA(isA<TimerServiceGuardException>()),
      );
      expect(releases, 1);
    },
  );

  test(
    'callback captured inside an ended guard can acquire a new lease',
    () async {
      final fake = _FakeGuard();
      late Future<int> Function() later;
      await TimerServiceGuard.run(() async {
        later = Zone.current.bindCallback(
          () => TimerServiceGuard.run(() async => 9, guard: fake),
        );
      }, guard: fake);
      expect(await later(), 9);
      expect(fake.entries, 2);
      expect(fake.exits, 2);
    },
  );

  test(
    'nested acquisition is rejected as non-reentrant without waiting',
    () async {
      final events = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        events.add(call.method);
        return call.method == 'acquire' ? 'outer' : true;
      });
      await expectLater(
        TimerServiceGuard.run(() async {
          await TimerServiceGuard.run(() async => 1, guard: native);
        }, guard: native),
        throwsStateError,
      );
      expect(events, ['acquire', 'release']);
    },
  );
}
