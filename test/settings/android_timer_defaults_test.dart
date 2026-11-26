import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/settings.dart';

void main() {
  test('a fresh install shows the top capsule instead of the old off default', () {
    expect(const AppSettings().androidTimerDisplay, AndroidTimerDisplayMode.capsule);
    expect(const AppSettings().androidTimerDisplayChosen, isFalse);
    expect(
      AppSettings.fromJson(const {}).androidTimerDisplay,
      AndroidTimerDisplayMode.capsule,
    );
  });

  test('an unstamped legacy off value migrates to the capsule once', () {
    // Every install before this change stored the implicit "off".
    final migrated = AppSettings.fromJson(const {'androidTimerDisplay': 'off'});
    expect(migrated.androidTimerDisplay, AndroidTimerDisplayMode.capsule);
    expect(migrated.androidTimerDisplayChosen, isFalse);
  });

  test('a chosen off is preserved across a save and load cycle', () {
    final chosen = const AppSettings().copyWith(
      androidTimerDisplay: AndroidTimerDisplayMode.off,
      androidTimerDisplayChosen: true,
    );
    final restored = AppSettings.fromJson(chosen.toJson());
    expect(restored.androidTimerDisplay, AndroidTimerDisplayMode.off);
    expect(restored.androidTimerDisplayChosen, isTrue);

    final again = AppSettings.fromJson(restored.toJson());
    expect(again.androidTimerDisplay, AndroidTimerDisplayMode.off);
  });

  test('legacy floating keeps its value without becoming a chosen stamp', () {
    final restored = AppSettings.fromJson(
      const {'androidTimerDisplay': 'floating'},
    );
    expect(restored.androidTimerDisplay, AndroidTimerDisplayMode.floating);
    expect(restored.androidTimerDisplayChosen, isFalse);
  });

  test('unknown or corrupt values fall back to the capsule instead of throwing', () {
    expect(
      AppSettings.fromJson(const {'androidTimerDisplay': 'bogus'}).androidTimerDisplay,
      AndroidTimerDisplayMode.capsule,
    );
    expect(
      AppSettings.fromJson(const {'androidTimerDisplayChosen': 'yes'})
          .androidTimerDisplayChosen,
      isFalse,
    );
  });
}
