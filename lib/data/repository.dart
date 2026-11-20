import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import 'database.dart';
import 'models.dart';
import 'recurrence.dart';
import 'snapshot.dart';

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

  Future<void> saveTask(FocusTask task) => saveTasks([task]);

  Future<void> saveTasks(List<FocusTask> tasks) => database.transaction(
    () async {
      final before = {
        for (final row in await _taskQuery().get()) row.id: _task(row),
      };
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
        if (value.parentId != null) await _markTaskTouched(value.parentId!);
      }
    },
  );

  Future<void> deleteTask(String id) => deleteTasks([id]);

  Future<void> deleteTasks(List<String> ids) async {
    if (ids.isEmpty) return;
    await (database.delete(
      database.tasks,
    )..where((row) => row.id.isIn(ids))).go();
  }

  /// One transactional command owns recurrence creation and completion undo.
  /// Civil series/date identity is unique even under repeated concurrent calls.
  Future<void> setTaskCompleted(String id, bool completed, {DateTime? now}) =>
      database.transaction(
        () => _setTaskCompleted(id, completed, now ?? DateTime.now()),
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

    final instanceDay = task.occurrenceKey == null
        ? _civilDay(task.dueAt ?? now)
        : DateTime.parse(task.occurrenceKey!);
    final today = _civilDay(now);
    final dueDay = _civilDay(task.dueAt ?? instanceDay);
    var base = instanceDay.isAfter(today) ? instanceDay : today;
    if (dueDay.isAfter(base)) base = dueDay;
    final next = TaskRecurrence.nextOccurrence(
      recurrence,
      DateTime(base.year, base.month, base.day + 1),
    );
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
    var generated = task.copyWith(
      id: newId(),
      dueAt: _withTime(next, task.dueAt),
      // A missing reminder stays missing. Deadline defaults are separate.
      reminderAt: task.reminderAt == null
          ? null
          : _withTime(next, task.reminderAt),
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

  Future<({List<FocusTask> tasks, List<FocusSchedule> schedules})>
  readPlanState() => database.transaction(
    () async => (
      tasks: (await _taskQuery().get()).map(_task).toList(),
      schedules: (await _scheduleQuery().get()).map(_schedule).toList(),
    ),
  );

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
      });
    });
  }

  Future<void> clearAll() => database.transaction(_clear);

  Future<void> _clear() async {
    await database.delete(database.sessions).go();
    await database.delete(database.schedules).go();
    await database.delete(database.goals).go();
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
