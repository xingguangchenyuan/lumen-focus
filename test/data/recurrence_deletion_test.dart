import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/data/snapshot.dart';
import 'package:lumen_focus/features/settings/providers/backup_codec.dart';

void main() {
  late FocusDatabase database;
  late FocusRepository repository;
  final yesterday = DateTime(2026, 11, 24);
  final today = DateTime(2026, 11, 25, 8);

  FocusTask daily(String id) => FocusTask(
    id: id,
    title: id,
    createdAt: yesterday,
    dueAt: yesterday,
    reminderAt: DateTime(2026, 11, 24, 9, 15),
    recurrence: 'daily',
  );

  Future<FocusTask> makeToday() async {
    await repository.saveTask(daily('daily'));
    await repository.setTaskCompleted('daily', true, now: yesterday);
    return (await repository.watchTasks().first).singleWhere(
      (task) => task.occurrenceKey == '2026-11-25',
    );
  }

  setUp(() {
    database = FocusDatabase(NativeDatabase.memory());
    repository = FocusRepository(database);
  });
  tearDown(() => database.close());

  test(
    'A2 single deletion survives concurrent rollover and transactional undo',
    () async {
      final deleted = await makeToday();
      await repository.deleteTask(deleted.id);
      repository = FocusRepository(database);
      await Future.wait([
        repository.rolloverRecurringTasks(now: today),
        repository.rolloverRecurringTasks(now: today),
      ]);
      expect(
        (await repository.watchTasks().first).where(
          (task) => task.occurrenceKey == '2026-11-25',
        ),
        isEmpty,
      );
      final state = await repository.readPlanState();
      expect(state.recurrenceExceptions.single.seriesId, 'daily');
      expect(state.recurrenceExceptions.single.occurrenceKey, '2026-11-25');
      expect(state.recurringSeries.single.excludedDates, ['2026-11-25']);
      expect(
        await repository.ensureSeriesOccurrenceForDay('daily', today),
        isNull,
      );
      await repository.saveTasks([deleted]);
      await repository.saveTasks([deleted]);
      expect(await repository.watchRecurrenceExceptions().first, isEmpty);
      expect(
        (await repository.watchTasks().first).where(
          (task) => task.occurrenceKey == '2026-11-25',
        ),
        hasLength(1),
      );
    },
  );

  test(
    'deleting the only occurrence keeps the series for the next civil day',
    () async {
      final original = daily('only');
      await repository.saveTask(original);
      await repository.deleteTask(original.id);
      expect(await repository.watchTasks().first, isEmpty);
      expect(
        await repository.ensureSeriesOccurrenceForDay('only', yesterday),
        isNull,
      );
      final next = await repository.ensureSeriesOccurrenceForDay('only', today);
      expect(next, isNotNull);
      expect(next!.seriesId, 'only');
      expect(next.occurrenceKey, '2026-11-25');
      expect(next.reminderAt, DateTime(2026, 11, 25, 9, 15));
      final same = await repository.ensureSeriesOccurrenceForDay('only', today);
      expect(same!.id, next.id);
    },
  );

  test(
    'disabled series cannot be resurrected by history or a notification click',
    () async {
      final next = await makeToday();
      await repository.saveTask(next.copyWith(recurrence: ''));
      await repository.deleteTask(next.id);
      await repository.setTaskCompleted('daily', false, now: yesterday);
      await repository.setTaskCompleted('daily', true, now: yesterday);
      await repository.rolloverRecurringTasks(now: DateTime(2026, 11, 28));
      final state = await repository.readPlanState();
      expect(state.recurringSeries.single.enabled, isFalse);
      expect(state.recurringSeries.single.template.recurrence, '');
      expect(
        await repository.ensureSeriesOccurrenceForDay(
          'daily',
          DateTime(2026, 11, 28),
        ),
        isNull,
      );
      expect(
        state.tasks.where((task) => task.occurrenceKey == '2026-11-28'),
        isEmpty,
      );
    },
  );

  test(
    'disabling an original before rollover persists the series state',
    () async {
      final original = daily('original');
      await repository.saveTask(original);
      await repository.saveTask(original.copyWith(recurrence: ''));
      await repository.rolloverRecurringTasks(now: today);
      final state = await repository.readPlanState();
      expect(state.recurringSeries.single.enabled, isFalse);
      expect(state.tasks, hasLength(1));
    },
  );

  test(
    'backup restore retains skips, disabled series, and historical sessions',
    () async {
      final deleted = await makeToday();
      await repository.completeSession(
        FocusSession(
          id: 'historic',
          taskId: 'daily',
          taskTitle: 'daily',
          phase: TimerPhase.focus,
          startedAt: yesterday,
          endedAt: yesterday.add(const Duration(minutes: 25)),
          plannedSeconds: 1500,
          actualSeconds: 1500,
        ),
      );
      await repository.deleteTask(deleted.id);
      final disabled = daily('disabled');
      await repository.saveTask(disabled);
      await repository.saveTask(disabled.copyWith(recurrence: ''));
      final snapshot = await repository.exportSnapshot();
      final bundle = BackupCodec.decode(
        BackupCodec.encode(BackupBundle(database: snapshot)),
      );
      await repository.clearAll();
      await repository.replaceSnapshot(bundle.database);
      await repository.rolloverRecurringTasks(now: today);
      expect(
        (await repository.watchTasks().first).where(
          (task) =>
              task.seriesId == 'daily' && task.occurrenceKey == '2026-11-25',
        ),
        isEmpty,
      );
      final state = await repository.readPlanState();
      expect(
        state.recurringSeries
            .singleWhere((series) => series.seriesId == 'disabled')
            .enabled,
        isFalse,
      );
      final sessions = await repository.watchSessions().first;
      expect(sessions.single.taskId, 'daily');
      expect(sessions.single.actualSeconds, 1500);
      expect(
        state.tasks
            .singleWhere((task) => task.id == 'daily')
            .completedPomodoros,
        1,
      );
    },
  );

  test(
    'legacy snapshot without recurrence collections migrates from task rows',
    () async {
      for (final version in [1, 2]) {
        final legacy = {
          'version': version,
          'tasks': [daily('legacy').toJson()],
          for (final table in BackupCodec.requiredTables.where(
            (table) => table != 'tasks',
          ))
            table: <Map<String, dynamic>>[],
        };
        final checked = BackupCodec.decode(utf8.encode(jsonEncode(legacy)));
        expect(
          FocusSnapshot.fromJson(checked.database).recurrenceExceptions,
          isEmpty,
        );
        await repository.replaceSnapshot(checked.database);
        final state = await repository.readPlanState();
        expect(state.recurringSeries.single.seriesId, 'legacy');
        expect(state.recurringSeries.single.enabled, isTrue);
      }
    },
  );

  test(
    'invalid exception identity is rejected without replacing data',
    () async {
      await repository.saveTask(daily('existing'));
      final snapshot = await repository.exportSnapshot();
      for (final bad in ['2026-02-31', 'invalid']) {
        expect(
          () => repository.replaceSnapshot({
            ...snapshot,
            'recurrenceExceptions': [
              {'seriesId': 'existing', 'occurrenceKey': bad},
            ],
          }),
          throwsFormatException,
        );
      }
      expect((await repository.watchTasks().first).single.id, 'existing');
    },
  );

  test(
    'delete failure rolls back both the task and exclusion marker',
    () async {
      final original = daily('atomic');
      await repository.saveTask(original);
      await database.customStatement('''
      CREATE TRIGGER reject_exception BEFORE INSERT ON recurrence_exceptions
      BEGIN SELECT RAISE(ABORT, 'simulated failure'); END;
    ''');
      await expectLater(repository.deleteTask(original.id), throwsA(anything));
      expect((await repository.watchTasks().first).single.id, original.id);
      expect(await repository.watchRecurrenceExceptions().first, isEmpty);
    },
  );

  test(
    'series stream reacts to exclusion changes without template edits',
    () async {
      final original = daily('stream');
      await repository.saveTask(original);
      final excluded = repository.watchRecurringSeries().firstWhere(
        (series) =>
            series.any((value) => value.excludedDates.contains('2026-11-24')),
      );
      await repository.deleteTask(original.id);
      expect((await excluded).single.excludedDates, ['2026-11-24']);
    },
  );

  test('series reminder wall-clock ISO survives backup restore', () async {
    await repository.saveTask(daily('clock'));
    final snapshot = await repository.exportSnapshot();
    final template =
        (snapshot['recurringSeries'] as List).single['template'] as Map;
    expect(template['reminderAt'], '2026-11-24T09:15:00.000');
    await repository.replaceSnapshot(snapshot);
    final row = await database
        .customSelect('SELECT template_json FROM recurring_series_entries')
        .getSingle();
    final stored = jsonDecode(row.data['template_json'] as String) as Map;
    expect(stored['reminderAt'], '2026-11-24T09:15:00.000');
    final state = await repository.readPlanState();
    expect(state.recurringSeries.single.template.reminderAt!.hour, 9);
    expect(state.recurringSeries.single.template.reminderAt!.minute, 15);
  });

  test(
    'v2 database upgrades with new tables and preserves legacy task rows',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'lumen-v2-upgrade-',
      );
      final file = File('${directory.path}/focus.sqlite');
      final old = FocusDatabase(NativeDatabase(file));
      try {
        await FocusRepository(old).saveTask(daily('v2'));
        await old.customStatement('DROP TABLE recurrence_exceptions');
        await old.customStatement('DROP TABLE recurring_series_entries');
        await old.customStatement('PRAGMA user_version = 2');
      } finally {
        await old.close();
      }
      final migrated = FocusDatabase(NativeDatabase(file));
      try {
        final state = await FocusRepository(migrated).readPlanState();
        expect(state.tasks.single.id, 'v2');
        expect(state.recurringSeries.single.seriesId, 'v2');
        expect(state.recurrenceExceptions, isEmpty);
        expect(
          (await migrated.customSelect('PRAGMA user_version').getSingle())
              .data['user_version'],
          3,
        );
      } finally {
        await migrated.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'real database restart retains the single-occurrence deletion',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'lumen-recurrence-',
      );
      final file = File('${directory.path}/focus.sqlite');
      final first = FocusDatabase(NativeDatabase(file));
      final firstRepository = FocusRepository(first);
      try {
        await firstRepository.saveTask(daily('restart'));
        await firstRepository.deleteTask('restart');
      } finally {
        await first.close();
      }
      final reopened = FocusDatabase(NativeDatabase(file));
      try {
        final restarted = FocusRepository(reopened);
        await Future.wait([
          restarted.rolloverRecurringTasks(now: yesterday),
          restarted.rolloverRecurringTasks(now: yesterday),
        ]);
        expect(
          (await restarted.watchTasks().first).where(
            (task) => task.occurrenceKey == '2026-11-24',
          ),
          isEmpty,
        );
        expect(
          (await restarted.watchRecurrenceExceptions().first)
              .single
              .occurrenceKey,
          '2026-11-24',
        );
      } finally {
        await reopened.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
