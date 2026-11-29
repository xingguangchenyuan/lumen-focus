import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/goals/view/goal_editors.dart';
import 'package:lumen_focus/features/goals/view/goals_sheet.dart';
import 'package:lumen_focus/features/goals/widgets/goal_celebration_host.dart';
import 'package:lumen_focus/features/stats/providers/stats_calculations.dart';
import 'package:lumen_focus/features/stats/view/record_editor.dart';
import 'package:lumen_focus/features/stats/view/stats_page.dart';
import 'package:lumen_focus/features/stats/widgets/focus_timeline.dart';
import 'package:lumen_focus/features/stats/widgets/stats_charts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryRepository extends Fake implements FocusRepository {
  List<FocusSession> sessions = [];
  List<FocusTask> tasks = [];
  List<FocusProject> projects = [];
  List<FocusGoal> goals = [];
  List<FocusSchedule> schedules = [];
  final changes = StreamController<List<FocusSession>>.broadcast();
  final goalChanges = StreamController<List<FocusGoal>>.broadcast();
  final scheduleChanges = StreamController<List<FocusSchedule>>.broadcast();
  FocusSession? savedSession;
  FocusSession? restoredSession;

  @override
  Future<({List<FocusSession> sessions, List<FocusGoal> goals})>
  readGoalState() async => (sessions: List.of(sessions), goals: List.of(goals));

  @override
  Stream<List<FocusSession>> watchSessions() async* {
    yield sessions;
    yield* changes.stream;
  }

  @override
  Stream<List<FocusGoal>> watchGoals() async* {
    yield goals;
    yield* goalChanges.stream;
  }

  @override
  Stream<List<FocusSchedule>> watchSchedules() async* {
    yield schedules;
    yield* scheduleChanges.stream;
  }

  @override
  Stream<List<FocusTask>> watchTasks() => Stream.value(tasks);
  @override
  Stream<List<FocusProject>> watchProjects() => Stream.value(projects);
  @override
  Future<void> saveSession(FocusSession session) async {
    savedSession = session;
    sessions = [...sessions.where((item) => item.id != session.id), session];
    changes.add(sessions);
  }

  @override
  Future<void> deleteSession(String id) async {
    sessions = sessions.where((session) => session.id != id).toList();
    changes.add(sessions);
  }

  @override
  Future<void> restoreSession(FocusSession session) async {
    restoredSession = session;
    await saveSession(session);
  }

  @override
  Future<void> saveGoal(FocusGoal goal) async {
    goals = [...goals.where((item) => item.id != goal.id), goal];
    goalChanges.add(goals);
  }

  @override
  Future<void> deleteGoal(String id) async {
    goals = goals.where((goal) => goal.id != id).toList();
    goalChanges.add(goals);
  }

  @override
  Future<void> saveSchedule(FocusSchedule schedule) async {
    schedules = [
      ...schedules.where((item) => item.id != schedule.id),
      schedule,
    ];
    scheduleChanges.add(schedules);
  }

  @override
  Future<void> deleteSchedule(String id) async {
    schedules = schedules.where((schedule) => schedule.id != id).toList();
    scheduleChanges.add(schedules);
  }

  Future<void> close() async {
    await changes.close();
    await goalChanges.close();
    await scheduleChanges.close();
  }
}

FocusSession makeSession({
  bool counted = false,
  DateTime? start,
  int seconds = 1500,
}) {
  final now = DateTime.now();
  final beginning =
      start ?? DateTime(now.year, now.month, now.day, 7, 0, 13, 17);
  return FocusSession(
    id: 'test-record',
    phase: TimerPhase.focus,
    startedAt: beginning,
    endedAt: beginning.add(Duration(seconds: seconds)),
    plannedSeconds: seconds,
    actualSeconds: seconds,
    taskId: counted ? 'task' : null,
    taskTitle: 'Read a chapter',
    countedForTask: counted,
    note: 'Original note',
  );
}

