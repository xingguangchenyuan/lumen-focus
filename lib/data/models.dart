import 'dart:math';

final _random = Random.secure();
const _unchanged = Object();

String newId() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

enum TimerPhase { focus, shortBreak, longBreak }

enum TaskPriority { none, low, medium, high }

enum GoalKind { dailyPomodoros, dailyMinutes, weeklyMinutes, projectMinutes }

class FocusTask {
  const FocusTask({
    required this.id,
    required this.title,
    required this.createdAt,
    this.note = '',
    this.projectId,
    this.parentId,
    this.priority = TaskPriority.none,
    this.estimatedPomodoros = 1,
    this.completedPomodoros = 0,
    this.dueAt,
    this.reminderAt,
    this.recurrence = '',
    this.sortOrder = 0,
    this.isCompleted = false,
    this.completedAt,
    this.seriesId,
    this.occurrenceKey,
    this.generatedFromTaskId,
    this.generatedFingerprint,
  });

  final String id, title, note, recurrence;
  final String? projectId, parentId;
  // Civil occurrence keys survive timezone changes. Nullable metadata preserves v1 tasks.
  final String? seriesId,
      occurrenceKey,
      generatedFromTaskId,
      generatedFingerprint;
  final TaskPriority priority;
  final int estimatedPomodoros, completedPomodoros, sortOrder;
  final DateTime? dueAt, reminderAt, completedAt;
  final DateTime createdAt;
  final bool isCompleted;

  FocusTask copyWith({
    String? id,
    String? title,
    String? note,
    Object? projectId = _unchanged,
    Object? parentId = _unchanged,
    TaskPriority? priority,
    int? estimatedPomodoros,
    int? completedPomodoros,
    Object? dueAt = _unchanged,
    Object? reminderAt = _unchanged,
    String? recurrence,
    int? sortOrder,
    bool? isCompleted,
    Object? completedAt = _unchanged,
    DateTime? createdAt,
    Object? seriesId = _unchanged,
    Object? occurrenceKey = _unchanged,
    Object? generatedFromTaskId = _unchanged,
    Object? generatedFingerprint = _unchanged,
  }) => FocusTask(
    id: id ?? this.id,
    title: title ?? this.title,
    note: note ?? this.note,
    projectId: identical(projectId, _unchanged)
        ? this.projectId
        : projectId as String?,
    parentId: identical(parentId, _unchanged)
        ? this.parentId
        : parentId as String?,
    priority: priority ?? this.priority,
    estimatedPomodoros: estimatedPomodoros ?? this.estimatedPomodoros,
    completedPomodoros: completedPomodoros ?? this.completedPomodoros,
    dueAt: identical(dueAt, _unchanged) ? this.dueAt : dueAt as DateTime?,
    reminderAt: identical(reminderAt, _unchanged)
        ? this.reminderAt
        : reminderAt as DateTime?,
    recurrence: recurrence ?? this.recurrence,
    sortOrder: sortOrder ?? this.sortOrder,
    isCompleted: isCompleted ?? this.isCompleted,
    completedAt: identical(completedAt, _unchanged)
        ? this.completedAt
        : completedAt as DateTime?,
    createdAt: createdAt ?? this.createdAt,
    seriesId: identical(seriesId, _unchanged)
        ? this.seriesId
        : seriesId as String?,
    occurrenceKey: identical(occurrenceKey, _unchanged)
        ? this.occurrenceKey
        : occurrenceKey as String?,
    generatedFromTaskId: identical(generatedFromTaskId, _unchanged)
        ? this.generatedFromTaskId
        : generatedFromTaskId as String?,
    generatedFingerprint: identical(generatedFingerprint, _unchanged)
        ? this.generatedFingerprint
        : generatedFingerprint as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': _date(createdAt),
    'note': note,
    'projectId': projectId,
    'parentId': parentId,
    'priority': priority.name,
    'estimatedPomodoros': estimatedPomodoros,
    'completedPomodoros': completedPomodoros,
    'dueAt': _date(dueAt),
    'reminderAt': _date(reminderAt),
    'recurrence': recurrence,
    'sortOrder': sortOrder,
    'isCompleted': isCompleted,
    'completedAt': _date(completedAt),
    'seriesId': seriesId,
    'occurrenceKey': occurrenceKey,
    'generatedFromTaskId': generatedFromTaskId,
    'generatedFingerprint': generatedFingerprint,
  };

