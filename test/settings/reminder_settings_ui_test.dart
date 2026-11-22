import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/settings/view/sound_settings_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PermissionPlatform implements TimerNotificationPlatform {
  @override
  bool supported = true;
  ReminderPermissions current = const ReminderPermissions(
    notifications: true,
    exactAlarms: false,
  );
  int permissionFailures = 0;
  int settingsOpens = 0;
  int initializations = 0;

  @override
  Future<ReminderIntent?> initialize(
    void Function(ReminderIntent) onIntent,
  ) async {
    initializations++;
    return null;
  }

  @override
  Future<ReminderPermissions> permissions() async {
    if (permissionFailures > 0) {
      permissionFailures--;
      throw StateError('permission channel unavailable');
    }
    return current;
  }

  @override
  Future<ReminderPermissions> requestPermissions() async => current;

  @override
  Future<ReminderPermissions> requestExactAlarms() async => current;

  @override
  Future<void> openSettings() async {
    settingsOpens++;
  }

  @override
  Future<bool> scheduleTimer(TimerNotificationRequest request) async => true;

  @override
  Future<void> cancelTimer(int id) async {}
}

Future<ProviderContainer> _container(ReminderService reminders) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      remindersProvider.overrideWithValue(reminders),
    ],
  );
}

Widget _app(ProviderContainer container) => UncontrolledProviderScope(
  container: container,
  child: const MaterialApp(
    locale: Locale('en'),
    supportedLocales: [Locale('zh'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(body: SoundSettingsSheet()),
  ),
);

void main() {
  testWidgets('permission read failure is unknown, not unsupported, and settings remain available', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final platform = _PermissionPlatform()..permissionFailures = 1;
    final reminders = ReminderService(platform: platform);
    final container = await _container(reminders);
    addTearDown(() {
      container.dispose();
      reminders.dispose();
    });

    await tester.pumpWidget(_app(container));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Notifications'));
    expect(find.text('Status unknown'), findsNWidgets(2));
    expect(find.text('Unavailable here'), findsNothing);
    expect(platform.initializations, 0);

    await tester.ensureVisible(find.text('System settings'));
    await tester.tap(find.text('System settings'));
    await tester.pumpAndSettle();
    expect(platform.settingsOpens, 1);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
