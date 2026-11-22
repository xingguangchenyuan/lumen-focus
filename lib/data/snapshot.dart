import '../core/timer_limits.dart';
import 'models.dart';

/// Versioned, portable data exchanged at the repository boundary.
class FocusSnapshot {
  const FocusSnapshot({
    required this.tasks,
    required this.projects,
    required this.sessions,
    required this.goals,
    required this.schedules,
    required this.presets,
  });

  final List<FocusTask> tasks;
  final List<FocusProject> projects;
  final List<FocusSession> sessions;
  final List<FocusGoal> goals;
  final List<FocusSchedule> schedules;
  final List<TimerPreset> presets;

  Map<String, dynamic> toJson() => {
    'version': 2,
    'tasks': tasks.map((value) => value.toJson()).toList(),
    'projects': projects.map((value) => value.toJson()).toList(),
    'sessions': sessions.map((value) => value.toJson()).toList(),
    'goals': goals.map((value) => value.toJson()).toList(),
    'schedules': schedules.map((value) => value.toJson()).toList(),
    'presets': presets.map((value) => value.toJson()).toList(),
  };

  factory FocusSnapshot.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 && json['version'] != 2) {
      throw const FormatException('Unsupported database snapshot');
    }
    final snapshot = FocusSnapshot(
      tasks: _read(json, 'tasks', FocusTask.fromJson, (item) => item.id),
      projects: _read(
        json,
        'projects',
        FocusProject.fromJson,
        (item) => item.id,
      ),
      sessions: _read(
        json,
        'sessions',
        FocusSession.fromJson,
        (item) => item.id,
      ),
      goals: _read(json, 'goals', FocusGoal.fromJson, (item) => item.id),
      schedules: _read(
        json,
        'schedules',
        FocusSchedule.fromJson,
        (item) => item.id,
      ),
      presets: _read(json, 'presets', TimerPreset.fromJson, (item) => item.id),
    );
    snapshot._validate();
    return snapshot;
  }

  static List<T> _read<T>(
    Map<String, dynamic> json,
    String section,
    T Function(Map<String, dynamic>) decode,
    String Function(T) idOf,
  ) {
    final mapList = json[section];
    if (mapList is! List || mapList.length > 50000) {
      throw FormatException('Invalid $section list');
    }
    final ids = <String>{};
    return mapList.map((row) {
      try {
        final value = decode(row as Map<String, dynamic>);
        final id = idOf(value);
        if (id.trim().isEmpty || id.length > 160 || !ids.add(id)) {
          throw const FormatException('Invalid ID');
        }
        return value;
      } on Object {
        throw FormatException('Invalid $section row');
      }
    }).toList();
  }

  void _validate() {
    validateTasks(tasks);
    for (final project in projects) {
      if (project.name.trim().isEmpty ||
          project.name.length > 1000 ||
          project.color < 0 ||
          project.color > 0xffffffff) {
        throw const FormatException('Invalid project');
      }
    }
    for (final session in sessions) {
      validateFocusSession(session);
    }
    for (final goal in goals) {
      if (goal.target < 1 ||
          goal.target > 100000 ||
          (goal.kind == GoalKind.projectMinutes && goal.projectId == null)) {
        throw const FormatException('Invalid goal');
      }
    }
    for (final plan in schedules) {
      if (plan.hour < 0 ||
          plan.hour > 23 ||
          plan.minute < 0 ||
          plan.minute > 59 ||
          plan.weekdays.length > 7 ||
          plan.weekdays.any((day) => day < 1 || day > 7) ||
          plan.weekdays.toSet().length != plan.weekdays.length) {
        throw const FormatException('Invalid schedule');
      }
    }
    for (final preset in presets) {
      if (preset.name.trim().isEmpty ||
          preset.name.length > 1000 ||
          preset.focusMinutes < minTimerMinutes ||
          preset.focusMinutes > maxFocusMinutes ||
          preset.shortBreakMinutes < 1 ||
          preset.shortBreakMinutes > 60 ||
          preset.longBreakMinutes < 1 ||
          preset.longBreakMinutes > 120 ||
          preset.longBreakEvery < 1 ||
          preset.longBreakEvery > 12) {
        throw const FormatException('Invalid timer preset');
      }
    }
  }
}