  factory FocusTask.fromJson(Map<String, dynamic> json) => FocusTask(
    id: json['id'] as String,
    title: json['title'] as String,
    createdAt: _parseDate(json['createdAt'])!,
    note: json['note'] as String? ?? '',
    projectId: json['projectId'] as String?,
    parentId: json['parentId'] as String?,
    priority: TaskPriority.values.byName(json['priority'] as String? ?? 'none'),
    estimatedPomodoros: json['estimatedPomodoros'] as int? ?? 1,
    completedPomodoros: json['completedPomodoros'] as int? ?? 0,
    dueAt: _parseDate(json['dueAt']),
    reminderAt: _parseDate(json['reminderAt']),
    recurrence: json['recurrence'] as String? ?? '',
    sortOrder: json['sortOrder'] as int? ?? 0,
    isCompleted: json['isCompleted'] as bool? ?? false,
    completedAt: _parseDate(json['completedAt']),
    seriesId: json['seriesId'] as String?,
    occurrenceKey: json['occurrenceKey'] as String?,
    generatedFromTaskId: json['generatedFromTaskId'] as String?,
    generatedFingerprint: json['generatedFingerprint'] as String?,
  );
}

class RecurrenceException {
  const RecurrenceException({
    required this.seriesId,
    required this.occurrenceKey,
    this.template,
  });

  final String seriesId;
  final String occurrenceKey;
  final FocusTask? template;

  Map<String, dynamic> toJson() => {
    'seriesId': seriesId,
    'occurrenceKey': occurrenceKey,
    if (template != null) 'template': _recurrenceTemplateMap(template!),
  };

  factory RecurrenceException.fromJson(Map<String, dynamic> json) {
    final template = json['template'];
    return RecurrenceException(
      seriesId: json['seriesId'] as String,
      occurrenceKey: json['occurrenceKey'] as String,
      template: template == null
          ? null
          : FocusTask.fromJson(template as Map<String, dynamic>),
    );
  }
}

class RecurringSeries {
  const RecurringSeries({
    required this.seriesId,
    required this.template,
    required this.enabled,
    this.excludedDates = const <String>[],
  });

  final String seriesId;
  final FocusTask template;
  final bool enabled;
  final List<String> excludedDates;

  Map<String, dynamic> toJson() => {
    'seriesId': seriesId,
    'template': _recurrenceTemplateMap(template),
    'enabled': enabled,
    'excludedDates': excludedDates,
  };

  factory RecurringSeries.fromJson(Map<String, dynamic> json) =>
      RecurringSeries(
        seriesId: json['seriesId'] as String,
        template: FocusTask.fromJson(json['template'] as Map<String, dynamic>),
        enabled: json['enabled'] as bool? ?? true,
        excludedDates: [
          for (final date in (json['excludedDates'] as List? ?? const []))
            date as String,
        ],
      );
}

class FocusProject {
  const FocusProject({
    required this.id,
    required this.name,
    this.color = 0xff9daaff,
    this.icon = 'folder',
    this.sortOrder = 0,
  });
  final String id, name, icon;
  final int color, sortOrder;

  FocusProject copyWith({
    String? id,
    String? name,
    int? color,
    String? icon,
    int? sortOrder,
  }) => FocusProject(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    icon: icon ?? this.icon,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'icon': icon,
    'sortOrder': sortOrder,
  };
  factory FocusProject.fromJson(Map<String, dynamic> json) => FocusProject(
    id: json['id'] as String,
    name: json['name'] as String,
    color: json['color'] as int? ?? 0xff9daaff,
    icon: json['icon'] as String? ?? 'folder',
    sortOrder: json['sortOrder'] as int? ?? 0,
  );
}

