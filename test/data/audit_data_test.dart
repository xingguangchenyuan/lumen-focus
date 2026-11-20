import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/data/snapshot.dart';

void main() {
  late FocusDatabase database;
  late FocusRepository repository;
  final now = DateTime(2026, 11, 20, 10, 15, 2, 345, 678);
  FocusTask task(String id, {String? parent, String recurrence = ''}) =>
      FocusTask(
        id: id,
        title: id,
        parentId: parent,
        recurrence: recurrence,
        dueAt: DateTime(2026, 11, 20),
        createdAt: now,
      );
  FocusSession record(
    String id, {
    String? taskId,
    List<FocusInterval>? intervals,
    DateTime? start,
    DateTime? end,
    int seconds = 60,
  }) => FocusSession(
    id: id,
    taskId: taskId,
    phase: TimerPhase.focus,
    startedAt: start ?? now,
    endedAt: end ?? now.add(Duration(seconds: seconds)),
    plannedSeconds: seconds,
    actualSeconds: seconds,
    intervals: intervals,
  );

  setUp(() {
    database = FocusDatabase(NativeDatabase.memory());
    repository = FocusRepository(database);
  });
  tearDown(() => database.close());

  test(
    'R1 v1 and v2 allow deep acyclic trees and missing historical parents',
    () async {
      final nodes = [
        for (var i = 0; i < 1500; i++)
          task('node$i', parent: i == 0 ? 'missing' : 'node${i - 1}'),
      ];
      await repository.saveTasks(nodes.reversed.toList());
      final exported = await repository.exportSnapshot();
      expect(exported['version'], 2);
      final decoded = FocusSnapshot.fromJson(exported);
      expect(decoded.tasks, hasLength(1500));
      expect(
        () => FocusSnapshot.fromJson({...exported, 'version': 1}),
        returnsNormally,
      );
      await repository.replaceSnapshot(exported);
      expect(await repository.watchTasks().first, hasLength(1500));
    },
  );

  test(
    'R1 real parent cycles are rejected before writes or replacement',
    () async {
      await repository.saveTasks([task('a'), task('b', parent: 'a')]);
      await expectLater(
        repository.saveTask(task('a', parent: 'b')),
        throwsFormatException,
      );
      expect(
        (await repository.watchTasks().first)
            .firstWhere((item) => item.id == 'a')
            .parentId,
        isNull,
      );
      final backup = await repository.exportSnapshot();
      expect(
        () => repository.replaceSnapshot({
          ...backup,
          'tasks': [task('a', parent: 'a').toJson()],
        }),
        throwsFormatException,
      );
      expect(
        () => repository.replaceSnapshot({
          ...backup,
          'tasks': [
            task('a', parent: 'b').toJson(),
            task('b', parent: 'a').toJson(),
          ],
        }),
        throwsFormatException,
      );
    },
  );

  test('R1 export uses the same semantic validator as import', () async {
    await repository.saveTasks([task('a'), task('b', parent: 'a')]);
    // Simulate corrupt/raw legacy data that bypassed the repository.
    await database.customStatement(
      "UPDATE tasks SET parent_id = 'b' WHERE id = 'a'",
    );
    await expectLater(repository.exportSnapshot(), throwsFormatException);
  });

  test('R2 concurrent completion is idempotent and never invents midnight reminder', () async {
    await repository.saveTask(task('daily', recurrence: 'daily'));
    await Future.wait(
      List.generate(
        8,
        (_) => repository.setTaskCompleted('daily', true, now: now),
      ),
    );
    final all = await repository.watchTasks().first;
    expect(all, hasLength(2));
    final next = all.singleWhere((item) => item.id != 'daily');
    expect(next.isCompleted, false);
    expect(next.dueAt, DateTime(2026, 11, 21));
    expect(next.reminderAt, isNull);
    expect(next.seriesId, 'daily');
    expect(next.occurrenceKey, '2026-11-21');
    expect(next.generatedFromTaskId, 'daily');
    expect(next.generatedFingerprint, matches(RegExp('^[0-9a-f]{64}\$')));
  });

  test(
    'R2 completing undoing and completing again creates only one unused next',
    () async {
      await repository.saveTask(task('daily', recurrence: 'daily'));
      await repository.setTaskCompleted('daily', true, now: now);
      await repository.setTaskCompleted('daily', false, now: now);
      expect(
        await repository.watchTasks().first,
        hasLength(1),
        reason: 'Microsecond creation timestamps must not make an untouched next instance look edited.',
      );
      await repository.setTaskCompleted('daily', true, now: now);
      await repository.setTaskCompleted('daily', true, now: now);
      expect(await repository.watchTasks().first, hasLength(2));
    },
  );

  test('R2 edited next instance is retained and reused even if its text is reverted', () async {
    await repository.saveTask(task('daily', recurrence: 'daily'));
    await repository.setTaskCompleted('daily', true, now: now);
    final next = (await repository.watchTasks().first).singleWhere(
      (item) => item.id != 'daily',
    );
    await repository.saveTask(next.copyWith(note: 'Keep this edit'));
    await repository.saveTask(next.copyWith(note: ''));
    await repository.setTaskCompleted('daily', false, now: now);
    expect(await repository.watchTasks().first, hasLength(2));
    await repository.setTaskCompleted('daily', true, now: now);
    expect(
      (await repository.watchTasks().first)
          .singleWhere((item) => item.id != 'daily')
          .id,
      next.id,
    );
  });

  test('R2 stale edit cannot reopen a completed task or retract its next occurrence', () async {
    final original = task('daily', recurrence: 'daily');
    await repository.saveTask(original);
    await repository.setTaskCompleted('daily', true, now: now);
    await repository.saveTask(original.copyWith(title: 'Edited title'));
    final all = await repository.watchTasks().first;
    expect(all, hasLength(2));
    final completed = all.singleWhere((item) => item.id == 'daily');
    expect(completed.title, 'Edited title');
    expect(completed.isCompleted, isTrue);
    expect(completed.completedAt, isNotNull);
  });

  test('R2 manually rescheduled occurrence produces its successor after its updated due day', () async {
    await repository.saveTask(task('daily', recurrence: 'daily'));
    await repository.setTaskCompleted('daily', true, now: now);
    final next = (await repository.watchTasks().first).singleWhere(
      (item) => item.id != 'daily',
    );
    await repository.saveTask(next.copyWith(dueAt: DateTime(2026, 11, 23)));
    await repository.setTaskCompleted(next.id, true, now: now);
    final last = (await repository.watchTasks().first).singleWhere(
      (item) => item.generatedFromTaskId == next.id,
    );
    expect(last.dueAt, DateTime(2026, 11, 24));
    expect(last.occurrenceKey, '2026-11-24');
  });

  test('R2 manual reorder followed by reversal still protects a generated instance', () async {
    await repository.saveTasks([
      task('daily', recurrence: 'daily'),
      task('other').copyWith(sortOrder: 5),
    ]);
    await repository.setTaskCompleted('daily', true, now: now);
    final next = (await repository.watchTasks().first).singleWhere(
      (item) => item.generatedFromTaskId == 'daily',
    );
    await repository.reorderTasks([next.id, 'daily', 'other']);
    await repository.reorderTasks(['daily', next.id, 'other']);
    await repository.setTaskCompleted('daily', false, now: now);
    expect(
      (await repository.watchTasks().first).any((item) => item.id == next.id),
      isTrue,
    );
    await repository.setTaskCompleted('daily', true, now: now);
    expect(
      (await repository.watchTasks().first).where(
        (item) => item.occurrenceKey == next.occurrenceKey,
      ),
      hasLength(1),
    );
  });

  test(
    'R2 referenced next instances and their records survive completion undo',
    () async {
      await repository.saveTask(task('daily', recurrence: 'daily'));
      await repository.setTaskCompleted('daily', true, now: now);
      final next = (await repository.watchTasks().first).singleWhere(
        (item) => item.id != 'daily',
      );
      await repository.completeSession(record('focus-next', taskId: next.id));
      await repository.setTaskCompleted('daily', false, now: now);
      expect(await repository.watchTasks().first, hasLength(2));
      expect((await repository.watchSessions().first).single.taskId, next.id);
      await repository.setTaskCompleted('daily', true, now: now);
      expect(await repository.watchTasks().first, hasLength(2));
    },
  );

  test(
    'R2 schedules and descendants protect a generated next instance',
    () async {
      await repository.saveTask(task('daily', recurrence: 'daily'));
      await repository.setTaskCompleted('daily', true, now: now);
      final next = (await repository.watchTasks().first).singleWhere(
        (item) => item.id != 'daily',
      );
      await repository.saveSchedule(
        FocusSchedule(
          id: 'plan',
          hour: 9,
          minute: 0,
          weekdays: [1],
          taskId: next.id,
        ),
      );
      await repository.saveTask(task('child', parent: next.id));
      await repository.setTaskCompleted('daily', false, now: now);
      expect(await repository.watchTasks().first, hasLength(3));
      expect((await repository.watchSchedules().first).single.taskId, next.id);
    },
  );

  test('R2 unique series/date index and snapshot validation reject duplicate identity', () async {
    final one = task('a')
        .copyWith(seriesId: 'series', occurrenceKey: '2026-11-20');
    await repository.saveTask(one);
    await expectLater(
      repository.saveTask(
        task('b').copyWith(seriesId: 'series', occurrenceKey: '2026-11-20'),
      ),
      throwsFormatException,
    );
    await expectLater(
      database.customStatement(
        "INSERT INTO tasks SELECT 'raw-copy',title,note,project_id,parent_id,priority,estimated_pomodoros,completed_pomodoros,due_at,reminder_at,recurrence,sort_order,is_completed,completed_at,created_at,series_id,occurrence_key,generated_from_task_id,generated_fingerprint FROM tasks WHERE id='a'",
      ),
      throwsA(
        isA<sqlite.SqliteException>().having(
          (error) => error.message,
          'unique identity',
          contains('UNIQUE constraint failed'),
        ),
      ),
    );
  });

  for (final detach in [false, true]) {
    test(
      'counted session can be ${detach ? 'detached from its task' : 'marked incomplete'} without stale metadata rejection',
      () async {
        await repository.saveTask(task('focus-task'));
        await repository.completeSession(
          record('counted', taskId: 'focus-task'),
        );
        final counted = (await repository.watchSessions().first).single;
        expect(counted.countedForTask, isTrue);
        final edited = detach
            ? counted.copyWith(taskId: null)
            : counted.copyWith(completed: false);
        await repository.saveSession(edited);
        final updated = (await repository.watchSessions().first).single;
        expect(updated.countedForTask, isFalse);
        expect(
          (await repository.watchTasks().first).single.completedPomodoros,
          0,
        );
        if (detach) {
          expect(updated.taskId, isNull);
        } else {
          expect(updated.completed, isFalse);
        }
        await repository.exportSnapshot();
      },
    );
  }

  test(
    'R2 reminder wall time is preserved while an absent reminder stays absent',
    () async {
      await repository.saveTask(
        task(
          'daily',
          recurrence: 'daily',
        ).copyWith(reminderAt: DateTime(2026, 11, 20, 8, 30)),
      );
      await repository.setTaskCompleted('daily', true, now: now);
      final next = (await repository.watchTasks().first).singleWhere(
        (item) => item.id != 'daily',
      );
      expect(next.reminderAt, DateTime(2026, 11, 21, 8, 30));
    },
  );

  test('R3 interval and header microseconds round trip through SQLite and v2 backup', () async {
    final start = now;
    final end = start.add(const Duration(seconds: 60, microseconds: 17));
    final original = record(
      'precise',
      start: start,
      end: end,
      intervals: [FocusInterval(startedAt: start, endedAt: end)],
    );
    await repository.saveSession(original);
    final stored = (await repository.watchSessions().first).single;
    expect(stored.startedAt, start);
    expect(stored.endedAt, end);
    expect(stored.intervals!.single.startedAt, start);
    expect(stored.intervals!.single.endedAt, end);
    final backup = await repository.exportSnapshot();
    await repository.replaceSnapshot(backup);
    final restored = (await repository.watchSessions().first).single;
    expect(restored.endedAt, end);
    expect(restored.intervals!.single.endedAt, end);
  });

  test(
    'R3 invalid overlapping or fabricated intervals cannot replace data',
    () async {
      await repository.saveSession(record('old'));
      final snapshot = await repository.exportSnapshot();
      final invalid = record(
        'bad',
        seconds: 60,
        intervals: [
          FocusInterval(
            startedAt: now,
            endedAt: now.add(const Duration(seconds: 30)),
          ),
          FocusInterval(
            startedAt: now.add(const Duration(seconds: 20)),
            endedAt: now.add(const Duration(seconds: 50)),
          ),
        ],
      );
      await expectLater(repository.saveSession(invalid), throwsFormatException);
      expect(
        () => repository.replaceSnapshot({
          ...snapshot,
          'sessions': [invalid.toJson()],
        }),
        throwsFormatException,
      );
      expect(
        () => repository.replaceSnapshot({
          ...snapshot,
          'sessions': [record('bad', intervals: []).toJson()],
        }),
        throwsFormatException,
      );
      expect((await repository.watchSessions().first).single.id, 'old');
    },
  );

  test('v1 database migration preserves all six tables and explicitly unknown precision', () async {
    final legacy = sqlite.sqlite3.openInMemory();
    _createV1(legacy);
    final upgraded = FocusDatabase(NativeDatabase.opened(legacy));
    final migrated = FocusRepository(upgraded);
    try {
      final old = (await migrated.watchTasks().first).single;
      expect(old.id, 'legacy-task');
      expect(old.note, 'preserve note');
      expect(old.completedPomodoros, 1);
      expect(old.seriesId, isNull);
      final oldSession = (await migrated.watchSessions().first).single;
      expect(oldSession.intervals, isNull);
      expect(oldSession.countedForTask, isTrue);
      expect(await migrated.watchProjects().first, hasLength(1));
      expect(await migrated.watchGoals().first, hasLength(1));
      expect(await migrated.watchSchedules().first, hasLength(1));
      expect(await migrated.watchPresets().first, hasLength(1));
      expect(
        (await upgraded.customSelect('PRAGMA user_version').getSingle())
            .data['user_version'],
        2,
      );
      expect(
        await upgraded
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='index' AND name='tasks_series_occurrence'",
            )
            .get(),
        hasLength(1),
      );
      final exported = await migrated.exportSnapshot();
      expect(exported['version'], 2);
      await migrated.replaceSnapshot({...exported, 'version': 1});
      expect((await migrated.watchSessions().first).single.intervals, isNull);
      await migrated.setTaskCompleted(old.id, true, now: now);
      expect(await migrated.watchTasks().first, hasLength(2));
    } finally {
      await upgraded.close();
    }
  });
}

