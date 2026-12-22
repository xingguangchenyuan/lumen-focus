import '../../../core/timer_limits.dart';
import '../../../data/models.dart';

/// The clock is a projection of [endAt], never a decrementing counter.
enum TimerStatus { idle, running, paused, finished }

/// Persist the affected identity and cause separately from the current phase.
/// An automatic break must not overwrite the focus interval's completion cue.
enum TimerTransition {
  reconcile,
  start,
  pause,
  resume,
  complete,
  abandon,
  reset,
}

/// Minute ceiling for [phase]. Focus is intentionally much longer than breaks.
int maxMinutesForPhase(TimerPhase phase) => switch (phase) {
  TimerPhase.focus => maxFocusMinutes,
  TimerPhase.shortBreak => maxShortBreakMinutes,
  TimerPhase.longBreak => maxLongBreakMinutes,
};

class TimerConfiguration {
  const TimerConfiguration({
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.longBreakEvery = 4,
    this.autoStartBreak = false,
    this.autoStartFocus = false,
    this.strictMode = false,
  });

  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int longBreakEvery;
  final bool autoStartBreak;
  final bool autoStartFocus;
  final bool strictMode;

  int minutesFor(TimerPhase phase) => switch (phase) {
    TimerPhase.focus => focusMinutes.clamp(minTimerMinutes, maxFocusMinutes),
    TimerPhase.shortBreak => shortBreakMinutes.clamp(
      minTimerMinutes,
      maxShortBreakMinutes,
    ),
    TimerPhase.longBreak => longBreakMinutes.clamp(
      minTimerMinutes,
      maxLongBreakMinutes,
    ),
  };

  int maxMinutesFor(TimerPhase phase) => maxMinutesForPhase(phase);

  TimerPhase breakAfter(int completedRounds) =>
      completedRounds > 0 && completedRounds % longBreakEvery.clamp(1, 12) == 0
      ? TimerPhase.longBreak
      : TimerPhase.shortBreak;
}

/// A durable outbox item. Its ID and real active intervals survive retries.
class TimerCompletion {
  const TimerCompletion({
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
    this.intervals,
  });

  final String id;
  final TimerPhase phase;
  final DateTime startedAt;
  final DateTime endedAt;
  final int plannedSeconds;
  final int actualSeconds;
  final String? taskId;
  final String? taskTitle;
  final String? projectId;
  final bool completed;
  final String note;
  final int? rating;

  /// Null means an older journal did not know where pauses occurred.
  final List<FocusInterval>? intervals;

  FocusSession toSession() => FocusSession(
    id: id,
    phase: phase,
    startedAt: startedAt,
    endedAt: endedAt,
    plannedSeconds: plannedSeconds,
    actualSeconds: actualSeconds,
    taskId: taskId,
    taskTitle: taskTitle,
    projectId: projectId,
    completed: completed,
    note: note,
    rating: rating,
    intervals: intervals,
  );

  TimerCompletion withReview(String note, int? rating) => TimerCompletion(
    id: id,
    phase: phase,
    startedAt: startedAt,
    endedAt: endedAt,
    plannedSeconds: plannedSeconds,
    actualSeconds: actualSeconds,
    taskId: taskId,
    taskTitle: taskTitle,
    projectId: projectId,
    completed: completed,
    note: note.trim(),
    rating: rating?.clamp(1, 5),
    intervals: intervals,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'phase': phase.name,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt.toIso8601String(),
    'plannedSeconds': plannedSeconds,
    'actualSeconds': actualSeconds,
    'taskId': taskId,
    'taskTitle': taskTitle,
    'projectId': projectId,
    'completed': completed,
    'note': note,
    'rating': rating,
    if (intervals != null)
      'intervals': intervals!.map((part) => part.toJson()).toList(),
  };

