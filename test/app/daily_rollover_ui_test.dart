import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/app/lumen_app.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/timer/view/focus_page.dart';

import 'app_smoke_test.dart'
    show AppHarness, QuietReminders, navigateTab, pumpApp;

class _Boundary implements CalendarBoundaryHandle {
  _Boundary(this.callback);
  final Future<void> Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

void main() {
  setUpAll(() => initializeDateFormatting());

  testWidgets(
    'daily progress refreshes through real startup and resume UI',
    (tester) async {
      var now = DateTime(2026, 11, 25, 10);
      var boundaries = <_Boundary>[];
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
        timerStorageKey: jsonEncode(
          const TimerState(
            taskId: 'old-daily',
            taskTitle: 'Read twice',
          ).toJson(),
        ),
      });
      final preferences = await SharedPreferences.getInstance();
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      await tester.runAsync(
        () => repository.saveTask(
          FocusTask(
            id: 'old-daily',
            title: 'Read twice',
            dueAt: DateTime(2026, 11, 24),
            createdAt: DateTime(2026, 11, 24),
            recurrence: 'daily',
            estimatedPomodoros: 2,
            completedPomodoros: 2,
          ),
        ),
      );
      final reminders = QuietReminders();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          databaseProvider.overrideWithValue(database),
          repositoryProvider.overrideWithValue(repository),
          remindersProvider.overrideWithValue(reminders),
          calendarClockProvider.overrideWithValue(() => now),
          calendarBoundarySchedulerProvider.overrideWithValue((_, callback) {
            final boundary = _Boundary(callback);
            boundaries.add(boundary);
            return boundary;
          }),
          timerClockProvider.overrideWithValue(() => now),
          timerEffectsProvider.overrideWithValue(
            CallbackTimerEffects((_, _, _) async {}),
          ),
          timerUiEffectsEnabledProvider.overrideWithValue(false),
        ],
      );
      final harness = AppHarness(container, database, preferences, reminders);
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LumenApp(),
          ),
        );
        await pumpApp(tester);
        final today = await tester.runAsync(
          () => repository.findTaskOccurrenceForDay('old-daily', now),
        );
        expect(today, isNotNull);
        expect(today!.completedPomodoros, 0);
        expect(container.read(timerProvider).taskId, today.id);
        expect(find.text('0/2'), findsOneWidget);
        await navigateTab(tester, 'Tasks');
        expect(find.byKey(ValueKey('task-toggle-${today.id}')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('task-toggle-old-daily')),
          findsNothing,
        );

        now = DateTime(2026, 11, 26, 9);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await pumpApp(tester);
        final resumedDay = await tester.runAsync(
          () => repository.findTaskOccurrenceForDay('old-daily', now),
        );
        expect(resumedDay, isNotNull);
        expect(container.read(activeCivilDayProvider), DateTime(2026, 11, 26));
        expect(
          find.byKey(ValueKey('task-toggle-${resumedDay!.id}')),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('task-toggle-${today.id}')), findsNothing);

        // Viewing an earlier date is a deliberate choice the UI must keep.
        final semantics = tester.ensureSemantics();
        final yesterday = find.bySemanticsLabel(RegExp('November 25, 2026'));
        expect(yesterday, findsOneWidget);
        await tester.tap(yesterday);
        await pumpApp(tester);
        semantics.dispose();
        expect(find.byKey(ValueKey('task-toggle-${today.id}')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('task-toggle-old-daily')),
          findsNothing,
        );

        // The next resume advances the day without resetting history or
        // yanking the list away from the date the user deliberately chose.
        now = DateTime(2026, 11, 27, 9);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await pumpApp(tester);
        expect(container.read(activeCivilDayProvider), DateTime(2026, 11, 27));
        expect(find.byKey(ValueKey('task-toggle-${today.id}')), findsOneWidget);
        final nextDay = await tester.runAsync(
          () => repository.findTaskOccurrenceForDay('old-daily', now),
        );
        expect(nextDay, isNotNull);
        expect(nextDay!.completedPomodoros, 0);
        expect(nextDay.id, isNot(today.id));
        expect(container.read(timerProvider).taskId, nextDay.id);
        final allTasks = await tester.runAsync(
          () => repository.watchTasks().first,
        );
        expect(
          allTasks!.where((task) => task.occurrenceKey == '2026-11-25'),
          hasLength(1),
          reason: 'Crossing a day must not duplicate an existing occurrence',
        );
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );
}