void _createV1(sqlite.Database db) {
  db.execute('''
    CREATE TABLE tasks (id TEXT NOT NULL PRIMARY KEY,title TEXT NOT NULL,note TEXT NOT NULL,project_id TEXT,parent_id TEXT,priority TEXT NOT NULL,estimated_pomodoros INTEGER NOT NULL,completed_pomodoros INTEGER NOT NULL,due_at INTEGER,reminder_at INTEGER,recurrence TEXT NOT NULL,sort_order INTEGER NOT NULL,is_completed INTEGER NOT NULL,completed_at INTEGER,created_at INTEGER NOT NULL);
    CREATE TABLE projects (id TEXT NOT NULL PRIMARY KEY,name TEXT NOT NULL,color INTEGER NOT NULL,icon TEXT NOT NULL,sort_order INTEGER NOT NULL);
    CREATE TABLE sessions (id TEXT NOT NULL PRIMARY KEY,task_id TEXT,task_title TEXT,project_id TEXT,phase TEXT NOT NULL,started_at INTEGER NOT NULL,ended_at INTEGER NOT NULL,planned_seconds INTEGER NOT NULL,actual_seconds INTEGER NOT NULL,completed INTEGER NOT NULL,note TEXT NOT NULL,rating INTEGER,counted_for_task INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE goals (id TEXT NOT NULL PRIMARY KEY,kind TEXT NOT NULL,target INTEGER NOT NULL,project_id TEXT,enabled INTEGER NOT NULL);
    CREATE TABLE schedules (id TEXT NOT NULL PRIMARY KEY,hour INTEGER NOT NULL,minute INTEGER NOT NULL,weekdays TEXT NOT NULL,task_id TEXT,enabled INTEGER NOT NULL);
    CREATE TABLE presets (id TEXT NOT NULL PRIMARY KEY,name TEXT NOT NULL,focus_minutes INTEGER NOT NULL,short_break_minutes INTEGER NOT NULL,long_break_minutes INTEGER NOT NULL,long_break_every INTEGER NOT NULL);
    INSERT INTO projects VALUES ('legacy-project','Legacy',4288523007,'folder',0);
    INSERT INTO tasks VALUES ('legacy-task','Legacy','preserve note','legacy-project',NULL,'high',4,1,NULL,NULL,'daily',0,0,NULL,1795132800);
    INSERT INTO sessions VALUES ('legacy-session','legacy-task','Legacy','legacy-project','focus',1795132800,1795134300,1500,1500,1,'preserve session',4,1);
    INSERT INTO goals VALUES ('legacy-goal','dailyPomodoros',8,NULL,1);
    INSERT INTO schedules VALUES ('legacy-plan',9,0,'1,2,3,4,5','legacy-task',1);
    INSERT INTO presets VALUES ('legacy-preset','Legacy',25,5,15,4);
    PRAGMA user_version=1;
  ''');
}