Future<void> mount(
  WidgetTester tester,
  Widget child,
  MemoryRepository repository,
  SharedPreferences preferences, {
  double scale = 1.3,
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repository),
        preferencesProvider.overrideWithValue(preferences),
      ],
      child: MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFFE9A18C),
        ),
        locale: const Locale('en'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late MemoryRepository repository;
  late SharedPreferences preferences;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    repository = MemoryRepository();
  });
  tearDown(() {
    unawaited(repository.close());
  });

  testWidgets(
    'stats render at 360px and 1.3 text scale in dark and light themes',
    (tester) async {
      repository.sessions = [makeSession()];
      final originalErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        FlutterError.dumpErrorToConsole(details, forceReport: true);
        originalErrorHandler?.call(details);
      };
      addTearDown(() => FlutterError.onError = originalErrorHandler);
      await mount(tester, const StatsPage(), repository, preferences);
      expect(find.text('Time, well spent.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).first, const Offset(0, -750));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await mount(
        tester,
        const StatsPage(),
        repository,
        preferences,
        brightness: Brightness.light,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'group legend and ring show task durations and return to overview',
    (tester) async {
      const project = FocusProject(id: 'group', name: 'Writing');
      final tasks = [
        FocusTask(id: 'task-a', title: 'Draft', createdAt: DateTime(2026)),
        FocusTask(id: 'task-b', title: 'Draft', createdAt: DateTime(2026)),
      ];
      const details = [
        TaskShare(taskId: 'task-a', title: 'Draft', seconds: 600),
        TaskShare(taskId: 'task-b', title: 'Draft', seconds: 450),
        TaskShare(taskId: 'deleted-task', title: 'Saved title', seconds: 300),
        TaskShare(taskId: null, title: null, seconds: 150),
      ];
      var selected = false;
      String? selectedId;
      await mount(
        tester,
        StatefulBuilder(
          builder: (context, setState) => ProjectShareChart(
            shares: const [ProjectShare(projectId: 'group', seconds: 1500)],
            projects: const [project],
            taskShares: selected ? details : const [],
            tasks: tasks,
            tasksLoaded: true,
            projectsLoaded: true,
            selectedId: selectedId,
            hasSelection: selected,
            onSelected: (id) => setState(() {
              selected = true;
              selectedId = id;
            }),
            onBack: () => setState(() => selected = false),
          ),
        ),
        repository,
        preferences,
      );

      expect(
        find.text('Tap a group slice or legend to view task time'),
        findsOneWidget,
      );
      await tester.tap(find.text('Writing'));
      await tester.pumpAndSettle();
      expect(find.text('Draft'), findsNWidgets(2));
      expect(find.text('Saved title'), findsOneWidget);
      expect(find.text('Deleted task'), findsOneWidget);
      expect(find.text('Unassigned'), findsOneWidget);
      expect(find.byKey(const ValueKey('task-share:task-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('task-share:task-b')), findsOneWidget);

      await tester.tap(find.byTooltip('Back to group overview'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tap a group slice or legend to view task time'),
        findsOneWidget,
      );

      final pie = tester.getRect(find.byType(PieChart));
      await tester.tapAt(Offset(pie.center.dx + 50, pie.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Draft'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'editing a note preserves exact timestamps and counted-for-task metadata',
    (tester) async {
      // Keep this fixture in the past even when the suite runs before 07:00.
      final source = makeSession(
        counted: true,
        seconds: 1559,
        start: DateTime.now().subtract(const Duration(days: 1)),
      );
      final original = source.copyWith(
        endedAt: source.endedAt.add(const Duration(minutes: 10)),
        intervals: [
          FocusInterval(
            startedAt: source.startedAt,
            endedAt: source.startedAt.add(const Duration(minutes: 10)),
          ),
          FocusInterval(
            startedAt: source.startedAt.add(const Duration(minutes: 20)),
            endedAt: source.endedAt.add(const Duration(minutes: 10)),
          ),
        ],
      );
      repository.sessions = [original];
      await mount(
        tester,
        RecordEditor(session: original),
        repository,
        preferences,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Note'),
        'Updated note',
      );
      await tester.ensureVisible(find.text('Save record'));
      await tester.tap(find.text('Save record'));
      await tester.pumpAndSettle();
      expect(repository.savedSession?.note, 'Updated note');
      expect(repository.savedSession?.countedForTask, isTrue);
      expect(repository.savedSession?.startedAt, original.startedAt);
      expect(repository.savedSession?.endedAt, original.endedAt);
      expect(repository.savedSession?.actualSeconds, original.actualSeconds);
      expect(
        repository.savedSession?.intervals?.map((part) => part.toJson()),
        original.intervals!.map((part) => part.toJson()),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('note-only edits preserve unknown timing in legacy records', (
    tester,
  ) async {
    final original = makeSession(
      start: DateTime.now().subtract(const Duration(days: 1)),
    ).copyWith(intervals: null);
    await mount(
      tester,
      RecordEditor(session: original),
      repository,
      preferences,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Note'),
      'Legacy note',
    );
    await tester.ensureVisible(find.text('Save record'));
    await tester.tap(find.text('Save record'));
    await tester.pumpAndSettle();
    expect(repository.savedSession!.intervals, isNull);
    expect(repository.savedSession!.actualSeconds, original.actualSeconds);
    expect(repository.savedSession!.startedAt, original.startedAt);
    expect(repository.savedSession!.endedAt, original.endedAt);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual records are saved without tallying an associated task', (
    tester,
  ) async {
    await mount(
      tester,
      RecordEditor(
        initialDate: DateTime.now().subtract(const Duration(days: 1)),
      ),
      repository,
      preferences,
    );
    await tester.ensureVisible(find.text('Save record'));
    await tester.tap(find.text('Save record'));
    await tester.pumpAndSettle();
    expect(repository.savedSession?.actualSeconds, 1500);
    expect(repository.savedSession?.intervals, hasLength(1));
    expect(
      repository.savedSession!.intervals!.single.startedAt,
      repository.savedSession!.startedAt,
    );
    expect(repository.savedSession!.intervals!.single.duration.inSeconds, 1500);
    expect(repository.savedSession?.countedForTask, isFalse);
    expect(repository.savedSession?.completed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'explicit manual duration edit replaces unknown timing with one bounded continuous segment',
    (tester) async {
      final day = DateTime.now().subtract(const Duration(days: 1));
      final start = DateTime(day.year, day.month, day.day, 10);
      final original = makeSession(start: start)
          .copyWith(endedAt: start.add(const Duration(hours: 1)));
      await mount(
        tester,
        RecordEditor(session: original),
        repository,
        preferences,
      );
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.ensureVisible(find.text('Save record'));
      await tester.tap(find.text('Save record'));
      await tester.pumpAndSettle();
      final saved = repository.savedSession!;
      expect(saved.actualSeconds, 600);
      expect(saved.startedAt, original.startedAt);
      expect(saved.endedAt, original.endedAt);
      expect(saved.intervals, hasLength(1));
      expect(saved.intervals!.single.startedAt, start);
      expect(
        saved.intervals!.single.endedAt,
        start.add(const Duration(minutes: 10)),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('record swipe deletion uses repository restore for undo', (
    tester,
  ) async {
    final original = makeSession(counted: true);
    repository.sessions = [original];
    await mount(
      tester,
      Consumer(
        builder: (context, ref, _) {
          final sessions =
              ref.watch(sessionsProvider).asData?.value ?? <FocusSession>[];
          return ListView(
            children: sessions
                .map((session) => FocusRecordTile(session: session))
                .toList(),
          );
        },
      ),
      repository,
      preferences,
    );
    await tester.drag(find.byType(FocusRecordTile), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repository.sessions, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.restoredSession?.countedForTask, isTrue);
    expect(repository.sessions.single.id, original.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('goals and badge sheets open accessibly with no seeded goal', (
    tester,
  ) async {
    final originalErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      FlutterError.dumpErrorToConsole(details, forceReport: true);
      originalErrorHandler?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalErrorHandler);
    await mount(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showGoalsSheet(context),
            child: const Text('Open'),
          ),
        ),
      ),
      repository,
      preferences,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Start with one small goal'), findsOneWidget);
    await tester.tap(find.text('Schedules'));
    await tester.pumpAndSettle();
    expect(find.text('Put focus on your calendar'), findsOneWidget);
    await tester.tap(find.text('Badges'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 8 badges earned'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('record calendar expands and preserves accessible layout', (
    tester,
  ) async {
    final original = makeSession();
    await mount(
      tester,
      RecordEditor(session: original),
      repository,
      preferences,
    );
    await tester.tap(find.byIcon(Icons.calendar_month_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Mon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('goal editor saves only valid positive targets', (tester) async {
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showGoalEditor(context),
          child: const Text('Open goal'),
        ),
      ),
      repository,
      preferences,
    );
    await tester.tap(find.text('Open goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Target'), '0');
    await tester.ensureVisible(find.text('Save goal'));
    await tester.tap(find.text('Save goal'));
    await tester.pumpAndSettle();
    expect(repository.goals, isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Target'), '6');
    await tester.ensureVisible(find.text('Save goal'));
    await tester.tap(find.text('Save goal'));
    await tester.pumpAndSettle();
    expect(repository.goals.single.target, 6);
    expect(repository.goals.single.kind, GoalKind.dailyPomodoros);
    expect(tester.takeException(), isNull);
  });

  testWidgets('schedule editor saves weekday recurrence and time', (
    tester,
  ) async {
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showScheduleEditor(context),
          child: const Text('Open schedule'),
        ),
      ),
      repository,
      preferences,
    );
    await tester.tap(find.text('Open schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('09:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekdays'));
    await tester.ensureVisible(find.text('Save schedule'));
    await tester.tap(find.text('Save schedule'));
    await tester.pumpAndSettle();
    expect(repository.schedules.single.weekdays, [1, 2, 3, 4, 5]);
    expect(repository.schedules.single.hour, 9);
    expect(repository.schedules.single.minute, 0);
    expect(repository.schedules.single.enabled, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'daily goal celebration persists once and does not replay on remount',
    (tester) async {
      repository.sessions = [makeSession()];
      repository.goals = [
        const FocusGoal(id: 'daily', kind: GoalKind.dailyPomodoros, target: 1),
      ];
      await mount(
        tester,
        const GoalCelebrationHost(child: Center(child: Text('Focus shell'))),
        repository,
        preferences,
      );
      expect(find.text("Today's goal,\nbeautifully done."), findsOneWidget);
      expect(preferences.getStringList('goal_badges'), contains('daily-goal'));
      await tester.tap(find.text('Take a moment to enjoy it'));
      await tester.pumpAndSettle();
      expect(find.text("Today's goal,\nbeautifully done."), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await mount(
        tester,
        const GoalCelebrationHost(child: Center(child: Text('Focus shell'))),
        repository,
        preferences,
      );
      expect(find.text("Today's goal,\nbeautifully done."), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
