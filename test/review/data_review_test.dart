// Independent second-review probes. Lead runs this serially; reviewer did not
// execute Flutter/Gradle or mutate production code/original evidence.
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/core/data_mutation_gate.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/data/snapshot.dart';
import 'package:lumen_focus/features/goals/providers/goal_progress.dart';
import 'package:lumen_focus/features/goals/widgets/goal_celebration_host.dart';
import 'package:lumen_focus/features/settings/providers/backup_service.dart';
import 'package:lumen_focus/features/settings/providers/backup_codec.dart';
import 'package:lumen_focus/features/settings/providers/backup_recovery.dart';
import 'package:lumen_focus/features/stats/providers/stats_calculations.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R1: long acyclic ancestry ending in a missing parent round-trips', () {
    final created = DateTime.utc(2026, 11, 20, 0, 0, 0, 123, 456);
    final tasks = <FocusTask>[
      for (var i = 0; i < 2048; i++)
        FocusTask(
          id: 'n$i',
          title: 'Node $i',
          createdAt: created,
          parentId: i == 2047 ? 'historical-deleted' : 'n${i + 1}',
        ),
    ];
    final source = FocusSnapshot(
      tasks: tasks,
      projects: const [],
      sessions: const [],
      goals: const [],
      schedules: const [],
      presets: const [],
    );
    final restored = FocusSnapshot.fromJson(source.toJson());
    expect(restored.tasks.length, 2048);
    expect(restored.tasks.last.parentId, 'historical-deleted');
    expect(
      restored.tasks.first.createdAt.microsecondsSinceEpoch,
      created.microsecondsSinceEpoch,
    );
    expect(restored.toJson(), source.toJson());
    expect(
      () => validateTasks([
        tasks.first.copyWith(parentId: 'n1'),
        tasks[1].copyWith(parentId: 'n0'),
      ]),
      throwsFormatException,
    );
  });

  test(
    'R1: an invalid batch must leave earlier candidates unmodified',
    () async {
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      addTearDown(database.close);
      final stamp = DateTime(2026, 11, 20);
      await repository.saveTasks([
        FocusTask(id: 'a', title: 'Before A', createdAt: stamp),
        FocusTask(id: 'b', title: 'Before B', createdAt: stamp),
      ]);
      await expectLater(
        repository.saveTasks([
          FocusTask(
            id: 'a',
            title: 'Changed A',
            createdAt: stamp,
            parentId: 'b',
          ),
          FocusTask(
            id: 'b',
            title: 'Changed B',
            createdAt: stamp,
            parentId: 'a',
          ),
        ]),
        throwsFormatException,
      );
      final rows = await repository.watchTasks().first;
      expect(
        {for (final task in rows) task.id: task.title},
        {'a': 'Before A', 'b': 'Before B'},
      );
      expect(rows.every((task) => task.parentId == null), isTrue);
    },
  );

  test(
    'R2: an instance used then having its record removed is retained on undo',
    () async {
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      addTearDown(database.close);
      final stamp = DateTime(2026, 11, 20, 9);
      await repository.saveTask(
        FocusTask(
          id: 'daily',
          title: 'Daily',
          createdAt: stamp,
          dueAt: stamp,
          recurrence: 'daily',
        ),
      );
      await repository.setTaskCompleted('daily', true, now: stamp);
      final next = (await repository.watchTasks().first).singleWhere(
        (task) => task.id != 'daily',
      );
      expect(next.reminderAt, isNull);
      await repository.saveSession(
        FocusSession(
          id: 'used-once',
          phase: TimerPhase.focus,
          startedAt: stamp,
          endedAt: stamp.add(const Duration(seconds: 1)),
          plannedSeconds: 60,
          actualSeconds: 1,
          taskId: next.id,
          completed: false,
        ),
      );
      await repository.deleteSession('used-once');
      await repository.setTaskCompleted('daily', false, now: stamp);
      expect(
        (await repository.watchTasks().first).map((task) => task.id),
        contains(next.id),
      );
      await repository.setTaskCompleted('daily', true, now: stamp);
      final occurrences = (await repository.watchTasks().first)
          .where((task) => task.occurrenceKey == '2026-11-21')
          .toList();
      expect(occurrences.single.id, next.id);
    },
  );

  test(
    'R3: SQLite keeps exact header/segment microseconds and v1 stays unknown',
    () async {
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      addTearDown(database.close);
      final start = DateTime.utc(2026, 11, 19, 23, 59, 59, 500, 123);
      final cut = start.add(const Duration(microseconds: 600000));
      final resumed = start.add(const Duration(hours: 2));
      final end = resumed.add(const Duration(microseconds: 1400000));
      final session = FocusSession(
        id: 'exact',
        phase: TimerPhase.focus,
        startedAt: start,
        endedAt: end,
        plannedSeconds: 60,
        actualSeconds: 2,
        completed: false,
        intervals: [
          FocusInterval(startedAt: start, endedAt: cut),
          FocusInterval(startedAt: resumed, endedAt: end),
        ],
      );
      await repository.saveSession(session);
      final sql = await database.select(database.sessions).getSingle();
      expect(sql.startedAtMicros, start.microsecondsSinceEpoch);
      expect(sql.endedAtMicros, end.microsecondsSinceEpoch);
      final restored = (await repository.watchSessions().first).single;
      expect(restored.toJson(), session.toJson());
      expect(FocusStatistics.secondsIn(restored, StatsRange(cut, resumed)), 0);
      final json = await repository.exportSnapshot();
      await repository.clearAll();
      await repository.replaceSnapshot(json);
      expect(
        (await repository.watchSessions().first).single.toJson(),
        session.toJson(),
      );
      final legacyJson = session.toJson()..remove('intervals');
      expect(FocusSession.fromJson(legacyJson).intervals, isNull);
    },
  );

  test('R4: publication failure never leaves an ungated stale rollback record', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = FocusDatabase(NativeDatabase.memory());
    final repository = FocusRepository(database);
    final store = _PublishThenFailStore();
    await repository.saveTask(
      FocusTask(
        id: 'original',
        title: 'Original',
        createdAt: DateTime(2026, 11, 20),
      ),
    );
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        repositoryProvider.overrideWithValue(repository),
        timerProvider.overrideWith(_ReviewIdleTimer.new),
        wallpaperStorageProvider.overrideWithValue(_NoPhotos()),
        backupRecoveryStoreProvider.overrideWithValue(store),
      ],
    );
    try {
      final replacement = FocusSnapshot(
        tasks: const [],
        projects: const [],
        sessions: const [],
        goals: const [],
        schedules: const [],
        presets: const [],
      ).toJson();
      await expectLater(
        container
            .read(backupServiceProvider)
            .restore(BackupBundle(database: replacement)),
        throwsA(
          predicate<Object>(
            (error) => error is StateError || error is BackupRestoreException,
          ),
        ),
      );
      final unresolved = await store.read();
      expect((await repository.watchTasks().first).single.id, 'original');
      if (unresolved != null) {
        expect(unresolved, isA<PreparedBackupRecovery>());
        expect(
          container.read(backupRecoveryRequiredProvider),
          isTrue,
          reason:
              'A durable prepared record can roll back later; new business '
              'writes must remain blocked until that record is resolved.',
        );
        expect(container.read(backupMutationInProgressProvider), isTrue);
        expect(container.read(dataMutationBlockedProvider), isTrue);
      } else {
        // Resolving/clearing the already-published record inline is also valid;
        // failure must never leave an armed stale rollback record with no gate.
        expect(container.read(backupRecoveryRequiredProvider), isFalse);
      }
    } finally {
      container.dispose();
      await database.close();
    }
  });

  testWidgets(
    'R4: clear cannot re-award old badges while DB streams are delayed',
    (tester) async {
      final now = DateTime.now();
      final date = dateKey(now);
      final old = FocusSession(
        id: 'pre-clear',
        phase: TimerPhase.focus,
        startedAt: now.subtract(const Duration(minutes: 1)),
        endedAt: now,
        plannedSeconds: 60,
        actualSeconds: 60,
      );
      const goal = FocusGoal(
        id: 'one',
        kind: GoalKind.dailyPomodoros,
        target: 1,
      );
      SharedPreferences.setMockInitialValues({
        'goal_badges': badgeIds,
        'goal_badge_dates': [
          for (final id in badgeIds) '$id|${now.toIso8601String()}',
        ],
        'goal_celebrated_$date': true,
      });
      final preferences = await SharedPreferences.getInstance();
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      final sessionStream = StreamController<List<FocusSession>>.broadcast(
        sync: true,
      );
      final goalStream = StreamController<List<FocusGoal>>.broadcast(
        sync: true,
      );
      await tester.runAsync(() async {
        await repository.saveSession(old);
        await repository.saveGoal(goal);
      });
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          repositoryProvider.overrideWithValue(repository),
          sessionsProvider.overrideWith((ref) => sessionStream.stream),
          goalsProvider.overrideWith((ref) => goalStream.stream),
          timerProvider.overrideWith(_ReviewIdleTimer.new),
          wallpaperStorageProvider.overrideWithValue(_NoPhotos()),
        ],
      );
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const Scaffold(
                body: GoalCelebrationHost(child: Text('content')),
              ),
            ),
          ),
        );
        sessionStream.add([old]);
        goalStream.add([goal]);
        await _reviewFrames(tester);
        expect(
          container.read(sessionsProvider).asData!.value.single.id,
          old.id,
        );
        await tester.runAsync(
          () => container.read(backupServiceProvider).clear(),
        );
        // Deliberately do not emit [] on either stream. The database has committed
        // its clear while both cached query values still describe the old world.
        expect(
          container.read(sessionsProvider).asData!.value.single.id,
          old.id,
        );
        expect(container.read(goalsProvider).asData!.value.single.id, goal.id);
        expect(
          (await tester.runAsync(() => repository.watchSessions().first))!,
          isEmpty,
        );
        await _reviewFrames(tester);
        expect(preferences.getStringList('goal_badges'), isNull);
        expect(preferences.getBool('goal_celebrated_$date'), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.runAsync(() async {
          container.dispose();
          await sessionStream.close();
          await goalStream.close();
          await database.close();
        });
      }
    },
  );
}