  factory TimerCompletion.fromJson(Map<String, dynamic> json) {
    final result = TimerCompletion(
      id: json['id'] as String,
      phase: TimerPhase.values.byName(json['phase'] as String),
      startedAt: DateTime.parse(json['startedAt'] as String),
      endedAt: DateTime.parse(json['endedAt'] as String),
      plannedSeconds: (json['plannedSeconds'] as num).toInt().clamp(
        1,
        maxTimerSeconds,
      ),
      actualSeconds: (json['actualSeconds'] as num).toInt().clamp(
        0,
        maxTimerSeconds,
      ),
      taskId: json['taskId'] as String?,
      taskTitle: json['taskTitle'] as String?,
      projectId: json['projectId'] as String?,
      completed: json['completed'] as bool? ?? true,
      note: json['note'] as String? ?? '',
      rating: (json['rating'] as num?)?.toInt().clamp(1, 5),
      intervals: _readIntervals(json['intervals']),
    );
    _validateIntervals(
      result.intervals,
      start: result.startedAt,
      end: result.endedAt,
      actualSeconds: result.actualSeconds,
    );
    return result;
  }
}

const _unchanged = Object();

class TimerState {
  const TimerState({
    this.status = TimerStatus.idle,
    this.phase = TimerPhase.focus,
    this.plannedSeconds = 1500,
    this.pausedRemaining = const Duration(minutes: 25),
    this.endAt,
    this.startedAt,
    this.sessionId,
    this.taskId,
    this.taskTitle,
    this.projectId,
    this.note = '',
    this.completedRounds = 0,
    this.immersive = false,
    this.pendingCompletion,
    this.settlement,
    this.settlementPending = false,
    this.nextPhase,
    this.nextAutoStart = false,
    this.intervals,
    this.runningSegmentAt,
    this.lastCompletion,
    this.transition = TimerTransition.reconcile,
    this.transitionSessionId,
    this.originalDeadline,
    this.revision = 0,
    this.controlGeneration = 0,
    this.controlChangedAt,
    this.error,
  });

  final TimerStatus status;
  final TimerPhase phase;
  final int plannedSeconds;
  final Duration pausedRemaining;
  final DateTime? endAt;
  final DateTime? startedAt;
  final String? sessionId;
  final String? taskId;
  final String? taskTitle;
  final String? projectId;
  final String note;
  final int completedRounds;
  final bool immersive;
  final TimerCompletion? pendingCompletion;
  final TimerCompletion? settlement;
  final bool settlementPending;
  final TimerPhase? nextPhase;
  final bool nextAutoStart;
  final String? error;

  /// Closed active segments. Null preserves unknown timing in v1 journals.
  final List<FocusInterval>? intervals;
  final DateTime? runningSegmentAt;
  final TimerCompletion? lastCompletion;
  final TimerTransition transition;
  final String? transitionSessionId;
  final DateTime? originalDeadline;
  final int revision;
  final int controlGeneration;
  final DateTime? controlChangedAt;

  bool get isActive =>
      status == TimerStatus.running || status == TimerStatus.paused;

