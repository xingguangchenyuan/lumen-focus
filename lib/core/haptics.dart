import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The only application entry point for interaction haptics. Read the current
/// preference at event time, including immediately after a settings toggle.
class AppHaptics {
  const AppHaptics(this.isEnabled);
  final bool Function() isEnabled;

  Future<void> _play(Future<void> Function() effect) =>
      isEnabled() ? effect() : Future<void>.value();

  Future<void> selectionClick() => _play(HapticFeedback.selectionClick);
  Future<void> lightImpact() => _play(HapticFeedback.lightImpact);
  Future<void> mediumImpact() => _play(HapticFeedback.mediumImpact);
  Future<void> heavyImpact() => _play(HapticFeedback.heavyImpact);
  Future<void> vibrate() => _play(HapticFeedback.vibrate);
}

class AppHapticsScope extends InheritedWidget {
  const AppHapticsScope({
    super.key,
    required this.haptics,
    required super.child,
  });
  final AppHaptics haptics;

  static AppHaptics of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppHapticsScope>()?.haptics ??
      AppHaptics(() => false);

  @override
  bool updateShouldNotify(AppHapticsScope oldWidget) =>
      haptics != oldWidget.haptics;
}