/// Shared by import/export and repository writes. Missing historical parents are
/// permitted; actual cycles are rejected without recursion or a depth limit.
void validateTasks(Iterable<FocusTask> tasks) {
  final byId = <String, FocusTask>{};
  final occurrences = <String>{};
  for (final task in tasks) {
    if (task.id.trim().isEmpty ||
        task.id.length > 160 ||
        byId.containsKey(task.id) ||
        task.title.trim().isEmpty ||
        task.title.length > 1000 ||
        task.note.length > 50000 ||
        task.estimatedPomodoros < 1 ||
        task.estimatedPomodoros > 10000 ||
        task.completedPomodoros < 0) {
      throw const FormatException('Invalid task');
    }
    byId[task.id] = task;
    final series = task.seriesId, occurrence = task.occurrenceKey;
    if ((series == null) != (occurrence == null) ||
        (series != null && (series.trim().isEmpty || series.length > 160))) {
      throw const FormatException('Invalid task recurrence identity');
    }
    if (occurrence != null) {
      final parsed = DateTime.tryParse(occurrence);
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(occurrence) ||
          parsed == null ||
          parsed.toIso8601String().substring(0, 10) != occurrence ||
          !occurrences.add('$series\u0000$occurrence')) {
        throw const FormatException('Invalid or duplicate task occurrence');
      }
    }
    if (task.generatedFromTaskId != null &&
        (task.generatedFromTaskId == task.id ||
            task.generatedFromTaskId!.trim().isEmpty ||
            task.generatedFromTaskId!.length > 160 ||
            series == null)) {
      throw const FormatException('Invalid generated task origin');
    }
    if (task.generatedFingerprint != null &&
        (task.generatedFromTaskId == null ||
            !RegExp(
              r'^[0-9a-f]{64}$',
              caseSensitive: false,
            ).hasMatch(task.generatedFingerprint!))) {
      throw const FormatException('Invalid generated task fingerprint');
    }
  }
  final finished = <String>{};
  for (final id in byId.keys) {
    final ancestors = <String>{};
    String? cursor = id;
    while (cursor != null &&
        byId.containsKey(cursor) &&
        !finished.contains(cursor)) {
      if (!ancestors.add(cursor)) {
        throw const FormatException('Invalid task hierarchy');
      }
      cursor = byId[cursor]!.parentId;
    }
    finished.addAll(ancestors);
  }
}

void validateFocusSession(FocusSession session) {
  if (session.endedAt.isBefore(session.startedAt) ||
      session.actualSeconds < 0 ||
      session.plannedSeconds < 0 ||
      session.note.length > 50000 ||
      (session.rating != null &&
          (session.rating! < 1 || session.rating! > 5)) ||
      (session.countedForTask &&
          (session.taskId == null ||
              !session.completed ||
              session.phase != TimerPhase.focus))) {
    throw const FormatException('Invalid session');
  }
  final intervals = session.intervals;
  if (intervals == null) return; // v1 precision is genuinely unknown.
  if (intervals.length > 100000) {
    throw const FormatException('Too many focus intervals');
  }
  var elapsedMicroseconds = 0;
  DateTime? previousEnd;
  for (final interval in intervals) {
    if (!interval.endedAt.isAfter(interval.startedAt) ||
        interval.startedAt.isBefore(session.startedAt) ||
        interval.endedAt.isAfter(session.endedAt) ||
        (previousEnd != null && interval.startedAt.isBefore(previousEnd))) {
      throw const FormatException('Invalid focus intervals');
    }
    elapsedMicroseconds += interval.duration.inMicroseconds;
    previousEnd = interval.endedAt;
  }
  // Actual seconds are floored only after summing real runs, allowing fractional
  // boundaries but no invented activity or seconds stretched across pause gaps.
  if (elapsedMicroseconds ~/ Duration.microsecondsPerSecond !=
      session.actualSeconds) {
    throw const FormatException('Focus intervals do not match actual duration');
  }
}