  Duration remainingAt(DateTime now) {
    final Duration remaining = switch (status) {
      TimerStatus.running => endAt?.difference(now) ?? Duration.zero,
      TimerStatus.paused => pausedRemaining,
      TimerStatus.idle => Duration(seconds: plannedSeconds),
      TimerStatus.finished => Duration.zero,
    };
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Close only the segment actually opened by this journal. Never infer a
  /// historical segment for old journals that did not store interval evidence.
  List<FocusInterval>? closedIntervalsAt(DateTime at) {
    final closed = intervals;
    if (closed == null) return null;
    final opened = runningSegmentAt;
    if (opened == null) return List.unmodifiable(closed);
    final deadline = endAt;
    final until = deadline != null && deadline.isBefore(at) ? deadline : at;
    return List.unmodifiable([
      ...closed,
      if (until.isAfter(opened))
        FocusInterval(startedAt: opened, endedAt: until),
    ]);
  }

  double progressAt(DateTime now) =>
      (remainingAt(now).inMicroseconds / (plannedSeconds * 1000000)).clamp(
        0,
        1,
      );

  TimerState copyWith({
    TimerStatus? status,
    TimerPhase? phase,
    int? plannedSeconds,
    Duration? pausedRemaining,
    Object? endAt = _unchanged,
    Object? startedAt = _unchanged,
    Object? sessionId = _unchanged,
    Object? taskId = _unchanged,
    Object? taskTitle = _unchanged,
    Object? projectId = _unchanged,
    String? note,
    int? completedRounds,
    bool? immersive,
    Object? pendingCompletion = _unchanged,
    Object? settlement = _unchanged,
    bool? settlementPending,
    Object? nextPhase = _unchanged,
    bool? nextAutoStart,
    Object? intervals = _unchanged,
    Object? runningSegmentAt = _unchanged,
    Object? lastCompletion = _unchanged,
    TimerTransition? transition,
    Object? transitionSessionId = _unchanged,
    Object? originalDeadline = _unchanged,
    int? revision,
    int? controlGeneration,
    Object? controlChangedAt = _unchanged,
    Object? error = _unchanged,
  }) => TimerState(
    status: status ?? this.status,
    phase: phase ?? this.phase,
    plannedSeconds: plannedSeconds ?? this.plannedSeconds,
    pausedRemaining: pausedRemaining ?? this.pausedRemaining,
    endAt: identical(endAt, _unchanged) ? this.endAt : endAt as DateTime?,
    startedAt: identical(startedAt, _unchanged)
        ? this.startedAt
        : startedAt as DateTime?,
    sessionId: identical(sessionId, _unchanged)
        ? this.sessionId
        : sessionId as String?,
    taskId: identical(taskId, _unchanged) ? this.taskId : taskId as String?,
    taskTitle: identical(taskTitle, _unchanged)
        ? this.taskTitle
        : taskTitle as String?,
    projectId: identical(projectId, _unchanged)
        ? this.projectId
        : projectId as String?,
    note: note ?? this.note,
    completedRounds: completedRounds ?? this.completedRounds,
    immersive: immersive ?? this.immersive,
    pendingCompletion: identical(pendingCompletion, _unchanged)
        ? this.pendingCompletion
        : pendingCompletion as TimerCompletion?,
    settlement: identical(settlement, _unchanged)
        ? this.settlement
        : settlement as TimerCompletion?,
    settlementPending: settlementPending ?? this.settlementPending,
    nextPhase: identical(nextPhase, _unchanged)
        ? this.nextPhase
        : nextPhase as TimerPhase?,
    nextAutoStart: nextAutoStart ?? this.nextAutoStart,
    intervals: identical(intervals, _unchanged)
        ? this.intervals
        : intervals == null
        ? null
        : List<FocusInterval>.unmodifiable(intervals as List<FocusInterval>),
    runningSegmentAt: identical(runningSegmentAt, _unchanged)
        ? this.runningSegmentAt
        : runningSegmentAt as DateTime?,
    lastCompletion: identical(lastCompletion, _unchanged)
        ? this.lastCompletion
        : lastCompletion as TimerCompletion?,
    transition: transition ?? this.transition,
    transitionSessionId: identical(transitionSessionId, _unchanged)
        ? this.transitionSessionId
        : transitionSessionId as String?,
    originalDeadline: identical(originalDeadline, _unchanged)
        ? this.originalDeadline
        : originalDeadline as DateTime?,
    revision: revision ?? this.revision,
    controlGeneration: controlGeneration ?? this.controlGeneration,
    controlChangedAt: identical(controlChangedAt, _unchanged)
        ? this.controlChangedAt
        : controlChangedAt as DateTime?,
    error: identical(error, _unchanged) ? this.error : error as String?,
  );

  Map<String, Object?> toJson() => {
    'version': 2,
    'status': status.name,
    'phase': phase.name,
    'plannedSeconds': plannedSeconds,
    'pausedMicros': pausedRemaining.inMicroseconds,
    'endAt': endAt?.toIso8601String(),
    'startedAt': startedAt?.toIso8601String(),
    'sessionId': sessionId,
    'taskId': taskId,
    'taskTitle': taskTitle,
    'projectId': projectId,
    'note': note,
    'completedRounds': completedRounds,
    'immersive': immersive,
    'pendingCompletion': pendingCompletion?.toJson(),
    'settlement': settlement?.toJson(),
    'settlementPending': settlementPending,
    'nextPhase': nextPhase?.name,
    'nextAutoStart': nextAutoStart,
    if (intervals != null)
      'intervals': intervals!.map((part) => part.toJson()).toList(),
    'runningSegmentAt': runningSegmentAt?.toIso8601String(),
    'lastCompletion': lastCompletion?.toJson(),
    'transition': transition.name,
    'transitionSessionId': transitionSessionId,
    'originalDeadline': originalDeadline?.toIso8601String(),
    'revision': revision,
    'controlGeneration': controlGeneration,
    'controlChangedAt': controlChangedAt?.toIso8601String(),
  };

  factory TimerState.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 && json['version'] != 2) {
      throw const FormatException('Timer version');
    }
    final result = TimerState(
      status: TimerStatus.values.byName(json['status'] as String),
      phase: TimerPhase.values.byName(json['phase'] as String),
      plannedSeconds: (json['plannedSeconds'] as num).toInt().clamp(
        60,
        maxTimerSeconds,
      ),
      pausedRemaining: Duration(
        microseconds: (json['pausedMicros'] as num).toInt().clamp(
          0,
          maxTimerSeconds * 1000000,
        ),
      ),
      endAt: DateTime.tryParse(json['endAt'] as String? ?? ''),
      startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
      sessionId: json['sessionId'] as String?,
      taskId: json['taskId'] as String?,
      taskTitle: json['taskTitle'] as String?,
      projectId: json['projectId'] as String?,
      note: json['note'] as String? ?? '',
      completedRounds: (json['completedRounds'] as num?)?.toInt() ?? 0,
      immersive: json['immersive'] as bool? ?? false,
      pendingCompletion: _readCompletion(json['pendingCompletion']),
      settlement: _readCompletion(json['settlement']),
      settlementPending: json['settlementPending'] as bool? ?? false,
      nextPhase: json['nextPhase'] == null
          ? null
          : TimerPhase.values.byName(json['nextPhase'] as String),
      nextAutoStart: json['nextAutoStart'] as bool? ?? false,
      intervals: _readIntervals(json['intervals']),
      runningSegmentAt: DateTime.tryParse(
        json['runningSegmentAt'] as String? ?? '',
      ),
      lastCompletion: _readCompletion(json['lastCompletion']),
      transition: TimerTransition.values.byName(
        json['transition'] as String? ?? 'reconcile',
      ),
      transitionSessionId: json['transitionSessionId'] as String?,
      originalDeadline:
          DateTime.tryParse(json['originalDeadline'] as String? ?? '') ??
          DateTime.tryParse(json['endAt'] as String? ?? ''),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      controlGeneration: (json['controlGeneration'] as num?)?.toInt() ?? 0,
      controlChangedAt: DateTime.tryParse(
        json['controlChangedAt'] as String? ?? '',
      ),
    );
    if (result.isActive &&
        (result.sessionId == null ||
            result.startedAt == null ||
            (result.status == TimerStatus.running && result.endAt == null))) {
      throw const FormatException('Incomplete active timer');
    }
    if (result.intervals != null && result.isActive) {
      _validateIntervals(
        result.intervals,
        start: result.startedAt!,
        end: result.runningSegmentAt ?? result.endAt,
      );
      if (result.status == TimerStatus.running &&
          result.runningSegmentAt == null) {
        throw const FormatException('Missing open timer interval');
      }
      if (result.runningSegmentAt != null &&
          (result.status != TimerStatus.running ||
              result.runningSegmentAt!.isBefore(result.startedAt!) ||
              result.runningSegmentAt!.isAfter(result.endAt!))) {
        throw const FormatException('Invalid open timer interval');
      }
    } else if (result.runningSegmentAt != null) {
      throw const FormatException('Unexpected open timer interval');
    }
    return result;
  }
}

TimerCompletion? _readCompletion(Object? json) => json == null
    ? null
    : TimerCompletion.fromJson(Map<String, dynamic>.from(json as Map));

List<FocusInterval>? _readIntervals(Object? json) => json == null
    ? null
    : List<FocusInterval>.unmodifiable(
        (json as List).map(
          (part) =>
              FocusInterval.fromJson(Map<String, dynamic>.from(part as Map)),
        ),
      );

void _validateIntervals(
  List<FocusInterval>? parts, {
  required DateTime start,
  DateTime? end,
  int? actualSeconds,
}) {
  if (parts == null) return;
  DateTime cursor = start;
  var totalMicros = 0;
  for (final part in parts) {
    if (!part.endedAt.isAfter(part.startedAt) ||
        part.startedAt.isBefore(cursor) ||
        (end != null && part.endedAt.isAfter(end))) {
      throw const FormatException('Invalid active timer intervals');
    }
    cursor = part.endedAt;
    totalMicros += part.endedAt.difference(part.startedAt).inMicroseconds;
  }
  if (actualSeconds != null &&
      (actualSeconds < 0 || actualSeconds * 1000000 > totalMicros)) {
    throw const FormatException('Timer duration exceeds active intervals');
  }
}
