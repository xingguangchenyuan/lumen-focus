import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android-only display channel, separate from the timer and notification ports.
abstract final class AndroidTimerDisplay {
  static const _channel = MethodChannel('lumen_focus/timer_display');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> canDrawOverlays() async {
    if (!supported) return false;
    final allowed = await _channel.invokeMethod<bool>('canDrawOverlays');
    if (allowed == null) throw StateError('Overlay permission is unknown');
    return allowed;
  }

  static Future<void> openOverlaySettings() => supported
      ? _channel.invokeMethod<void>('openOverlaySettings')
      : Future<void>.value();

  /// Bring the existing Android task forward. The native SHOW_FOCUS extra is
  /// handled by MainActivity; a Flutter startup route would create a second
  /// navigation path on a cold launch instead of resuming the current timer.
  static Future<void> openFocus() => supported
      ? _channel.invokeMethod<void>('openFocus')
      : Future<void>.value();

  static Future<bool> sync(Map<String, dynamic> snapshot) async {
    if (!supported) return false;
    try {
      await _channel.invokeMethod<void>('sync', snapshot);
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Publish the current durable timer projection to Android's home widget.
  /// The native plugin stores this in its own app-private preferences so the
  /// system can render after a process restart without starting a Flutter engine.
  static Future<bool> syncWidget(Map<String, dynamic> snapshot) async {
    if (!supported) return false;
    try {
      await _channel.invokeMethod<void>('syncWidget', snapshot);
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static void setControlHandler(
    Future<void> Function(Map<Object?, Object?>)? handler,
  ) {
    if (!supported) return;
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              final data = call.arguments;
              if (call.method == 'control' && data is Map<Object?, Object?>) {
                await handler(data);
              }
            },
    );
  }
}
