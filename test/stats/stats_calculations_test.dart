import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/goals/providers/goal_progress.dart';
import 'package:lumen_focus/features/stats/providers/stats_calculations.dart';

FocusSession entry({
  String id = 'session',
  required DateTime start,
  int seconds = 1500,
  int? elapsed,
  TimerPhase phase = TimerPhase.focus,
  bool completed = true,
  String? project,
  String? taskId,
  String? taskTitle,
}) => FocusSession(
  id: id,
  phase: phase,
  startedAt: start,
  endedAt: start.add(Duration(seconds: elapsed ?? seconds)),
  plannedSeconds: seconds,
  actualSeconds: seconds,
  completed: completed,
  projectId: project,
  taskId: taskId,
  taskTitle: taskTitle,
);

void main() {
  group('calendar ranges', () {
    test('week starts on Monday, including across years', () {
      final range = periodRange(StatsPeriod.week, DateTime(2027, 1, 1));
      expect(range.start, DateTime(2026, 12, 28));
      expect(range.end, DateTime(2027, 1, 4));
    });
    test('period shifts retain calendar boundaries, not fixed day counts', () {
      expect(
        shiftPeriod(StatsPeriod.month, DateTime(2024, 1, 31), 1),
        DateTime(2024, 2),
      );
      expect(
        shiftPeriod(StatsPeriod.year, DateTime(2024, 2, 29), 1),
        DateTime(2025),
      );
    });
    test('ranges exclude their ending instant', () {
      final range = periodRange(StatsPeriod.day, DateTime(2026, 11, 19));
      expect(range.contains(DateTime(2026, 11, 19, 23, 59)), isTrue);
      expect(range.contains(DateTime(2026, 11, 20)), isFalse);
    });
  });

  group('focus statistics', () {
    test('breaks and zero-length focus do not contribute', () {
      final stats = FocusStatistics([
        entry(start: DateTime(2026, 11, 19, 9)),
        entry(start: DateTime(2026, 11, 19, 10), phase: TimerPhase.shortBreak),
        entry(start: DateTime(2026, 11, 19, 11), seconds: 0),
      ]);
      expect(stats.totals().seconds, 1500);
      expect(stats.totals().pomodoros, 1);
    });
    test('partial sessions contribute actual time but not pomodoros', () {
      final stats = FocusStatistics([
        entry(start: DateTime(2026, 11, 19, 9), completed: false),
      ]);
      expect(stats.totals().seconds, 1500);
      expect(stats.totals().pomodoros, 0);
    });
    test('cross-midnight focus splits time and counts completion once', () {
      final stats = FocusStatistics([
        entry(start: DateTime(2026, 11, 19, 23, 45), seconds: 1800),
      ]);
      final first = stats.totals(
        range: periodRange(StatsPeriod.day, DateTime(2026, 11, 19)),
      );
      final second = stats.totals(
        range: periodRange(StatsPeriod.day, DateTime(2026, 11, 20)),
      );
      expect(first.seconds, 900);
      expect(second.seconds, 900);
      expect(first.pomodoros, 0);
      expect(second.pomodoros, 1);
    });
    test(
      'legacy unknown intervals retain documented proportional approximation',
      () {
        final stats = FocusStatistics([
          entry(
            start: DateTime(2026, 11, 19, 9, 30),
            seconds: 1800,
            elapsed: 3600,
          ),
        ]);
        final hours = stats.hourlyDistribution();
        expect(hours[9], 900);
        expect(hours[10], 900);
        expect(hours.reduce((a, b) => a + b), 1800);
      },
    );
    test('bucket boundary rounding preserves exact actual duration', () {
      final stats = FocusStatistics([
        entry(
          start: DateTime(2026, 11, 19, 8, 30),
          seconds: 17,
          elapsed: 10800,
        ),
      ]);
      final buckets = stats.buckets(StatsPeriod.day, DateTime(2026, 11, 19));
      expect(buckets.fold<int>(0, (sum, bucket) => sum + bucket.seconds), 17);
      expect(stats.hourlyDistribution().reduce((a, b) => a + b), 17);
    });
    test('leap February has 29 daily chart buckets', () {
      final stats = FocusStatistics([]);
      expect(stats.buckets(StatsPeriod.month, DateTime(2024, 2)).length, 29);
      expect(stats.buckets(StatsPeriod.year, DateTime(2024)).length, 12);
      expect(stats.buckets(StatsPeriod.day, DateTime(2024, 2, 29)).length, 24);
    });
    test(
      'project distribution uses the visible range and includes free focus',
      () {
        final stats = FocusStatistics([
          entry(start: DateTime(2026, 11, 19, 9), project: 'english'),
          entry(start: DateTime(2026, 11, 19, 10), seconds: 600),
          entry(
            start: DateTime(2026, 11, 18, 9),
            seconds: 5000,
            project: 'other',
          ),
        ]);
        final shares = stats.projectShares(
          range: periodRange(StatsPeriod.day, DateTime(2026, 11, 19)),
        );
        expect(shares.length, 2);
        expect(shares.first.projectId, 'english');
        expect(shares.last.projectId, isNull);
        expect(shares.fold<int>(0, (sum, share) => sum + share.seconds), 2100);
      },
    );
    test('task shares preserve IDs, deleted titles, unassigned time and range splits', () {
      final stats = FocusStatistics([
        entry(
          id: 'same-name-a',
          start: DateTime(2026, 11, 19, 23, 50),
          seconds: 1200,
          project: 'work',
          taskId: 'task-a',
          taskTitle: 'Draft',
        ),
        entry(
          id: 'same-name-b',
          start: DateTime(2026, 11, 19, 23, 55),
          seconds: 600,
          project: 'work',
          taskId: 'task-b',
          taskTitle: 'Draft',
        ),
        entry(
          id: 'deleted-task',
          start: DateTime(2026, 11, 19, 9),
          seconds: 300,
          project: 'work',
          taskId: 'deleted-id',
          taskTitle: 'Old task title',
          completed: false,
        ),
        entry(
          id: 'unassigned',
          start: DateTime(2026, 11, 19, 10),
          seconds: 120,
          project: 'work',
        ),
        entry(
          id: 'other-group',
          start: DateTime(2026, 11, 19, 11),
          seconds: 90,
          taskId: 'other-task',
          taskTitle: 'Outside group',
        ),
      ]);
      final firstDay = periodRange(StatsPeriod.day, DateTime(2026, 11, 19));
      final shares = stats.taskShares(projectId: 'work', range: firstDay);
      final projectSeconds = stats
          .projectShares(range: firstDay)
          .singleWhere((share) => share.projectId == 'work')
          .seconds;

      expect(shares, hasLength(4));
      expect(shares.map((share) => share.taskId).toSet(), {
        'task-a',
        'task-b',
        'deleted-id',
        null,
      });
      expect(shares.where((share) => share.title == 'Draft'), hasLength(2));
      expect(
        shares.singleWhere((share) => share.taskId == 'deleted-id').title,
        'Old task title',
      );
      expect(
        shares.singleWhere((share) => share.taskId == 'deleted-id').seconds,
        300,
      );
      expect(shares.singleWhere((share) => share.taskId == null).seconds, 120);
      expect(
        shares.fold<int>(0, (sum, share) => sum + share.seconds),
        projectSeconds,
      );
      expect(
        stats
            .taskShares(
              projectId: 'work',
              range: periodRange(StatsPeriod.day, DateTime(2026, 11, 20)),
            )
            .fold<int>(0, (sum, share) => sum + share.seconds),
        900,
      );
      expect(
        stats.taskShares(projectId: null, range: firstDay).single.taskId,
        'other-task',
      );
    });
    test('heatmap splits year-crossing focus into the correct years', () {
      final stats = FocusStatistics([
        entry(start: DateTime(2026, 12, 31, 23, 50), seconds: 1200),
      ]);
      expect(stats.heatmap(2026), {DateTime(2026, 12, 31): 600});
      expect(stats.heatmap(2027), {DateTime(2027, 1, 1): 600});
    });
    test('record filters can select only unassigned sessions', () {
      final stats = FocusStatistics([
        entry(id: 'a', start: DateTime(2026, 11, 19), project: 'english'),
        entry(id: 'b', start: DateTime(2026, 11, 19, 1)),
      ]);
      expect(stats.records(filterProject: true).single.id, 'b');
      expect(stats.records().length, 2);
    });
    test('out-of-range overlaps contribute no seconds', () {
      final item = entry(start: DateTime(2026, 11, 19, 9));
      expect(
        FocusStatistics.secondsIn(
          item,
          periodRange(StatsPeriod.day, DateTime(2026, 11, 20)),
        ),
        0,
      );
    });
  });

  group('goals and streaks', () {
    final now = DateTime(2026, 11, 19, 12);
    const daily = FocusGoal(
      id: 'daily',
      kind: GoalKind.dailyPomodoros,
      target: 2,
    );
    test(
      'minute goals measure actual time, pomodoro goals measure completions',
      () {
        final stats = FocusStatistics([
          entry(start: DateTime(2026, 11, 19, 9)),
          entry(
            start: DateTime(2026, 11, 19, 10),
            seconds: 900,
            completed: false,
          ),
        ]);
        expect(progressForGoal(daily, stats, now).value, 1);
        const minutes = FocusGoal(
          id: 'minutes',
          kind: GoalKind.dailyMinutes,
          target: 40,
        );
        expect(progressForGoal(minutes, stats, now).achieved, isTrue);
        expect(progressForGoal(minutes, stats, now).fraction, 1);
      },
    );
    test('weekly project goals exclude other lists and previous weeks', () {
      final stats = FocusStatistics([
        entry(
          start: DateTime(2026, 11, 16, 9),
          seconds: 3600,
          project: 'english',
        ),
        entry(
          start: DateTime(2026, 11, 19, 9),
          seconds: 1800,
          project: 'english',
        ),
        entry(
          start: DateTime(2026, 11, 19, 10),
          seconds: 3600,
          project: 'work',
        ),
        entry(
          start: DateTime(2026, 11, 15, 9),
          seconds: 3600,
          project: 'english',
        ),
      ]);
      const goal = FocusGoal(
        id: 'english',
        kind: GoalKind.projectMinutes,
        target: 300,
        projectId: 'english',
      );
      expect(progressForGoal(goal, stats, now).value, 90);
      expect(progressForGoal(goal, stats, now).fraction, .3);
    });
    test(
      'unfinished today preserves the achieved streak through yesterday',
      () {
        final stats = FocusStatistics([
          for (var day = 12; day <= 18; day++) ...[
            entry(id: 'a$day', start: DateTime(2026, 11, day, 9)),
            entry(id: 'b$day', start: DateTime(2026, 11, day, 10)),
          ],
        ]);
        expect(goalStreak([daily], stats, now), 7);
        expect(goalStreak([daily], stats, DateTime(2026, 11, 20)), 0);
      },
    );
    test('all enabled daily goals must be achieved for a goal streak', () {
      final stats = FocusStatistics([entry(start: DateTime(2026, 11, 19, 9))]);
      const minutes = FocusGoal(
        id: 'minutes',
        kind: GoalKind.dailyMinutes,
        target: 25,
      );
      expect(goalStreak([daily, minutes], stats, now), 0);
      expect(
        goalStreak([daily.copyWith(enabled: false), minutes], stats, now),
        1,
      );
    });
    test('no configured goal uses active days for an activity streak', () {
      final stats = FocusStatistics([
        entry(start: DateTime(2026, 11, 19, 9)),
        entry(start: DateTime(2026, 11, 18, 9)),
      ]);
      expect(goalStreak([], stats, now), 2);
    });
    test('goal fractions never overflow the ring', () {
      final stats = FocusStatistics([
        entry(start: DateTime(2026, 11, 19, 9), seconds: 7200),
      ]);
      const goal = FocusGoal(id: 'a', kind: GoalKind.dailyMinutes, target: 1);
      expect(progressForGoal(goal, stats, now).fraction, 1);
      expect(progressForGoal(goal.copyWith(target: 0), stats, now).fraction, 0);
    });
  });

  group('badge awards', () {
    test('empty data does not unlock achievements', () {
      expect(
        eligibleBadges(FocusStatistics([]), [], DateTime(2026, 11, 19)),
        isEmpty,
      );
    });
    test(
      'first focus, one-hour, daily goal and early bird unlock accurately',
      () {
        final stats = FocusStatistics([
          entry(start: DateTime(2026, 11, 19, 7), seconds: 3600),
        ]);
        const goal = FocusGoal(
          id: 'daily',
          kind: GoalKind.dailyMinutes,
          target: 60,
        );
        expect(
          eligibleBadges(stats, [goal], DateTime(2026, 11, 19)),
          containsAll(['first-focus', 'daily-goal', 'deep-hour', 'early-bird']),
        );
        expect(
          eligibleBadges(stats, [goal], DateTime(2026, 11, 19)),
          isNot(contains('night-owl')),
        );
      },
    );
    test('partial focus does not unlock completed-pomodoro milestones', () {
      final stats = FocusStatistics([
        for (var i = 0; i < 10; i++)
          entry(id: '$i', start: DateTime(2026, 11, 19, 9), completed: false),
      ]);
      expect(
        eligibleBadges(stats, [], DateTime(2026, 11, 19)),
        isNot(contains('ten-pomodoros')),
      );
    });
  });
}