/// A half-open interval during which the timer actually ran. Gaps are pauses.
class FocusInterval {
  const FocusInterval({required this.startedAt, required this.endedAt});
  final DateTime startedAt, endedAt;
  Duration get duration => endedAt.difference(startedAt);
  Map<String, dynamic> toJson() => {
    'startedAt': _date(startedAt),
    'endedAt': _date(endedAt),
  };
  factory FocusInterval.fromJson(Map<String, dynamic> json) => FocusInterval(
    startedAt: _parseDate(json['startedAt'])!,
    endedAt: _parseDate(json['endedAt'])!,
  );
}

class FocusSession {
  const FocusSession({
    required this.id,
    required this.phase,
    required this.startedAt,
    required this.endedAt,
    required this.plannedSeconds,
    required this.actualSeconds,
    this.taskId,
    this.taskTitle,
    this.projectId,
    this.completed = true,
    this.note = '',
    this.rating,
    this.countedForTask = false,
    this.intervals,
  });
  final String id, note;
  final String? taskId, taskTitle, projectId;
  final TimerPhase phase;
  final DateTime startedAt, endedAt;
  final int plannedSeconds, actualSeconds;
  final bool completed, countedForTask;
  final int? rating;

  /// Null means legacy timing precision is unknown, never an invented run segment.
  final List<FocusInterval>? intervals;

  FocusSession copyWith({
    String? id,
    TimerPhase? phase,
    DateTime? startedAt,
    DateTime? endedAt,
    int? plannedSeconds,
    int? actualSeconds,
    Object? taskId = _unchanged,
    Object? taskTitle = _unchanged,
    Object? projectId = _unchanged,
    bool? completed,
    String? note,
    Object? rating = _unchanged,
    bool? countedForTask,
    Object? intervals = _unchanged,
  }) => FocusSession(
    id: id ?? this.id,
    phase: phase ?? this.phase,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    plannedSeconds: plannedSeconds ?? this.plannedSeconds,
    actualSeconds: actualSeconds ?? this.actualSeconds,
    taskId: identical(taskId, _unchanged) ? this.taskId : taskId as String?,
    taskTitle: identical(taskTitle, _unchanged)
        ? this.taskTitle
        : taskTitle as String?,
    projectId: identical(projectId, _unchanged)
        ? this.projectId
        : projectId as String?,
    completed: completed ?? this.completed,
    note: note ?? this.note,
    rating: identical(rating, _unchanged) ? this.rating : rating as int?,
    countedForTask: countedForTask ?? this.countedForTask,
    intervals: identical(intervals, _unchanged)
        ? this.intervals
        : (intervals == null
              ? null
              : List<FocusInterval>.unmodifiable(
                  intervals as List<FocusInterval>,
                )),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'phase': phase.name,
    'startedAt': _date(startedAt),
    'endedAt': _date(endedAt),
    'plannedSeconds': plannedSeconds,
    'actualSeconds': actualSeconds,
    'taskId': taskId,
    'taskTitle': taskTitle,
    'projectId': projectId,
    'completed': completed,
    'note': note,
    'rating': rating,
    'countedForTask': countedForTask,
    if (intervals != null)
      'intervals': intervals!.map((part) => part.toJson()).toList(),
  };
  factory FocusSession.fromJson(Map<String, dynamic> json) => FocusSession(
    id: json['id'] as String,
    phase: TimerPhase.values.byName(json['phase'] as String),
    startedAt: _parseDate(json['startedAt'])!,
    endedAt: _parseDate(json['endedAt'])!,
    plannedSeconds: json['plannedSeconds'] as int,
    actualSeconds: json['actualSeconds'] as int,
    taskId: json['taskId'] as String?,
    taskTitle: json['taskTitle'] as String?,
    projectId: json['projectId'] as String?,
    completed: json['completed'] as bool? ?? true,
    note: json['note'] as String? ?? '',
    rating: json['rating'] as int?,
    countedForTask: json['countedForTask'] as bool? ?? false,
    intervals: json['intervals'] == null
        ? null
        : List<FocusInterval>.unmodifiable(
            (json['intervals'] as List).map(
              (part) => FocusInterval.fromJson(part as Map<String, dynamic>),
            ),
          ),
  );
}

