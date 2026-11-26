import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';

class _FakeBoundaryHandle implements CalendarBoundaryHandle {
  _FakeBoundaryHandle(this.callback);

  final Future<void> Function() callback;
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;

  Future<void> fire() async {
    if (!cancelled) await callback();
  }
}

class _FakeCalendar {
  final handles = <_FakeBoundaryHandle>[];
  final delays = <Duration>[];

  CalendarBoundaryHandle schedule(
    Duration delay,
    Future<void> Function() onBoundary,
  ) {
    delays.add(delay);
    final handle = _FakeBoundaryHandle(onBoundary);
    handles.add(handle);
    return handle;
  }
}

void main() {
  late FocusDatabase database;
  late FocusRepository repository;

  FocusTask task(
    String id, {
    String recurrence = 'daily',
    DateTime? dueAt,
    DateTime? createdAt,
    int completedPomodoros = 0,
    bool isCompleted = false,
  }) => FocusTask(
    id: id,
    title: id,
    recurrence: recurrence,
    dueAt: dueAt,
    createdAt: createdAt ?? dueAt ?? DateTime(2026, 11, 20),
    completedPomodoros: completedPomodoros,
    isCompleted: isCompleted,
  );

  FocusSession session(String id, String taskId, DateTime startedAt) =>
      FocusSession(
        id: id,
        taskId: taskId,
        taskTitle: taskId,
        phase: TimerPhase.focus,
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 25)),
        plannedSeconds: 1500,
        actualSeconds: 1500,
      );

  setUp(() {
    database = FocusDatabase(NativeDatabase.memory());
    repository = FocusRepository(database);
  });
  tearDown(() => database.close());

  test(
    'partial daily occurrence rolls forward once and retains its history',
    () async {
      final priorDay = DateTime(2026, 11, 24, 9);
      await repository.saveTask(task('partial', dueAt: priorDay));
      await repository.completeSession(session('focus-1', 'partial', priorDay));
      await repository.completeSession(
        session('focus-2', 'partial', priorDay.add(const Duration(hours: 1))),
      );

      await repository.rolloverRecurringTasks(
        now: DateTime(2026, 11, 25, 0, 1),
      );
      var tasks = await repository.watchTasks().first;
      final previous = tasks.singleWhere((item) => item.id == 'partial');
      final current = tasks.singleWhere(
        (item) => item.occurrenceKey == '2026-11-25',
      );
      expect(previous.completedPomodoros, 2);
      expect(previous.isCompleted, isFalse);
      expect(current.completedPomodoros, 0);
      expect(current.isCompleted, isFalse);
      expect(current.completedAt, isNull);
      expect(current.seriesId, 'partial');
      expect(current.generatedFromTaskId, 'partial');
      expect(current.id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(current.dueAt, DateTime(2026, 11, 25, 9));

      // A delayed completion from the old timer session remains on the old row.
      await repository.completeSession(
        session(
          'focus-cross-midnight',
          'partial',
          DateTime(2026, 11, 24, 23, 45),
        ),
      );
      tasks = await repository.watchTasks().first;
      expect(
        tasks.singleWhere((item) => item.id == 'partial').completedPomodoros,
        3,
      );
      expect(
        tasks.singleWhere((item) => item.id == current.id).completedPomodoros,
        0,
      );
      expect(
        (await repository.watchSessions().first).map((item) => item.taskId),
        everyElement('partial'),
      );

      // Simulate cold recovery with a new repository over the same database.
      repository = FocusRepository(database);
      await Future.wait([
        repository.rolloverRecurringTasks(now: DateTime(2026, 11, 25, 12)),
        repository.rolloverRecurringTasks(now: DateTime(2026, 11, 25, 12)),
      ]);
      expect(await repository.watchTasks().first, hasLength(2));
      expect(
        await repository.findTaskOccurrenceForDay(
          'partial',
          DateTime(2026, 11, 25),
        ),
        isNotNull,
      );
    },
  );

  test(
    'completed daily task reuses its already generated zero-count successor',
    () async {
      final yesterday = DateTime(2026, 11, 24, 8);
      await repository.saveTask(
        task('completed', dueAt: yesterday, completedPomodoros: 2),
      );
      await repository.setTaskCompleted(
        'completed',
        true,
        now: DateTime(2026, 11, 24, 15),
      );

      await repository.rolloverRecurringTasks(now: DateTime(2026, 11, 25, 1));
      final tasks = await repository.watchTasks().first;
      expect(tasks, hasLength(2));
      final previous = tasks.singleWhere((item) => item.id == 'completed');
      final current = tasks.singleWhere(
        (item) => item.occurrenceKey == '2026-11-25',
      );
      expect(previous.isCompleted, isTrue);
      expect(previous.completedPomodoros, 2);
      expect(current.isCompleted, isFalse);
      expect(current.completedPomodoros, 0);
      expect(current.completedAt, isNull);
    },
  );

  test(
    'missed days are skipped and weekly recurrence resumes on its next day',
    () async {
      await repository.saveTask(
        task(
          'weekly',
          recurrence: 'weekly:4',
          dueAt: DateTime(2026, 11, 20, 10),
        ),
      );

      await repository.rolloverRecurringTasks(now: DateTime(2026, 11, 25, 12));
      var tasks = await repository.watchTasks().first;
      expect(tasks, hasLength(2));
      expect(
        tasks.singleWhere((item) => item.id != 'weekly').occurrenceKey,
        '2026-11-26',
      );

      await repository.rolloverRecurringTasks(now: DateTime(2026, 12, 10, 8));
      tasks = await repository.watchTasks().first;
      expect(tasks, hasLength(3));
      expect(
        tasks.singleWhere((item) => item.occurrenceKey == '2026-12-10').dueAt,
        DateTime(2026, 12, 10, 10),
      );
    },
  );

  test('foreground local midnight schedules rollover and publishes active civil day', () async {
    var now = DateTime(2026, 11, 24, 23, 59);
    final calendar = _FakeCalendar();
    await repository.saveTask(
      task('foreground', dueAt: DateTime(2026, 11, 24, 9)),
    );
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(repository),
        calendarClockProvider.overrideWithValue(() => now),
        calendarBoundarySchedulerProvider.overrideWithValue(calendar.schedule),
      ],
    );
    addTearDown(container.dispose);

    final coordinator = container.read(dailyRecurrenceCoordinatorProvider);
    await coordinator.refresh();
    expect(container.read(activeCivilDayProvider), DateTime(2026, 11, 24));
    expect(calendar.delays.single, const Duration(minutes: 1));

    now = DateTime(2026, 11, 25, 0, 1);
    await calendar.handles.last.fire();
    expect(container.read(activeCivilDayProvider), DateTime(2026, 11, 25));
    expect(
      (await repository.watchTasks().first).any(
        (item) => item.occurrenceKey == '2026-11-25',
      ),
      isTrue,
    );
  });
}
