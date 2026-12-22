import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  testWidgets('empty tasks page fits a narrow 1.3x text viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksProvider.overrideWith(
            (ref) => Stream<List<FocusTask>>.value(const []),
          ),
          projectsProvider.overrideWith(
            (ref) => Stream<List<FocusProject>>.value(const []),
          ),
          sessionsProvider.overrideWith(
            (ref) => Stream<List<FocusSession>>.value(const []),
          ),
          goalsProvider.overrideWith(
            (ref) => Stream<List<FocusGoal>>.value(const []),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: const TasksPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A little breathing room.'), findsOneWidget);
    expect(find.text('Create your first task'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('today overview summarizes only today tasks and goal progress', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1, 23, 55);
    FocusTask task(
      String id, {
      required int estimate,
      DateTime? dueAt,
      String recurrence = '',
      bool completed = false,
      DateTime? completedAt,
    }) => FocusTask(
      id: id,
      title: id,
      createdAt: today,
      estimatedPomodoros: estimate,
      dueAt: dueAt,
      recurrence: recurrence,
      isCompleted: completed,
      completedAt: completedAt,
    );
    FocusSession focusSession(
      String id, {
      required DateTime endedAt,
      bool completed = true,
      TimerPhase phase = TimerPhase.focus,
    }) => FocusSession(
      id: id,
      phase: phase,
      startedAt: endedAt.subtract(const Duration(minutes: 25)),
      endedAt: endedAt,
      plannedSeconds: 1500,
      actualSeconds: 1500,
      completed: completed,
    );

    final tasks = [
      task(
        'recurring-today',
        estimate: 3,
        dueAt: today.add(const Duration(hours: 9)),
        recurrence: 'daily',
      ),
      task('undated-today', estimate: 2),
      task(
        'recurring-tomorrow',
        estimate: 9,
        dueAt: today.add(const Duration(days: 1)),
        recurrence: 'daily',
      ),
      task(
        'done-today',
        estimate: 4,
        dueAt: today,
        completed: true,
        completedAt: today.add(const Duration(hours: 10)),
      ),
    ];
    final sessions = [
      focusSession('done-a', endedAt: today.add(const Duration(hours: 10))),
      focusSession('done-b', endedAt: today.add(const Duration(hours: 11))),
      focusSession(
        'unfinished',
        endedAt: today.add(const Duration(hours: 12)),
        completed: false,
      ),
      focusSession(
        'break',
        endedAt: today.add(const Duration(hours: 12)),
        phase: TimerPhase.shortBreak,
      ),
      focusSession('yesterday', endedAt: yesterday),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksProvider.overrideWith((ref) => Stream.value(tasks)),
          recurringSeriesProvider.overrideWith(
            (ref) => Stream.value(const <RecurringSeries>[]),
          ),
          projectsProvider.overrideWith(
            (ref) => Stream.value(const <FocusProject>[]),
          ),
          sessionsProvider.overrideWith((ref) => Stream.value(sessions)),
          goalsProvider.overrideWith(
            (ref) => Stream.value([
              const FocusGoal(
                id: 'daily-pomodoros',
                kind: GoalKind.dailyPomodoros,
                target: 6,
              ),
              const FocusGoal(
                id: 'disabled-daily-pomodoros',
                kind: GoalKind.dailyPomodoros,
                target: 3,
                enabled: false,
              ),
            ]),
          ),
        ],
        child: const MaterialApp(home: TasksPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('today-load-summary')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('today-load-open-value')))
          .data,
      '2',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('today-load-estimated-value')),
          )
          .data,
      '5',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('today-load-completed-value')),
          )
          .data,
      '2',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('today-load-goal'))).data,
      '2 / 6',
    );
    expect(tester.takeException(), isNull);
  });
}