class FocusGoal {
  const FocusGoal({
    required this.id,
    required this.kind,
    required this.target,
    this.projectId,
    this.enabled = true,
  });
  final String id;
  final GoalKind kind;
  final int target;
  final String? projectId;
  final bool enabled;

  FocusGoal copyWith({
    String? id,
    GoalKind? kind,
    int? target,
    Object? projectId = _unchanged,
    bool? enabled,
  }) => FocusGoal(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    target: target ?? this.target,
    projectId: identical(projectId, _unchanged)
        ? this.projectId
        : projectId as String?,
    enabled: enabled ?? this.enabled,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'target': target,
    'projectId': projectId,
    'enabled': enabled,
  };
  factory FocusGoal.fromJson(Map<String, dynamic> json) => FocusGoal(
    id: json['id'] as String,
    kind: GoalKind.values.byName(json['kind'] as String),
    target: json['target'] as int,
    projectId: json['projectId'] as String?,
    enabled: json['enabled'] as bool? ?? true,
  );
}

class FocusSchedule {
  const FocusSchedule({
    required this.id,
    required this.hour,
    required this.minute,
    required this.weekdays,
    this.taskId,
    this.enabled = true,
  });
  final String id;
  final int hour, minute;
  final List<int> weekdays;
  final String? taskId;
  final bool enabled;

  FocusSchedule copyWith({
    String? id,
    int? hour,
    int? minute,
    List<int>? weekdays,
    Object? taskId = _unchanged,
    bool? enabled,
  }) => FocusSchedule(
    id: id ?? this.id,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    weekdays: weekdays ?? this.weekdays,
    taskId: identical(taskId, _unchanged) ? this.taskId : taskId as String?,
    enabled: enabled ?? this.enabled,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'hour': hour,
    'minute': minute,
    'weekdays': weekdays,
    'taskId': taskId,
    'enabled': enabled,
  };
  factory FocusSchedule.fromJson(Map<String, dynamic> json) => FocusSchedule(
    id: json['id'] as String,
    hour: json['hour'] as int,
    minute: json['minute'] as int,
    weekdays: List<int>.unmodifiable((json['weekdays'] as List).cast<int>()),
    taskId: json['taskId'] as String?,
    enabled: json['enabled'] as bool? ?? true,
  );
}

class TimerPreset {
  const TimerPreset({
    required this.id,
    required this.name,
    required this.focusMinutes,
    required this.shortBreakMinutes,
    required this.longBreakMinutes,
    required this.longBreakEvery,
  });
  final String id, name;
  final int focusMinutes, shortBreakMinutes, longBreakMinutes, longBreakEvery;

  TimerPreset copyWith({
    String? id,
    String? name,
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? longBreakEvery,
  }) => TimerPreset(
    id: id ?? this.id,
    name: name ?? this.name,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
    longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
    longBreakEvery: longBreakEvery ?? this.longBreakEvery,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'focusMinutes': focusMinutes,
    'shortBreakMinutes': shortBreakMinutes,
    'longBreakMinutes': longBreakMinutes,
    'longBreakEvery': longBreakEvery,
  };
  factory TimerPreset.fromJson(Map<String, dynamic> json) => TimerPreset(
    id: json['id'] as String,
    name: json['name'] as String,
    focusMinutes: json['focusMinutes'] as int,
    shortBreakMinutes: json['shortBreakMinutes'] as int,
    longBreakMinutes: json['longBreakMinutes'] as int,
    longBreakEvery: json['longBreakEvery'] as int,
  );
}

Map<String, dynamic> _recurrenceTemplateMap(FocusTask template) => {
  ...template.toJson(),
  'dueAt': _civilDateTime(template.dueAt),
  'reminderAt': _civilDateTime(template.reminderAt),
};

String? _civilDateTime(DateTime? value) => value == null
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

String? _date(DateTime? date) => date?.toUtc().toIso8601String();
DateTime? _parseDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toLocal();
