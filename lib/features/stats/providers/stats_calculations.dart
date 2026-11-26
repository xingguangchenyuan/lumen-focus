import '../../../data/models.dart';

/// Calendar boundaries and allocations shared by the charts, goals and records.
DateTime dayStart(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime weekStart(DateTime value) {
  final day = dayStart(value);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String dateKey(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

enum StatsPeriod { day, week, month, year }

class StatsRange {
  const StatsRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool contains(DateTime value) =>
      !value.isBefore(start) && value.isBefore(end);
}

StatsRange periodRange(StatsPeriod period, DateTime anchor) {
  switch (period) {
    case StatsPeriod.day:
      final start = dayStart(anchor);
      return StatsRange(
        start,
        DateTime(start.year, start.month, start.day + 1),
      );
    case StatsPeriod.week:
      final start = weekStart(anchor);
      return StatsRange(
        start,
        DateTime(start.year, start.month, start.day + 7),
      );
    case StatsPeriod.month:
      return StatsRange(
        DateTime(anchor.year, anchor.month),
        DateTime(anchor.year, anchor.month + 1),
      );
    case StatsPeriod.year:
      return StatsRange(DateTime(anchor.year), DateTime(anchor.year + 1));
  }
}

DateTime shiftPeriod(StatsPeriod period, DateTime anchor, int delta) {
  switch (period) {
    case StatsPeriod.day:
      return DateTime(anchor.year, anchor.month, anchor.day + delta);
    case StatsPeriod.week:
      return DateTime(anchor.year, anchor.month, anchor.day + 7 * delta);
    case StatsPeriod.month:
      return DateTime(anchor.year, anchor.month + delta);
    case StatsPeriod.year:
      return DateTime(anchor.year + delta);
  }
}

class FocusTotals {
  const FocusTotals({this.seconds = 0, this.pomodoros = 0});
  final int seconds;
  final int pomodoros;
  double get minutes => seconds / 60;
}

class FocusBucket {
  const FocusBucket({
    required this.start,
    required this.end,
    required this.seconds,
  });
  final DateTime start;
  final DateTime end;
  final int seconds;
  double get minutes => seconds / 60;
}

class ProjectShare {
  const ProjectShare({required this.projectId, required this.seconds});
  final String? projectId;
  final int seconds;
}

class TaskShare {
  const TaskShare({
    required this.taskId,
    required this.title,
    required this.seconds,
  });
  final String? taskId;
  final String? title;
  final int seconds;
}

class FocusStatistics {
  FocusStatistics(Iterable<FocusSession> sessions)
    : sessions =
          sessions
              .where(
                (session) =>
                    session.phase == TimerPhase.focus &&
                    session.actualSeconds > 0,
              )
              .toList()
            ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  final List<FocusSession> sessions;

  /// Intersect real active segments with the requested window. A pause has no
  /// segment and therefore cannot receive any attributed focus time.
  ///
  /// Persisted seconds are integral, but intervals retain microseconds. Rounding
  /// cumulative positions along ACTIVE time conserves that exact stored total
  /// across adjacent hour/day buckets, without allocating any second to a gap.
  static int secondsIn(FocusSession session, StatsRange range) {
    if (session.actualSeconds <= 0 || !range.end.isAfter(range.start)) return 0;
    final intervals = session.intervals;
    if (intervals == null) return _legacySecondsIn(session, range);
    final totalMicros = intervals.fold<int>(
      0,
      (sum, part) => sum + part.duration.inMicroseconds,
    );
    if (totalMicros <= 0) return 0;
    var priorMicros = 0;
    var allocated = 0;
    for (final part in intervals) {
      final overlapStart = part.startedAt.isAfter(range.start)
          ? part.startedAt
          : range.start;
      final overlapEnd = part.endedAt.isBefore(range.end)
          ? part.endedAt
          : range.end;
      if (overlapEnd.isAfter(overlapStart)) {
        final from =
            priorMicros +
            overlapStart.difference(part.startedAt).inMicroseconds;
        final to =
            priorMicros + overlapEnd.difference(part.startedAt).inMicroseconds;
        allocated +=
            _roundedActiveSeconds(to, totalMicros, session.actualSeconds) -
            _roundedActiveSeconds(from, totalMicros, session.actualSeconds);
      }
      priorMicros += part.duration.inMicroseconds;
    }
    return allocated;
  }

  static int _roundedActiveSeconds(int offset, int total, int seconds) {
    if (offset <= 0) return 0;
    if (offset >= total) return seconds;
    // BigInt avoids a platform-dependent half-second decision when the product
    // exceeds JavaScript's exactly-representable integer range.
    final numerator = BigInt.from(offset) * BigInt.from(seconds);
    final denominator = BigInt.from(total);
    return ((numerator * BigInt.from(2) + denominator) ~/
            (denominator * BigInt.from(2)))
        .toInt();
  }

  /// V1 records lack pause positions. Preserve their documented proportional
  /// estimate rather than fabricating exact segments during migration.
  static int _legacySecondsIn(FocusSession session, StatsRange range) {
    final start = session.startedAt;
    final end = session.endedAt;
    if (!end.isAfter(start)) {
      return range.contains(start) ? session.actualSeconds : 0;
    }
    if (!end.isAfter(range.start) || !start.isBefore(range.end)) return 0;
    final overlapStart = start.isAfter(range.start) ? start : range.start;
    final overlapEnd = end.isBefore(range.end) ? end : range.end;
    final elapsed = end.difference(start).inMicroseconds;
    final from = overlapStart.difference(start).inMicroseconds;
    final to = overlapEnd.difference(start).inMicroseconds;
    return _roundedActiveSeconds(to, elapsed, session.actualSeconds) -
        _roundedActiveSeconds(from, elapsed, session.actualSeconds);
  }

  FocusTotals totals({StatsRange? range, String? projectId}) {
    var seconds = 0;
    var pomodoros = 0;
    for (final session in sessions) {
      if (projectId != null && session.projectId != projectId) continue;
      seconds += range == null
          ? session.actualSeconds
          : secondsIn(session, range);
      if (session.completed &&
          (range == null || range.contains(session.endedAt))) {
        pomodoros++;
      }
    }
    return FocusTotals(seconds: seconds, pomodoros: pomodoros);
  }

  List<FocusBucket> buckets(StatsPeriod period, DateTime anchor) {
    final range = periodRange(period, anchor);
    final boundaries = <DateTime>[range.start];
    var next = range.start;
    while (next.isBefore(range.end)) {
      switch (period) {
        case StatsPeriod.day:
          next = DateTime(next.year, next.month, next.day, next.hour + 1);
        case StatsPeriod.week:
        case StatsPeriod.month:
          next = DateTime(next.year, next.month, next.day + 1);
        case StatsPeriod.year:
          next = DateTime(next.year, next.month + 1);
      }
      boundaries.add(next.isAfter(range.end) ? range.end : next);
    }
    return List.generate(boundaries.length - 1, (i) {
      final bucketRange = StatsRange(boundaries[i], boundaries[i + 1]);
      return FocusBucket(
        start: bucketRange.start,
        end: bucketRange.end,
        seconds: totals(range: bucketRange).seconds,
      );
    });
  }

  List<int> hourlyDistribution({StatsRange? range}) {
    final hours = List<int>.filled(24, 0);
    for (final session in sessions) {
      var cursor = session.startedAt.toLocal();
      if (range != null && cursor.isBefore(range.start)) cursor = range.start;
      final end = range != null && session.endedAt.isAfter(range.end)
          ? range.end
          : session.endedAt.toLocal();
      if (!end.isAfter(cursor)) {
        if (session.endedAt == session.startedAt &&
            (range == null || range.contains(cursor))) {
          hours[cursor.hour] += session.actualSeconds;
        }
        continue;
      }
      while (cursor.isBefore(end)) {
        final next = DateTime(
          cursor.year,
          cursor.month,
          cursor.day,
          cursor.hour + 1,
        );
        hours[cursor.hour] += secondsIn(
          session,
          StatsRange(cursor, next.isBefore(end) ? next : end),
        );
        cursor = next;
      }
    }
    return hours;
  }

  List<ProjectShare> projectShares({StatsRange? range}) {
    final values = <String?, int>{};
    for (final session in sessions) {
      final seconds = range == null
          ? session.actualSeconds
          : secondsIn(session, range);
      if (seconds > 0) {
        values.update(
          session.projectId,
          (n) => n + seconds,
          ifAbsent: () => seconds,
        );
      }
    }
    return values.entries
        .map(
          (entry) => ProjectShare(projectId: entry.key, seconds: entry.value),
        )
        .toList()
      ..sort((a, b) => b.seconds.compareTo(a.seconds));
  }

  /// Groups the selected project's focus time by task identity, not task title.
  /// A null task ID is retained as its own unassigned bucket. Deleted tasks
  /// remain visible through the title snapshot stored on each focus session.
  List<TaskShare> taskShares({required String? projectId, StatsRange? range}) {
    final secondsByTask = <String?, int>{};
    final titleByTask = <String?, String?>{};
    for (final session in sessions) {
      if (session.projectId != projectId) continue;
      final seconds = range == null
          ? session.actualSeconds
          : secondsIn(session, range);
      if (seconds <= 0) continue;
      final taskId = session.taskId;
      secondsByTask.update(
        taskId,
        (total) => total + seconds,
        ifAbsent: () => seconds,
      );
      final title = session.taskTitle?.trim();
      if (title != null &&
          title.isNotEmpty &&
          (titleByTask[taskId] ?? '').isEmpty) {
        titleByTask[taskId] = title;
      }
    }
    return secondsByTask.entries
        .map(
          (entry) => TaskShare(
            taskId: entry.key,
            title: titleByTask[entry.key],
            seconds: entry.value,
          ),
        )
        .toList()
      ..sort((a, b) => b.seconds.compareTo(a.seconds));
  }

  Map<DateTime, int> heatmap(int year) {
    final days = <DateTime, int>{};
    final range = StatsRange(DateTime(year), DateTime(year + 1));
    for (final session in sessions) {
      var cursor = dayStart(session.startedAt.toLocal());
      if (cursor.isBefore(range.start)) cursor = range.start;
      while (cursor.isBefore(range.end) && !cursor.isAfter(session.endedAt)) {
        final next = DateTime(cursor.year, cursor.month, cursor.day + 1);
        final seconds = secondsIn(session, StatsRange(cursor, next));
        if (seconds > 0) {
          days.update(cursor, (n) => n + seconds, ifAbsent: () => seconds);
        }
        cursor = next;
      }
    }
    return days;
  }

  List<FocusSession> records({
    StatsRange? range,
    String? projectId,
    bool filterProject = false,
  }) => sessions.where((session) {
    if (filterProject && session.projectId != projectId) return false;
    return range == null ||
        secondsIn(session, range) > 0 ||
        range.contains(session.startedAt);
  }).toList();
}