Future<void> _reviewFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _ReviewIdleTimer extends TimerController {
  @override
  TimerState build() => const TimerState();

  @override
  Future<TimerDataChangeCheckpoint> prepareDataChange({
    bool discardPending = false,
    Future<void> Function(TimerState suspended, bool wasRunning)? beforeQuiesce,
    Future<void> Function()? beforeCommitRelease,
    Future<void> Function()? beforeRollbackRelease,
  }) async {
    final previous = state;
    if (beforeQuiesce != null) await beforeQuiesce(previous, false);
    state = const TimerState();
    return TimerDataChangeCheckpoint(
      onCommit: () async {
        if (beforeCommitRelease != null) await beforeCommitRelease();
      },
      onRollback: () async {
        state = previous;
        if (beforeRollbackRelease != null) await beforeRollbackRelease();
      },
    );
  }

  @override
  Future<void> recoverDataChangeTimer(
    TimerState suspended, {
    Future<void> Function()? beforeRelease,
  }) async {
    state = suspended;
    if (beforeRelease != null) await beforeRelease();
  }
}

class _PublishThenFailStore implements BackupRecoveryStore {
  BackupRecoveryRecord? record;
  bool failFirstPreparedWrite = true;

  @override
  Future<BackupRecoveryRecord?> read() async => record;

  @override
  Future<void> write(BackupRecoveryRecord next) async {
    record = next;
    if (next is PreparedBackupRecovery && failFirstPreparedWrite) {
      failFirstPreparedWrite = false;
      throw StateError('Publication happened before write result failed');
    }
  }

  @override
  Future<void> clear() async {
    record = null;
  }
}

class _NoPhotos extends WallpaperStorage {
  @override
  Future<void> clearImages() async {}
}
