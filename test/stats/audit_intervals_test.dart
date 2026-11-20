import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/stats/providers/stats_calculations.dart';

FocusSession precise(
  List<FocusInterval> intervals, {
  int? actualSeconds,
}) => FocusSession(
  id: 'exact',
  phase: TimerPhase.focus,
  startedAt: intervals.first.startedAt,
  endedAt: intervals.last.endedAt,
  plannedSeconds:
      actualSeconds ??
      intervals.fold<int>(0, (n, part) => n + part.duration.inMicroseconds) ~/
          1000000,
  actualSeconds:
      actualSeconds ??
      intervals.fold<int>(0, (n, part) => n + part.duration.inMicroseconds) ~/
          1000000,
  intervals: intervals,
);

void main() {
  test('known intervals never allocate focus to a fully paused hour', () {
    final record = precise([
      FocusInterval(
        startedAt: DateTime(2026, 11, 19, 10),
        endedAt: DateTime(2026, 11, 19, 10, 5),
      ),
      FocusInterval(
        startedAt: DateTime(2026, 11, 19, 12),
        endedAt: DateTime(2026, 11, 19, 12, 20),
      ),
    ]);
    final stats = FocusStatistics([record]);
    final hours = stats.hourlyDistribution();
    expect(hours[10], 300);
    expect(hours[11], 0);
    expect(hours[12], 1200);
    expect(stats.totals().seconds, 1500);
    expect(
      stats
          .totals(
            range: StatsRange(
              DateTime(2026, 11, 19, 10, 5),
              DateTime(2026, 11, 19, 12),
            ),
          )
          .seconds,
      0,
    );
  });

  test('whole paused date stays out of day totals and annual heatmap', () {
    final record = precise([
      FocusInterval(
        startedAt: DateTime(2026, 12, 30, 23, 55),
        endedAt: DateTime(2026, 12, 31),
      ),
      FocusInterval(
        startedAt: DateTime(2027, 1, 1, 0, 5),
        endedAt: DateTime(2027, 1, 1, 0, 25),
      ),
    ]);
    final stats = FocusStatistics([record]);
    expect(
      stats
          .totals(range: periodRange(StatsPeriod.day, DateTime(2026, 12, 31)))
          .seconds,
      0,
    );
    expect(stats.heatmap(2026), {DateTime(2026, 12, 30): 300});
    expect(stats.heatmap(2027), {DateTime(2027, 1, 1): 1200});
    expect(
      stats
          .totals(range: periodRange(StatsPeriod.day, DateTime(2027, 1, 1)))
          .pomodoros,
      1,
    );
  });

  test('microsecond midnight overlap conserves seconds across segments and buckets', () {
    final record = precise([
      FocusInterval(
        startedAt: DateTime(2026, 11, 19, 23, 59, 58, 750),
        endedAt: DateTime(2026, 11, 20, 0, 0, 0, 250),
      ),
      FocusInterval(
        startedAt: DateTime(2026, 11, 20, 2, 0, 0, 500),
        endedAt: DateTime(2026, 11, 20, 2, 0, 2),
      ),
    ]);
    final stats = FocusStatistics([record]);
    final hours = stats.hourlyDistribution();
    expect(record.actualSeconds, 3);
    expect(hours[23], 1);
    expect(hours[0], 1);
    expect(hours[1], 0);
    expect(hours[2], 1);
    expect(hours.reduce((a, b) => a + b), 3);
    final before = stats
        .totals(range: periodRange(StatsPeriod.day, DateTime(2026, 11, 19)))
        .seconds;
    final after = stats
        .totals(range: periodRange(StatsPeriod.day, DateTime(2026, 11, 20)))
        .seconds;
    expect(before + after, 3);
    expect(before, 1);
    expect(after, 2);
  });

  test('cumulative allocation carries sub-second work instead of flooring every segment', () {
    final record = precise([
      for (var hour = 8; hour <= 10; hour++)
        FocusInterval(
          startedAt: DateTime(2026, 11, 19, hour),
          endedAt: DateTime(2026, 11, 19, hour, 0, 0, 900),
        ),
    ]);
    final stats = FocusStatistics([record]);
    expect(record.actualSeconds, 2);
    expect(stats.hourlyDistribution().reduce((a, b) => a + b), 2);
    expect(
      stats
          .buckets(StatsPeriod.day, DateTime(2026, 11, 19))
          .fold<int>(0, (n, part) => n + part.seconds),
      2,
    );
    expect(
      FocusStatistics.secondsIn(
        record,
        StatsRange(DateTime(2026, 11, 19, 8, 0, 1), DateTime(2026, 11, 19, 9)),
      ),
      0,
    );
  });

  test('large microsecond products use stable cumulative rounding across 24 hour partitions', () {
    final start = DateTime(2026, 11, 19, 0, 0, 0, 0, 1);
    final record = precise([
      FocusInterval(
        startedAt: start,
        endedAt: start.add(const Duration(microseconds: 86399999999)),
      ),
    ]);
    final stats = FocusStatistics([record]);
    expect(record.actualSeconds, 86399);
    expect(stats.hourlyDistribution().reduce((a, b) => a + b), 86399);
    expect(
      stats
          .buckets(StatsPeriod.day, start)
          .fold<int>(0, (n, bucket) => n + bucket.seconds),
      86399,
    );
  });

  test(
    'legacy null remains approximate but known zero activity is never invented',
    () {
      final start = DateTime(2026, 11, 19, 9, 30);
      final old = FocusSession(
        id: 'old',
        phase: TimerPhase.focus,
        startedAt: start,
        endedAt: start.add(const Duration(hours: 1)),
        plannedSeconds: 1800,
        actualSeconds: 1800,
      );
      final hours = FocusStatistics([old]).hourlyDistribution();
      expect(old.intervals, isNull);
      expect(hours[9], 900);
      expect(hours[10], 900);
      final zero = old.copyWith(
        id: 'known-zero',
        actualSeconds: 0,
        intervals: <FocusInterval>[],
      );
      expect(FocusStatistics([zero]).totals().seconds, 0);
      expect(
        FocusStatistics.secondsIn(zero, periodRange(StatsPeriod.day, start)),
        0,
      );
    },
  );
}
