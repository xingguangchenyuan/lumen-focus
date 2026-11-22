import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/timer_limits.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/timer/providers/timer_state.dart';

void main() {
  test(
    'a single focus session may run for twelve hours; breaks keep their bounds',
    () {
      const configuration = TimerConfiguration(
        focusMinutes: maxFocusMinutes,
        shortBreakMinutes: 999,
        longBreakMinutes: 999,
      );
      expect(configuration.minutesFor(TimerPhase.focus), 12 * 60);
      expect(configuration.minutesFor(TimerPhase.shortBreak), 60);
      expect(configuration.minutesFor(TimerPhase.longBreak), 120);
      expect(maxMinutesForPhase(TimerPhase.focus), 12 * 60);
      expect(maxMinutesForPhase(TimerPhase.shortBreak), 60);
      expect(maxMinutesForPhase(TimerPhase.longBreak), 120);
    },
  );

  test('twelve hour focus survives a settings round trip', () {
    final restored = AppSettings.fromJson(
      const AppSettings(focusMinutes: 12 * 60).toJson(),
    );
    expect(restored.focusMinutes, 12 * 60);
    expect(
      AppSettings.fromJson(const {'focusMinutes': 721}).focusMinutes,
      12 * 60,
      reason: 'Values above the ceiling clamp instead of persisting.',
    );
  });

  test('glass opacity is persisted and defaults to the original look', () {
    const defaults = AppSettings();
    expect(defaults.glassOpacity, 1);
    final restored = AppSettings.fromJson(
      defaults.copyWith(glassOpacity: .45).toJson(),
    );
    expect(restored.glassOpacity, closeTo(.45, 1e-9));
    expect(
      AppSettings.fromJson(const {'glassOpacity': .01}).glassOpacity,
      .2,
      reason: 'Panels never become fully invisible.',
    );
  });
}
