import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/app/lumen_app.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/recurring_reminders.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/timer/view/focus_page.dart'
    show timerUiEffectsEnabledProvider;

import 'app_smoke_test.dart' show QuietReminders, pumpApp;

/// A notification response must resolve the series/date identity through the
/// repository; this fake keeps the widget zone free of database futures.
class _ClickRepository extends FocusRepository {
  _ClickRepository(this.occurrence)
    : super(FocusDatabase(NativeDatabase.memory()));

  final FocusTask? occurrence;
  final ensured = <({String seriesId, String day})>[];

  @override
  Future<FocusTask?> ensureSeriesOccurrenceForDay(
    String seriesId,
    DateTime day,
  ) async {
    ensured.add((seriesId: seriesId, day: day.toIso8601String()));
    return occurrence;
  }
}

class _Harness {
  _Harness(this.container, this.database, this.repository, this.reminders);
  final ProviderContainer container;
  final FocusDatabase database;
  final _ClickRepository repository;
  final QuietReminders reminders;
}

Future<_Harness> _open(WidgetTester tester, FocusTask? occurrence) async {
  SharedPreferences.setMockInitialValues({
    settingsKey: jsonEncode(
      const AppSettings(
        onboarded: true,
        locale: 'en',
        vibration: false,
        followWallpaper: false,
        focusWallpaper: WallpaperChoice(kind: WallpaperKind.solid),
        restWallpaper: WallpaperChoice(kind: WallpaperKind.solid),
      ).toJson(),
    ),
  });
  final preferences = await SharedPreferences.getInstance();
  final database = FocusDatabase(NativeDatabase.memory());
  final repository = _ClickRepository(occurrence);
  final reminders = QuietReminders();
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      databaseProvider.overrideWithValue(database),
      repositoryProvider.overrideWithValue(repository),
      // The click path re-reads the task stream before selecting the instance.
      tasksProvider.overrideWith(
        (ref) => Stream.value(
          occurrence == null ? const <FocusTask>[] : <FocusTask>[occurrence],
        ),
      ),
      remindersProvider.overrideWithValue(reminders),
      timerEffectsProvider.overrideWithValue(
        CallbackTimerEffects((_, _, _) async {}),
      ),
      timerUiEffectsEnabledProvider.overrideWithValue(false),
    ],
  );
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const LumenApp()),
  );
  await pumpApp(tester);
  return _Harness(container, database, repository, reminders);
}

Future<void> _close(WidgetTester tester, _Harness harness) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.runAsync(() async {
    harness.container.dispose();
    await harness.database.close().timeout(const Duration(seconds: 5));
    await harness.reminders.controller.close();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting());

  final occurrence = FocusTask(
    id: 'instance-1',
    title: 'Read by reminder',
    createdAt: DateTime(2026, 11, 25),
    dueAt: DateTime(2026, 11, 25, 9),
    seriesId: 'native-series',
    occurrenceKey: '2026-11-25',
    recurrence: 'daily',
  );

  testWidgets(
    'notification tap resolves the series occurrence and selects it',
    (tester) async {
      final harness = await _open(tester, occurrence);
      try {
        harness.reminders.controller.add(
          ReminderIntent(
            kind: ReminderIntentKind.showFocus,
            seriesId: 'native-series',
            occurrenceKey: '2026-11-25',
            origin: ReminderIntentOrigin.notificationResponse,
          ),
        );
        await pumpApp(tester);
        expect(harness.repository.ensured, hasLength(1));
        expect(harness.repository.ensured.single.seriesId, 'native-series');
        expect(
          harness.repository.ensured.single.day.substring(0, 10),
          '2026-11-25',
        );
        expect(harness.container.read(timerProvider).taskId, 'instance-1');
        expect(tester.takeException(), isNull);
      } finally {
        await _close(tester, harness);
      }
    },
  );

  testWidgets('a stale notification for a deleted occurrence selects nothing', (
    tester,
  ) async {
    final harness = await _open(tester, null);
    try {
      harness.reminders.controller.add(
        ReminderIntent(
          kind: ReminderIntentKind.showFocus,
          seriesId: 'deleted-series',
          occurrenceKey: '2026-11-25',
          origin: ReminderIntentOrigin.notificationResponse,
        ),
      );
      await pumpApp(tester);
      expect(harness.repository.ensured, hasLength(1));
      expect(harness.container.read(timerProvider).taskId, isNull);
      expect(tester.takeException(), isNull);
    } finally {
      await _close(tester, harness);
    }
  });

  test('series click path materializes a real occurrence and rejects deleted dates', () async {
    final database = FocusDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = FocusRepository(database);
    final day = DateTime(2026, 11, 25, 8);
    await repository.saveTask(
      FocusTask(
        id: 'daily',
        title: 'Daily reminder',
        createdAt: day,
        dueAt: DateTime(2026, 11, 25),
        reminderAt: DateTime(2026, 11, 25, 9),
        recurrence: 'daily',
      ),
    );
    final created = await repository.ensureSeriesOccurrenceForDay('daily', day);
    expect(created, isNotNull);
    expect(created!.occurrenceKey, civilReminderDate(day));
    expect(created.seriesId, 'daily');
    // A second click reuses the same instance instead of duplicating it.
    final again = await repository.ensureSeriesOccurrenceForDay('daily', day);
    expect(again!.id, created.id);
    expect(
      (await repository.watchTasks().first).where(
        (task) => task.occurrenceKey == civilReminderDate(day),
      ),
      hasLength(1),
    );
    // Deleting that occurrence leaves a durable marker: a late notification
    // must not resurrect it.
    await repository.deleteTask(created.id);
    expect(await repository.ensureSeriesOccurrenceForDay('daily', day), isNull);
    expect(
      (await repository.watchTasks().first).where(
        (task) => task.occurrenceKey == civilReminderDate(day),
      ),
      isEmpty,
    );
  });
}
