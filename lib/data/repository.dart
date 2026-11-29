import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import 'database.dart';
import 'models.dart';
import 'recurrence.dart';
import 'snapshot.dart';
import 'task_organization.dart';

/// The application-facing store. UI and platform integrations never use SQL rows.
class FocusRepository {
  FocusRepository(this.database);

  final FocusDatabase database;

  Stream<List<FocusTask>> watchTasks() =>
      _taskQuery().watch().map((rows) => rows.map(_task).toList());
  Stream<List<FocusProject>> watchProjects() =>
      _projectQuery().watch().map((rows) => rows.map(_project).toList());
  Stream<List<FocusSession>> watchSessions() =>
      _sessionQuery().watch().map((rows) => rows.map(_session).toList());
  Stream<List<FocusGoal>> watchGoals() => database
      .select(database.goals)
      .watch()
      .map((rows) => rows.map(_goal).toList());
  Stream<List<FocusSchedule>> watchSchedules() =>
      _scheduleQuery().watch().map((rows) => rows.map(_schedule).toList());
  Stream<List<TimerPreset>> watchPresets() => database
      .select(database.presets)
      .watch()
      .map((rows) => rows.map(_preset).toList());

  Stream<List<RecurrenceException>> watchRecurrenceExceptions() => database
      .select(database.recurrenceExceptions)
      .watch()
      .map((rows) => rows.map(_recurrenceException).toList());

  Stream<List<RecurringSeries>> watchRecurringSeries() {
    final series = database.recurringSeriesEntries;
    final exceptions = database.recurrenceExceptions;
    return database
        .select(series)
        .join([
          leftOuterJoin(
            exceptions,
            exceptions.seriesId.equalsExp(series.seriesId),
          ),
        ])
        .watch()
        .map((rows) {
          final byId = <String, RecurringSeriesRow>{};
          final excluded = <String, List<String>>{};
          for (final row in rows) {
            final value = row.readTable(series);
            byId[value.seriesId] = value;
            final exception = row.readTableOrNull(exceptions);
            if (exception != null) {
              excluded
                  .putIfAbsent(value.seriesId, () => <String>[])
                  .add(exception.occurrenceKey);
            }
          }
          return [
            for (final value in byId.values)
              _recurringSeries(
                value,
                excluded[value.seriesId] ?? const <String>[],
              ),
          ];
        });
  }

  SimpleSelectStatement<Tasks, TaskRow> _taskQuery() =>
      database.select(database.tasks)..orderBy([
        (task) => OrderingTerm.asc(task.sortOrder),
        (task) => OrderingTerm.asc(task.createdAt),
      ]);
  SimpleSelectStatement<Projects, ProjectRow> _projectQuery() =>
      database.select(database.projects)
        ..orderBy([(project) => OrderingTerm.asc(project.sortOrder)]);
  SimpleSelectStatement<Sessions, SessionRow> _sessionQuery() =>
      database.select(database.sessions)
        ..orderBy([(session) => OrderingTerm.desc(session.startedAt)]);
  SimpleSelectStatement<Schedules, ScheduleRow> _scheduleQuery() =>
      database.select(database.schedules)..orderBy([
        (schedule) => OrderingTerm.asc(schedule.hour),
        (schedule) => OrderingTerm.asc(schedule.minute),
      ]);

