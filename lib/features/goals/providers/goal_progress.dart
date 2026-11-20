import '../../../data/models.dart';
import '../../stats/providers/stats_calculations.dart';

class GoalProgress {
  const GoalProgress({required this.goal, required this.value});
  final FocusGoal goal;
  final double value;
  bool get achieved => goal.target > 0 && value >= goal.target;
  double get fraction =>
      goal.target <= 0 ? 0 : (value / goal.target).clamp(0, 1);
}

GoalProgress progressForGoal(
  FocusGoal goal,
  FocusStatistics statistics,
  DateTime at,
) {
  final daily =
      goal.kind == GoalKind.dailyPomodoros ||
      goal.kind == GoalKind.dailyMinutes;
  final range = periodRange(daily ? StatsPeriod.day : StatsPeriod.week, at);
  final totals = statistics.totals(
    range: range,
    projectId: goal.kind == GoalKind.projectMinutes ? goal.projectId : null,
  );
  return GoalProgress(
    goal: goal,
    value: goal.kind == GoalKind.dailyPomodoros
        ? totals.pomodoros.toDouble()
        : totals.minutes,
  );
}

List<GoalProgress> goalProgress(
  Iterable<FocusGoal> goals,
  FocusStatistics statistics,
  DateTime at,
) => goals
    .where((goal) => goal.enabled)
    .map((goal) => progressForGoal(goal, statistics, at))
    .toList();

/// An unfinished today preserves yesterday's streak until midnight.
int goalStreak(
  Iterable<FocusGoal> goals,
  FocusStatistics statistics,
  DateTime at,
) {
  final dailyGoals = goals
      .where(
        (goal) =>
            goal.enabled &&
            (goal.kind == GoalKind.dailyMinutes ||
                goal.kind == GoalKind.dailyPomodoros),
      )
      .toList();
  bool reached(DateTime day) => dailyGoals.isEmpty
      ? statistics.totals(range: periodRange(StatsPeriod.day, day)).seconds > 0
      : dailyGoals.every(
          (goal) => progressForGoal(goal, statistics, day).achieved,
        );
  var cursor = dayStart(at);
  if (!reached(cursor)) {
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  var count = 0;
  // A finite bound also protects against malformed or empty imported goals.
  while (count < 36600 && reached(cursor)) {
    count++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return count;
}

const badgeIds = <String>[
  'first-focus',
  'daily-goal',
  'deep-hour',
  'ten-pomodoros',
  'seven-days',
  'hundred-pomodoros',
  'early-bird',
  'night-owl',
];

Set<String> eligibleBadges(
  FocusStatistics statistics,
  Iterable<FocusGoal> goals,
  DateTime at,
) {
  final badges = <String>{};
  final total = statistics.totals();
  if (total.seconds > 0) badges.add('first-focus');
  if (total.pomodoros >= 10) badges.add('ten-pomodoros');
  if (total.pomodoros >= 100) badges.add('hundred-pomodoros');
  final daily = goalProgress(goals, statistics, at).where(
    (progress) =>
        progress.goal.kind == GoalKind.dailyPomodoros ||
        progress.goal.kind == GoalKind.dailyMinutes,
  );
  if (daily.isNotEmpty && daily.every((progress) => progress.achieved)) {
    badges.add('daily-goal');
  }
  if (goalStreak(goals, statistics, at) >= 7) badges.add('seven-days');
  for (final year
      in statistics.sessions.map((session) => session.startedAt.year).toSet()) {
    if (statistics.heatmap(year).values.any((seconds) => seconds >= 3600)) {
      badges.add('deep-hour');
      break;
    }
  }
  if (statistics.sessions.any(
    (session) =>
        session.completed &&
        session.startedAt.hour >= 5 &&
        session.startedAt.hour < 8,
  )) {
    badges.add('early-bird');
  }
  if (statistics.sessions.any(
    (session) => session.completed && session.startedAt.hour >= 22,
  )) {
    badges.add('night-owl');
  }
  return badges;
}