  Future<TaskRow?> _findTask(String id) => (database.select(
    database.tasks,
  )..where((row) => row.id.equals(id))).getSingleOrNull();
  Future<SessionRow?> _findSession(String id) => (database.select(
    database.sessions,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  /// A direct task read for callers that cannot wait for the task stream.
  Future<FocusTask?> findTask(String id) async {
    final row = await _findTask(id);
    return row == null ? null : _task(row);
  }

  Future<TaskRow?> _findOccurrence(String seriesId, String occurrenceKey) =>
      (database.select(database.tasks)..where(
            (row) =>
                row.seriesId.equals(seriesId) &
                row.occurrenceKey.equals(occurrenceKey),
          ))
          .getSingleOrNull();

  Future<RecurringSeriesRow?> _findSeries(String seriesId) => (database.select(
    database.recurringSeriesEntries,
  )..where((row) => row.seriesId.equals(seriesId))).getSingleOrNull();

  Future<RecurrenceExceptionRow?> _findException(
    String seriesId,
    String occurrenceKey,
  ) =>
      (database.select(database.recurrenceExceptions)..where(
            (row) =>
                row.seriesId.equals(seriesId) &
                row.occurrenceKey.equals(occurrenceKey),
          ))
          .getSingleOrNull();

  String? _seriesIdFor(FocusTask task) {
    if (task.seriesId != null) return task.seriesId;
    return task.recurrence.trim().isEmpty ? null : task.id;
  }

  String? _occurrenceKeyFor(FocusTask task) {
    if (_seriesIdFor(task) == null) return null;
    return task.occurrenceKey ?? _civilKey(task.dueAt ?? task.createdAt);
  }

  FocusTask _seriesTemplateTask(FocusTask task, String seriesId) =>
      task.copyWith(
        seriesId: seriesId,
        occurrenceKey:
            _occurrenceKeyFor(task) ?? _civilKey(task.dueAt ?? task.createdAt),
        isCompleted: false,
        completedAt: null,
        completedPomodoros: 0,
        generatedFromTaskId: null,
        generatedFingerprint: null,
      );

  Future<void> _saveSeriesTemplate(
    FocusTask task, {
    bool onlyIfAbsent = false,
    FocusTask? previous,
  }) async {
    final seriesId = _seriesIdFor(task);
    if (seriesId == null) return;
    final existing = await _findSeries(seriesId);
    if (onlyIfAbsent && existing != null) return;
    var template = _seriesTemplateTask(task, seriesId);
    if (existing != null && previous != null) {
      final saved = FocusTask.fromJson(
        jsonDecode(existing.templateJson) as Map<String, dynamic>,
      );
      template = template.copyWith(
        recurrence: task.recurrence == previous.recurrence
            ? saved.recurrence
            : task.recurrence,
        dueAt: task.dueAt == previous.dueAt ? saved.dueAt : task.dueAt,
        reminderAt: task.reminderAt == previous.reminderAt
            ? saved.reminderAt
            : task.reminderAt,
      );
    }
    await database
        .into(database.recurringSeriesEntries)
        .insertOnConflictUpdate(
          RecurringSeriesEntriesCompanion.insert(
            seriesId: seriesId,
            templateJson: _templateJson(template),
            enabled: Value(template.recurrence.trim().isNotEmpty),
          ),
        );
  }

  Future<void> _removeRecurrenceException(FocusTask task) async {
    final seriesId = _seriesIdFor(task),
        occurrenceKey = _occurrenceKeyFor(task);
    if (seriesId == null || occurrenceKey == null) return;
    await (database.delete(database.recurrenceExceptions)..where(
          (row) =>
              row.seriesId.equals(seriesId) &
              row.occurrenceKey.equals(occurrenceKey),
        ))
        .go();
  }

  Future<void> _addRecurrenceException(FocusTask task) async {
    final seriesId = _seriesIdFor(task),
        occurrenceKey = _occurrenceKeyFor(task);
    if (seriesId == null || occurrenceKey == null) return;
    final template = _seriesTemplateTask(task, seriesId);
    await database
        .into(database.recurrenceExceptions)
        .insertOnConflictUpdate(
          RecurrenceExceptionsCompanion.insert(
            seriesId: seriesId,
            occurrenceKey: occurrenceKey,
            templateJson: Value(_templateJson(template)),
          ),
        );
  }

  Future<bool> _isRecurrenceException(
    String seriesId,
    String occurrenceKey,
  ) async => await _findException(seriesId, occurrenceKey) != null;

  Future<void> _syncMissingSeriesRows() async {
    final existing = {
      for (final row
          in await database.select(database.recurringSeriesEntries).get())
        row.seriesId,
    };
    final candidates = <String, FocusTask>{};
    for (final row in await _taskQuery().get()) {
      final task = _task(row);
      final seriesId = _seriesIdFor(task);
      if (seriesId == null || existing.contains(seriesId)) continue;
      final previous = candidates[seriesId];
      if (previous == null ||
          _taskOccurrenceDay(task).isAfter(_taskOccurrenceDay(previous)) ||
          (_taskOccurrenceDay(task)
                  .isAtSameMomentAs(_taskOccurrenceDay(previous)) &&
              task.createdAt.isAfter(previous.createdAt))) {
        candidates[seriesId] = task;
      }
    }
    for (final task in candidates.values) {
      await _saveSeriesTemplate(task, onlyIfAbsent: true);
    }
  }

  RecurringSeries _recurringSeries(
    RecurringSeriesRow row,
    List<String> excluded,
  ) {
    final decoded = jsonDecode(row.templateJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid recurring series template');
    }
    return RecurringSeries(
      seriesId: row.seriesId,
      template: FocusTask.fromJson(decoded),
      enabled: row.enabled,
      excludedDates: List<String>.unmodifiable(excluded),
    );
  }

  RecurrenceException _recurrenceException(RecurrenceExceptionRow row) {
    final encoded = row.templateJson;
    final template = encoded == null
        ? null
        : FocusTask.fromJson(jsonDecode(encoded) as Map<String, dynamic>);
    return RecurrenceException(
      seriesId: row.seriesId,
      occurrenceKey: row.occurrenceKey,
      template: template,
    );
  }

  Future<void> saveTask(FocusTask task) => saveTasks([task]);

  Future<void> saveTasks(
    List<FocusTask> tasks,
  ) => database.transaction(() async {
    final before = {
      for (final row in await _taskQuery().get()) row.id: _task(row),
    };
    final previousById = Map<String, FocusTask>.of(before);
    final effective = <FocusTask>[];
    for (final task in tasks) {
      final old = before[task.id];
      var value = old == null
          ? task
          : task.copyWith(
              completedPomodoros: old.completedPomodoros,
              isCompleted: old.isCompleted,
              completedAt: old.completedAt,
              seriesId: old.seriesId ?? task.seriesId,
              occurrenceKey: old.occurrenceKey ?? task.occurrenceKey,
              generatedFromTaskId:
                  old.generatedFromTaskId ?? task.generatedFromTaskId,
              generatedFingerprint: old.generatedFingerprint,
            );
      // Once an instance is edited, keep the conservative touched marker even
      // if its text is later changed back to the original text.
      if (value.generatedFromTaskId != null &&
          (old == null ||
              _generationFingerprint(value) != _generationFingerprint(old))) {
        value = value.copyWith(generatedFingerprint: null);
      }
      before[value.id] = value;
      effective.add(value);
    }
    validateTasks(before.values);
    for (final value in effective) {
      await database
          .into(database.tasks)
          .insertOnConflictUpdate(_taskValues(value));
      if (_seriesIdFor(value) != null) {
        final seriesId = _seriesIdFor(value)!;
        final occurrenceKey = _occurrenceKeyFor(value)!;
        final restoring = await _findException(seriesId, occurrenceKey) != null;
        await _saveSeriesTemplate(
          value,
          onlyIfAbsent: restoring,
          previous: previousById[value.id],
        );
        await _removeRecurrenceException(value);
      } else if (await _findSeries(value.id) != null) {
        final identity = value.copyWith(
          seriesId: value.id,
          occurrenceKey:
              value.occurrenceKey ?? _civilKey(value.dueAt ?? value.createdAt),
        );
        await _saveSeriesTemplate(identity);
        await _removeRecurrenceException(identity);
      }
      if (value.parentId != null) await _markTaskTouched(value.parentId!);
    }
  });

  /// Read fresh rows and change only organization fields in one transaction.
  /// Moving a parent includes all descendants. A moved root is detached from an
  /// unselected parent so an inherited project cannot silently undo the move.
  Future<int> organizeTasks(
    Iterable<String> ids, {
    bool moveProject = false,
    String? projectId,
    bool changeDate = false,
    DateTime? dueDay,
  }) => database.transaction(() async {
    if (!moveProject && !changeDate) return 0;
    final current = (await _taskQuery().get()).map(_task).toList();
    final selected = ids.toSet().intersection(
      current.map((task) => task.id).toSet(),
    );
    if (selected.isEmpty) return 0;
    if (moveProject &&
        projectId != null &&
        !(await _projectQuery().get()).any(
          (project) => project.id == projectId,
        )) {
      throw StateError('Project no longer exists');
    }
    final moved = {...selected};
    if (moveProject) {
      final children = <String, List<String>>{};
      for (final task in current) {
        final parent = task.parentId;
        if (parent != null) (children[parent] ??= []).add(task.id);
      }
      final pending = selected.toList();
      while (pending.isNotEmpty) {
        final id = pending.removeLast();
        for (final child in children[id] ?? const <String>[]) {
          if (moved.add(child)) pending.add(child);
        }
      }
    }
    final byId = {for (final task in current) task.id: task};
    String? parentProjectOf(FocusTask task) {
      var parent = byId[task.parentId];
      final visited = <String>{task.id};
      while (parent != null && visited.add(parent.id)) {
        if (parent.projectId != null) return parent.projectId;
        parent = byId[parent.parentId];
      }
      return null;
    }

    final updated = <FocusTask>[];
    for (final task in current) {
      if (!moved.contains(task.id)) continue;
      var next = task;
      if (moveProject) {
        next = next.copyWith(
          projectId: projectId,
          parentId:
              moved.contains(task.parentId) ||
                  (task.projectId != null && task.projectId == projectId) ||
                  parentProjectOf(task) == projectId
              ? task.parentId
              : null,
        );
      }
      if (changeDate && selected.contains(task.id)) {
        next = taskWithDueDay(next, dueDay);
      }
      updated.add(next);
    }
    await saveTasks(updated);
    return updated.length;
  });

  Future<void> deleteTask(String id) => deleteTasks([id]);

  Future<void> deleteTasks(List<String> ids) => database.transaction(() async {
    if (ids.isEmpty) return;
    final selected = (await _taskQuery().get())
        .where((row) => ids.contains(row.id))
        .map(_task)
        .toList();
    for (final task in selected) {
      if (_seriesIdFor(task) != null) {
        await _saveSeriesTemplate(task, onlyIfAbsent: true);
        await _addRecurrenceException(task);
      }
    }
    await (database.delete(
      database.tasks,
    )..where((row) => row.id.isIn(ids))).go();
  });

  /// One transactional command owns recurrence creation and completion undo.
  /// Civil series/date identity is unique even under repeated concurrent calls.
  Future<void> setTaskCompleted(String id, bool completed, {DateTime? now}) =>
      database.transaction(
        () => _setTaskCompleted(id, completed, now ?? DateTime.now()),
      );

  Future<FocusTask?> findTaskOccurrenceForDay(
    String taskId,
    DateTime day,
  ) async {
    final row = await _findTask(taskId);
    if (row == null) return null;
    final task = _task(row);
    final seriesId = _seriesIdFor(task);
    if (seriesId == null) return null;
    final current = await _findOccurrence(seriesId, _civilKey(day.toLocal()));
    return current == null ? null : _task(current);
  }

  /// Materializes an occurrence by stable series/date identity. Deleted dates
  /// and disabled series return null; no task-row lookup is required.
  Future<FocusTask?> ensureSeriesOccurrenceForDay(
    String seriesId,
    DateTime day,
  ) => database.transaction(() async {
    final occurrenceKey = _civilKey(day.toLocal());
    if (await _isRecurrenceException(seriesId, occurrenceKey)) return null;
    await _syncMissingSeriesRows();
    // A legacy row for this civil day may not carry its series identity yet.
    // Assign it before materializing, otherwise this day would get a second
    // instance and violate the unique (series, occurrence) index.
    await _assignMissingTaskIdentities();
    final row = await _findSeries(seriesId);
    if (row == null || !row.enabled) return null;
    final existing = await _findOccurrence(seriesId, occurrenceKey);
    if (existing != null) return _task(existing);
    final decoded = jsonDecode(row.templateJson);
    if (decoded is! Map<String, dynamic>) return null;
    final template = FocusTask.fromJson(decoded);
    final recurrence = template.recurrence.trim();
    if (recurrence.isEmpty || !TaskRecurrence.occursOn(recurrence, day)) {
      return null;
    }
    final start = _taskOccurrenceDay(template);
    final target = _civilDay(day.toLocal());
    if (target.isBefore(start)) return null;
    var generated = template.copyWith(
      id: newId(),
      dueAt: _withTime(target, template.dueAt),
      reminderAt: template.reminderAt == null
          ? null
          : _withTime(target, template.reminderAt),
      isCompleted: false,
      completedAt: null,
      completedPomodoros: 0,
      createdAt: day.toLocal(),
      occurrenceKey: occurrenceKey,
      generatedFromTaskId: template.id,
      generatedFingerprint: null,
    );
    generated = generated.copyWith(
      generatedFingerprint: _generationFingerprint(generated),
    );
    await database.into(database.tasks).insert(_taskValues(generated));
    return generated;
  });

  /// Gives legacy rows their civil series identity without generating anything.
  /// Callers that are about to materialize a day must run this first so the
  /// existing row for that day is found instead of duplicated.
  Future<void> _assignMissingTaskIdentities() async {
    for (final row in await _taskQuery().get()) {
      var task = _task(row);
      final needsIdentity =
          (task.seriesId == null && task.recurrence.trim().isNotEmpty) ||
          (task.seriesId != null && task.occurrenceKey == null);
      if (!needsIdentity) continue;
      final occurrenceDay = _latestCivilDate([
        task.createdAt,
        task.dueAt,
        task.completedAt,
      ]);
      task = task.copyWith(
        seriesId: task.seriesId ?? task.id,
        occurrenceKey: task.occurrenceKey ?? _civilKey(occurrenceDay),
      );
      await database
          .into(database.tasks)
          .insertOnConflictUpdate(_taskValues(task));
    }
  }

  /// The instance of [taskId]'s series for [day], first materializing the day's
  /// occurrence when the periodic rollover has not run yet.
  Future<FocusTask?> ensureTaskOccurrenceForDay(
    String taskId,
    DateTime day,
  ) async {
    final row = await _findTask(taskId);
    if (row == null) return null;
    final task = _task(row);
    final seriesId = _seriesIdFor(task);
    if (seriesId == null) return null;
    return ensureSeriesOccurrenceForDay(seriesId, day);
  }

  /// Materializes the next scheduled occurrence when a civil day changes.
  /// Existing task/session rows remain the historical record for their day.
  Future<void> rolloverRecurringTasks({DateTime? now}) => database.transaction(
    () async {
      final at = (now ?? DateTime.now()).toLocal();
      final today = _civilDay(at);
      final recentSessionStarts = <String, DateTime>{};
      final countedSessions = await (database.select(
        database.sessions,
      )..where((row) => row.countedForTask.equals(true))).get();
      for (final session in countedSessions) {
        final taskId = session.taskId;
        if (taskId == null) continue;
        final startedAt = session.startedAtMicros == null
            ? session.startedAt
            : DateTime.fromMicrosecondsSinceEpoch(session.startedAtMicros!);
        final previous = recentSessionStarts[taskId];
        if (previous == null || startedAt.isAfter(previous)) {
          recentSessionStarts[taskId] = startedAt;
        }
      }

      final tasks = <String, FocusTask>{};
      for (final row in await _taskQuery().get()) {
        var task = _task(row);
        final needsIdentity =
            (task.seriesId == null && task.recurrence.trim().isNotEmpty) ||
            (task.seriesId != null && task.occurrenceKey == null);
        if (needsIdentity) {
          final occurrenceDay = _latestCivilDate([
            task.createdAt,
            task.dueAt,
            task.completedAt,
            recentSessionStarts[task.id],
          ]);
          task = task.copyWith(
            seriesId: task.seriesId ?? task.id,
            occurrenceKey: task.occurrenceKey ?? _civilKey(occurrenceDay),
          );
          await database
              .into(database.tasks)
              .insertOnConflictUpdate(_taskValues(task));
        }
        tasks[task.id] = task;
      }
      await _syncMissingSeriesRows();
      final seriesRows = await database
          .select(database.recurringSeriesEntries)
          .get();

      for (final seriesRow in seriesRows) {
        if (!seriesRow.enabled) continue;
        final decoded = jsonDecode(seriesRow.templateJson);
        if (decoded is! Map<String, dynamic>) continue;
        final template = FocusTask.fromJson(decoded);
        final recurrence = template.recurrence.trim();
        if (recurrence.isEmpty) continue;
        final members = tasks.values
            .where((item) => _seriesIdFor(item) == seriesRow.seriesId)
            .toList();
        FocusTask? latest;
        for (final member in members) {
          if (latest == null ||
              _taskOccurrenceDay(member).isAfter(_taskOccurrenceDay(latest))) {
            latest = member;
          }
        }
        final source = latest ?? template;
        final occurrenceDay = _taskOccurrenceDay(source);
        final dueDay = source.dueAt == null ? null : _civilDay(source.dueAt!);
        if (latest != null &&
            !latest.isCompleted &&
            dueDay != null &&
            dueDay.isAfter(today)) {
          continue;
        }

        var from = today;
        if (occurrenceDay.isAfter(from)) from = occurrenceDay;
        if (latest?.isCompleted == true) {
          final afterCompletedDay = DateTime(
            occurrenceDay.year,
            occurrenceDay.month,
            occurrenceDay.day + 1,
          );
          if (afterCompletedDay.isAfter(from)) from = afterCompletedDay;
          if (dueDay != null && dueDay.isAfter(from)) {
            from = DateTime(dueDay.year, dueDay.month, dueDay.day + 1);
          }
        }
        var next = TaskRecurrence.nextOccurrence(recurrence, from);
        while (next != null &&
            await _isRecurrenceException(seriesRow.seriesId, _civilKey(next))) {
          next = TaskRecurrence.nextOccurrence(
            recurrence,
            DateTime(next.year, next.month, next.day + 1),
          );
        }
        if (next == null) continue;
        final occurrenceKey = _civilKey(next);
        if (await _findOccurrence(seriesRow.seriesId, occurrenceKey) != null) {
          continue;
        }

        var generated = template.copyWith(
          id: newId(),
          dueAt: _withTime(next, template.dueAt),
          reminderAt: template.reminderAt == null
              ? null
              : _withTime(next, template.reminderAt),
          isCompleted: false,
          completedAt: null,
          completedPomodoros: 0,
          createdAt: at,
          sortOrder: source.sortOrder + 1,
          seriesId: seriesRow.seriesId,
          occurrenceKey: occurrenceKey,
          generatedFromTaskId: source.id,
          generatedFingerprint: null,
        );
        generated = generated.copyWith(
          generatedFingerprint: _generationFingerprint(generated),
        );
        await database.into(database.tasks).insert(_taskValues(generated));
      }
    },
  );

  Future<void> _setTaskCompleted(String id, bool completed, DateTime at) async {
    final row = await _findTask(id);
    if (row == null) throw StateError('Task no longer exists');
    if (row.isCompleted == completed) return;
    var task = _task(row);
    final now = at.toLocal();
    if (!completed) {
      await (database.update(
        database.tasks,
      )..where((item) => item.id.equals(id))).write(
        TasksCompanion(
          isCompleted: const Value(false),
          completedAt: const Value(null),
        ),
      );
      final generated = await (database.select(
        database.tasks,
      )..where((item) => item.generatedFromTaskId.equals(id))).get();
      for (final candidate in generated) {
        if (await _canRetractGenerated(_task(candidate))) {
          await (database.delete(
            database.tasks,
          )..where((item) => item.id.equals(candidate.id))).go();
        }
      }
      return;
    }

    final recurrence = task.recurrence.trim();
    if (recurrence.isNotEmpty) {
      task = task.copyWith(
        seriesId: task.seriesId ?? task.id,
        occurrenceKey: task.occurrenceKey ?? _civilKey(task.dueAt ?? now),
      );
      await _saveSeriesTemplate(task, onlyIfAbsent: true);
    } else if (task.seriesId != null) {
      await _saveSeriesTemplate(task, onlyIfAbsent: true);
    }
    task = task.copyWith(
      isCompleted: true,
      completedAt: now,
      generatedFingerprint: task.generatedFromTaskId == null
          ? task.generatedFingerprint
          : null,
    );
    await database
        .into(database.tasks)
        .insertOnConflictUpdate(_taskValues(task));
    if (recurrence.isEmpty) return;
    final series = await _findSeries(task.seriesId!);
    if (series?.enabled != true) return;
    final rule = _recurringSeries(series!, const <String>[]).template;
    final ruleRecurrence = rule.recurrence.trim();
    if (ruleRecurrence.isEmpty) return;

    final instanceDay = task.occurrenceKey == null
        ? _civilDay(task.dueAt ?? now)
        : DateTime.parse(task.occurrenceKey!);
    final today = _civilDay(now);
    final dueDay = _civilDay(task.dueAt ?? instanceDay);
    var base = instanceDay.isAfter(today) ? instanceDay : today;
    if (dueDay.isAfter(base)) base = dueDay;
    var next = TaskRecurrence.nextOccurrence(
      ruleRecurrence,
      DateTime(base.year, base.month, base.day + 1),
    );
    while (next != null &&
        await _isRecurrenceException(task.seriesId!, _civilKey(next))) {
      next = TaskRecurrence.nextOccurrence(
        ruleRecurrence,
        DateTime(next.year, next.month, next.day + 1),
      );
    }
    if (next == null) return;
    final occurrence = _civilKey(next);
    final existing =
        await (database.select(database.tasks)..where(
              (item) =>
                  item.seriesId.equals(task.seriesId!) &
                  item.occurrenceKey.equals(occurrence),
            ))
            .getSingleOrNull();
    if (existing != null) return; // Retain and reuse an edited / used instance.
    var generated = rule.copyWith(
      id: newId(),
      dueAt: _withTime(next, rule.dueAt),
      // A missing reminder stays missing. Deadline defaults are separate.
      reminderAt: rule.reminderAt == null
          ? null
          : _withTime(next, rule.reminderAt),
      isCompleted: false,
      completedAt: null,
      completedPomodoros: 0,
      createdAt: now,
      sortOrder: task.sortOrder + 1,
      occurrenceKey: occurrence,
      generatedFromTaskId: task.id,
      generatedFingerprint: null,
    );
    generated = generated.copyWith(
      generatedFingerprint: _generationFingerprint(generated),
    );
    await database.into(database.tasks).insert(_taskValues(generated));
  }

  Future<bool> _canRetractGenerated(FocusTask task) async {
    if (task.isCompleted ||
        task.completedPomodoros != 0 ||
        task.generatedFingerprint == null ||
        task.generatedFingerprint != _generationFingerprint(task)) {
      return false;
    }
    final recorded =
        await (database.select(database.sessions)
              ..where((row) => row.taskId.equals(task.id))
              ..limit(1))
            .get();
    final children =
        await (database.select(database.tasks)
              ..where((row) => row.parentId.equals(task.id))
              ..limit(1))
            .get();
    final plans =
        await (database.select(database.schedules)
              ..where((row) => row.taskId.equals(task.id))
              ..limit(1))
            .get();
    return recorded.isEmpty && children.isEmpty && plans.isEmpty;
  }

  Future<void> reorderTasks(List<String> ids) => database.transaction(() async {
    if (ids.length < 2) return;
    final rows = await _taskQuery().get();
    final idsSet = ids.toSet();
    final current = rows
        .where((row) => idsSet.contains(row.id))
        .map((row) => row.id)
        .toSet();
    final requested = ids.where(current.contains).toSet().iterator;
    final reordered = rows.map((row) {
      if (!idsSet.contains(row.id)) return row.id;
      requested.moveNext();
      return requested.current;
    }).toList();
    final oldOrder = {for (final row in rows) row.id: row.sortOrder};
    for (final (index, id) in reordered.indexed) {
      if (oldOrder[id] != index) await _markTaskTouched(id);
      await (database.update(database.tasks)..where((row) => row.id.equals(id)))
          .write(TasksCompanion(sortOrder: Value(index)));
    }
  });

  Future<void> saveProject(FocusProject project) async {
    await database
        .into(database.projects)
        .insertOnConflictUpdate(_projectValues(project));
  }

  Future<void> deleteProject(String id) async {
    // Keep references so an undo restores membership and historical attribution.
    await (database.delete(
      database.projects,
    )..where((row) => row.id.equals(id))).go();
  }

  /// Stable timer session IDs make restoration safe after either process crashes.
  Future<void> completeSession(FocusSession session) =>
      database.transaction(() async {
        if (await _findSession(session.id) != null) return;
        await _putSession(session, count: _mayCount(session));
      });

  Future<void> saveSession(FocusSession session) =>
      database.transaction(() async {
        final old = await _findSession(session.id);
        final count = old?.countedForTask == true && _mayCount(session);
        await _putSession(session, old: old, count: count);
      });

  Future<void> restoreSession(FocusSession session) =>
      database.transaction(() async {
        if (await _findSession(session.id) != null) return;
        await _putSession(
          session,
          count: session.countedForTask && _mayCount(session),
        );
      });

  bool _mayCount(FocusSession session) =>
      session.completed &&
      session.phase == TimerPhase.focus &&
      session.taskId != null;

  Future<void> _putSession(
    FocusSession session, {
    SessionRow? old,
    required bool count,
  }) async {
    final target = session.taskId;
    final previous = old?.countedForTask == true ? old!.taskId : null;
    final next =
        count &&
            target != null &&
            (target == previous || await _findTask(target) != null)
        ? target
        : null;
    final normalized = session.copyWith(countedForTask: next != null);
    validateFocusSession(normalized);
    if (previous != next) {
      if (previous != null) await _adjustTask(previous, -1);
      if (next != null) await _adjustTask(next, 1);
    }
    if (target != null) await _markTaskTouched(target);
    await database
        .into(database.sessions)
        .insertOnConflictUpdate(_sessionValues(normalized));
  }

  Future<void> _markTaskTouched(String id) async {
    await (database.update(database.tasks)..where(
          (task) => task.id.equals(id) & task.generatedFromTaskId.isNotNull(),
        ))
        .write(const TasksCompanion(generatedFingerprint: Value(null)));
  }

  Future<void> _adjustTask(String id, int change) async {
    final task = await _findTask(id);
    if (task == null) return;
    await (database.update(
      database.tasks,
    )..where((row) => row.id.equals(id))).write(
      TasksCompanion(
        completedPomodoros: Value(
          (task.completedPomodoros + change).clamp(0, 0x7fffffff),
        ),
      ),
    );
  }

  Future<void> deleteSession(String id) => database.transaction(() async {
    final row = await _findSession(id);
    if (row == null) return;
    if (row.countedForTask && row.taskId != null) {
      await _adjustTask(row.taskId!, -1);
    }
    await (database.delete(
      database.sessions,
    )..where((session) => session.id.equals(id))).go();
  });

  Future<void> saveGoal(FocusGoal goal) async {
    await database
        .into(database.goals)
        .insertOnConflictUpdate(_goalValues(goal));
  }

  Future<void> deleteGoal(String id) async {
    await (database.delete(
      database.goals,
    )..where((row) => row.id.equals(id))).go();
  }

  Future<void> saveSchedule(FocusSchedule schedule) =>
      database.transaction(() async {
        await database
            .into(database.schedules)
            .insertOnConflictUpdate(_scheduleValues(schedule));
        if (schedule.taskId != null) await _markTaskTouched(schedule.taskId!);
      });

  Future<void> deleteSchedule(String id) async {
    await (database.delete(
      database.schedules,
    )..where((row) => row.id.equals(id))).go();
  }

  Future<void> savePreset(TimerPreset preset) async {
    await database
        .into(database.presets)
        .insertOnConflictUpdate(_presetValues(preset));
  }

  Future<void> deletePreset(String id) async {
    await (database.delete(
      database.presets,
    )..where((row) => row.id.equals(id))).go();
  }

  Future<({List<FocusSession> sessions, List<FocusGoal> goals})>
  readGoalState() => database.transaction(
    () async => (
      sessions: (await _sessionQuery().get()).map(_session).toList(),
      goals: (await database.select(database.goals).get()).map(_goal).toList(),
    ),
  );

  Future<List<RecurringSeries>> _readRecurringSeries() async {
    await _syncMissingSeriesRows();
    final seriesRows = await database
        .select(database.recurringSeriesEntries)
        .get();
    final exceptionRows = await database
        .select(database.recurrenceExceptions)
        .get();
    final bySeries = <String, List<String>>{};
    for (final row in exceptionRows) {
      bySeries
          .putIfAbsent(row.seriesId, () => <String>[])
          .add(row.occurrenceKey);
    }
    return [
      for (final row in seriesRows)
        _recurringSeries(row, bySeries[row.seriesId] ?? const <String>[]),
    ];
  }

  Future<
    ({
      List<FocusTask> tasks,
      List<FocusSchedule> schedules,
      List<RecurringSeries> recurringSeries,
      List<RecurrenceException> recurrenceExceptions,
    })
  >
  readPlanState() => database.transaction(() async {
    await _syncMissingSeriesRows();
    final seriesRows = await database
        .select(database.recurringSeriesEntries)
        .get();
    final exceptionRows = await database
        .select(database.recurrenceExceptions)
        .get();
    final bySeries = <String, List<String>>{};
    for (final row in exceptionRows) {
      bySeries
          .putIfAbsent(row.seriesId, () => <String>[])
          .add(row.occurrenceKey);
    }
    return (
      tasks: (await _taskQuery().get()).map(_task).toList(),
      schedules: (await _scheduleQuery().get()).map(_schedule).toList(),
      recurringSeries: [
        for (final row in seriesRows)
          _recurringSeries(row, bySeries[row.seriesId] ?? const <String>[]),
      ],
      recurrenceExceptions: exceptionRows.map(_recurrenceException).toList(),
    );
  });

  Future<Map<String, dynamic>> exportSnapshot() =>
      database.transaction(() async {
        final snapshot = FocusSnapshot(
          tasks: (await _taskQuery().get()).map(_task).toList(),
          projects: (await _projectQuery().get()).map(_project).toList(),
          sessions: (await _sessionQuery().get()).map(_session).toList(),
          goals: (await database.select(database.goals).get())
              .map(_goal)
              .toList(),
          schedules: (await _scheduleQuery().get()).map(_schedule).toList(),
          presets: (await database.select(database.presets).get())
              .map(_preset)
              .toList(),
          recurringSeries: await _readRecurringSeries(),
          recurrenceExceptions:
              (await database.select(database.recurrenceExceptions).get())
                  .map(_recurrenceException)
                  .toList(),
        ).toJson();
        validateSnapshot(snapshot);
        return snapshot;
      });

  void validateSnapshot(Map<String, dynamic> json) =>
      FocusSnapshot.fromJson(json);

  Future<void> replaceSnapshot(Map<String, dynamic> json) {
    final snapshot = FocusSnapshot.fromJson(json);
    return database.transaction(() async {
      await _clear();
      await database.batch((batch) {
        batch.insertAll(
          database.projects,
          snapshot.projects.map(_projectValues),
        );
        batch.insertAll(database.tasks, snapshot.tasks.map(_taskValues));
        batch.insertAll(
          database.sessions,
          snapshot.sessions.map(_sessionValues),
        );
        batch.insertAll(database.goals, snapshot.goals.map(_goalValues));
        batch.insertAll(
          database.schedules,
          snapshot.schedules.map(_scheduleValues),
        );
        batch.insertAll(database.presets, snapshot.presets.map(_presetValues));
        batch.insertAll(
          database.recurringSeriesEntries,
          snapshot.recurringSeries.map(_recurringSeriesValues),
        );
        batch.insertAll(
          database.recurrenceExceptions,
          snapshot.recurrenceExceptions.map(_recurrenceExceptionValues),
        );
      });
    });
  }

  Future<void> clearAll() => database.transaction(_clear);

  Future<void> _clear() async {
    await database.delete(database.sessions).go();
    await database.delete(database.schedules).go();
    await database.delete(database.goals).go();
    await database.delete(database.recurrenceExceptions).go();
    await database.delete(database.recurringSeriesEntries).go();
    await database.delete(database.tasks).go();
    await database.delete(database.projects).go();
    await database.delete(database.presets).go();
  }
}

FocusTask _task(TaskRow row) => FocusTask(
  id: row.id,
  title: row.title,
  note: row.note,
  projectId: row.projectId,
  parentId: row.parentId,
  priority: TaskPriority.values.byName(row.priority),
  estimatedPomodoros: row.estimatedPomodoros,
  completedPomodoros: row.completedPomodoros,
  dueAt: row.dueAt,
  reminderAt: row.reminderAt,
  recurrence: row.recurrence,
  sortOrder: row.sortOrder,
  isCompleted: row.isCompleted,
  completedAt: row.completedAt,
  createdAt: row.createdAt,
  seriesId: row.seriesId,
  occurrenceKey: row.occurrenceKey,
  generatedFromTaskId: row.generatedFromTaskId,
  generatedFingerprint: row.generatedFingerprint,
);

TasksCompanion _taskValues(FocusTask task) => TasksCompanion.insert(
  id: task.id,
  title: task.title,
  note: task.note,
  projectId: Value(task.projectId),
  parentId: Value(task.parentId),
  priority: task.priority.name,
  estimatedPomodoros: task.estimatedPomodoros,
  completedPomodoros: task.completedPomodoros,
  dueAt: Value(task.dueAt),
  reminderAt: Value(task.reminderAt),
  recurrence: task.recurrence,
  sortOrder: task.sortOrder,
  isCompleted: task.isCompleted,
  completedAt: Value(task.completedAt),
  createdAt: task.createdAt,
  seriesId: Value(task.seriesId),
  occurrenceKey: Value(task.occurrenceKey),
  generatedFromTaskId: Value(task.generatedFromTaskId),
  generatedFingerprint: Value(task.generatedFingerprint),
);

RecurringSeriesEntriesCompanion _recurringSeriesValues(
  RecurringSeries series,
) => RecurringSeriesEntriesCompanion.insert(
  seriesId: series.seriesId,
  templateJson: _templateJson(series.template),
  enabled: Value(series.enabled),
);

RecurrenceExceptionsCompanion _recurrenceExceptionValues(
  RecurrenceException exception,
) => RecurrenceExceptionsCompanion.insert(
  seriesId: exception.seriesId,
  occurrenceKey: exception.occurrenceKey,
  templateJson: Value(
    exception.template == null ? null : _templateJson(exception.template!),
  ),
);

FocusProject _project(ProjectRow row) => FocusProject(
  id: row.id,
  name: row.name,
  color: row.color,
  icon: row.icon,
  sortOrder: row.sortOrder,
);
ProjectsCompanion _projectValues(FocusProject project) =>
    ProjectsCompanion.insert(
      id: project.id,
      name: project.name,
      color: project.color,
      icon: project.icon,
      sortOrder: project.sortOrder,
    );

FocusSession _session(SessionRow row) => FocusSession(
  id: row.id,
  taskId: row.taskId,
  taskTitle: row.taskTitle,
  projectId: row.projectId,
  phase: TimerPhase.values.byName(row.phase),
  startedAt: row.startedAtMicros == null
      ? row.startedAt
      : DateTime.fromMicrosecondsSinceEpoch(row.startedAtMicros!),
  endedAt: row.endedAtMicros == null
      ? row.endedAt
      : DateTime.fromMicrosecondsSinceEpoch(row.endedAtMicros!),
  plannedSeconds: row.plannedSeconds,
  actualSeconds: row.actualSeconds,
  completed: row.completed,
  note: row.note,
  rating: row.rating,
  countedForTask: row.countedForTask,
  intervals: row.intervalsJson == null
      ? null
      : List<FocusInterval>.unmodifiable(
          (jsonDecode(row.intervalsJson!) as List).map(
            (part) => FocusInterval.fromJson(part as Map<String, dynamic>),
          ),
        ),
);
SessionsCompanion _sessionValues(FocusSession session) =>
    SessionsCompanion.insert(
      id: session.id,
      taskId: Value(session.taskId),
      taskTitle: Value(session.taskTitle),
      projectId: Value(session.projectId),
      phase: session.phase.name,
      startedAt: session.startedAt,
      endedAt: session.endedAt,
      plannedSeconds: session.plannedSeconds,
      actualSeconds: session.actualSeconds,
      completed: session.completed,
      note: session.note,
      rating: Value(session.rating),
      countedForTask: Value(session.countedForTask),
      startedAtMicros: Value(session.startedAt.microsecondsSinceEpoch),
      endedAtMicros: Value(session.endedAt.microsecondsSinceEpoch),
      intervalsJson: Value(
        session.intervals == null
            ? null
            : jsonEncode(
                session.intervals!.map((part) => part.toJson()).toList(),
              ),
      ),
    );

FocusGoal _goal(GoalRow row) => FocusGoal(
  id: row.id,
  kind: GoalKind.values.byName(row.kind),
  target: row.target,
  projectId: row.projectId,
  enabled: row.enabled,
);
GoalsCompanion _goalValues(FocusGoal goal) => GoalsCompanion.insert(
  id: goal.id,
  kind: goal.kind.name,
  target: goal.target,
  projectId: Value(goal.projectId),
  enabled: goal.enabled,
);

FocusSchedule _schedule(ScheduleRow row) => FocusSchedule(
  id: row.id,
  hour: row.hour,
  minute: row.minute,
  weekdays: row.weekdays.isEmpty
      ? const []
      : row.weekdays.split(',').map(int.parse).toList(),
  taskId: row.taskId,
  enabled: row.enabled,
);
SchedulesCompanion _scheduleValues(FocusSchedule schedule) =>
    SchedulesCompanion.insert(
      id: schedule.id,
      hour: schedule.hour,
      minute: schedule.minute,
      weekdays: schedule.weekdays.join(','),
      taskId: Value(schedule.taskId),
      enabled: schedule.enabled,
    );

TimerPreset _preset(PresetRow row) => TimerPreset(
  id: row.id,
  name: row.name,
  focusMinutes: row.focusMinutes,
  shortBreakMinutes: row.shortBreakMinutes,
  longBreakMinutes: row.longBreakMinutes,
  longBreakEvery: row.longBreakEvery,
);
PresetsCompanion _presetValues(TimerPreset preset) => PresetsCompanion.insert(
  id: preset.id,
  name: preset.name,
  focusMinutes: preset.focusMinutes,
  shortBreakMinutes: preset.shortBreakMinutes,
  longBreakMinutes: preset.longBreakMinutes,
  longBreakEvery: preset.longBreakEvery,
);

DateTime _civilDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _latestCivilDate(Iterable<DateTime?> values) {
  DateTime? latest;
  for (final value in values) {
    if (value == null) continue;
    final day = _civilDay(value);
    if (latest == null || day.isAfter(latest)) latest = day;
  }
  return latest!;
}

DateTime _taskOccurrenceDay(FocusTask task) =>
    _parseCivilKey(task.occurrenceKey) ??
    _civilDay(task.dueAt ?? task.createdAt);

DateTime? _parseCivilKey(String? value) {
  if (value == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null ||
      parsed.year.toString().padLeft(4, '0') != value.substring(0, 4) ||
      parsed.month.toString().padLeft(2, '0') != value.substring(5, 7) ||
      parsed.day.toString().padLeft(2, '0') != value.substring(8, 10)) {
    return null;
  }
  return _civilDay(parsed);
}

String _civilKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
DateTime _withTime(DateTime day, DateTime? source) => DateTime(
  day.year,
  day.month,
  day.day,
  source?.hour ?? 0,
  source?.minute ?? 0,
  source?.second ?? 0,
  source?.millisecond ?? 0,
  source?.microsecond ?? 0,
);

String _templateJson(FocusTask task) => jsonEncode(_templateMap(task));

Map<String, dynamic> _templateMap(FocusTask task) => {
  ...task.toJson(),
  // Rules represent wall-clock time, independent of a later timezone change.
  'dueAt': _localCivilIso(task.dueAt),
  'reminderAt': _localCivilIso(task.reminderAt),
};

String? _localCivilIso(DateTime? value) => value == null
    ? null
    : DateTime(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
        value.millisecond,
        value.microsecond,
      ).toIso8601String();

String _generationFingerprint(FocusTask task) => sha256
    .convert(
      utf8.encode(
        jsonEncode({
          'title': task.title,
          'note': task.note,
          'projectId': task.projectId,
          'parentId': task.parentId,
          'priority': task.priority.name,
          'estimatedPomodoros': task.estimatedPomodoros,
          'dueAt': task.dueAt == null
              ? null
              : task.dueAt!.millisecondsSinceEpoch ~/ 1000,
          'reminderAt': task.reminderAt == null
              ? null
              : task.reminderAt!.millisecondsSinceEpoch ~/ 1000,
          'recurrence': task.recurrence,
          'sortOrder': task.sortOrder,
          'createdAt': task.createdAt.millisecondsSinceEpoch ~/ 1000,
          'seriesId': task.seriesId,
          'occurrenceKey': task.occurrenceKey,
          'generatedFromTaskId': task.generatedFromTaskId,
        }),
      ),
    )
    .toString();
