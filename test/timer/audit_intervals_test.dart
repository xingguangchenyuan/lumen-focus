import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/stats/providers/stats_calculations.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

import 'timer_provider_test.dart' as fixture;

List<List<DateTime>> segments(FocusSession session) =>
    session.intervals!.map((part) => [part.startedAt, part.endedAt]).toList();

void main() {
  test('R3 exact paused hour receives zero seconds, including after journal replay', () async {
    final h = fixture.Harness(
      configuration: const TimerConfiguration(focusMinutes: 25),
    );
    addTearDown(h.dispose);
    final start = DateTime(2026, 11, 19, 10);
    h.now = start;
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(minutes: 5));
    await h.controller.toggle();
    h.advance(const Duration(minutes: 115));
    await h.controller.toggle();
    final running = TimerState.fromJson(
      jsonDecode(h.journal.data!) as Map<String, dynamic>,
    );
    expect(running.intervals, hasLength(1));
    expect(running.runningSegmentAt, DateTime(2026, 11, 19, 12));
    h.advance(const Duration(minutes: 20));
    await h.controller.reconcile();
    final record = h.sessions.sessions.values.single;
    expect(record.actualSeconds, 1500);
    expect(segments(record), [
      [start, DateTime(2026, 11, 19, 10, 5)],
      [DateTime(2026, 11, 19, 12), DateTime(2026, 11, 19, 12, 20)],
    ]);
    final hours = FocusStatistics([record]).hourlyDistribution();
    expect(hours[10], 300);
    expect(hours[11], 0);
    expect(hours[12], 1200);
    expect(hours.reduce((a, b) => a + b), 1500);
  });

  test(
    'multiple sub-second segments are summed before one final floor',
    () async {
      final h = fixture.Harness();
      addTearDown(h.dispose);
      h.now = DateTime(2026, 11, 19, 10);
      await h.ready();
      await h.controller.toggle();
      for (var i = 0; i < 2; i++) {
        h.advance(const Duration(microseconds: 400000));
        await h.controller.toggle();
        h.advance(const Duration(hours: 1));
        await h.controller.toggle();
      }
      h.advance(const Duration(microseconds: 400000));
      await h.controller.abandon();
      final record = h.sessions.sessions.values.single;
      expect(record.intervals, hasLength(3));
      expect(
        record.intervals!.fold<int>(
          0,
          (n, part) => n + part.duration.inMicroseconds,
        ),
        1200000,
      );
      expect(record.actualSeconds, 1);
      expect(record.completed, isFalse);
      expect(
        FocusStatistics([record]).hourlyDistribution().reduce((a, b) => a + b),
        1,
      );
    },
  );

  test(
    'cold recovery retains an open segment and cross-midnight pause gap',
    () async {
      final journal = fixture.MemoryJournal();
      final sessions = fixture.MemorySessions();
      const configuration = TimerConfiguration(focusMinutes: 25);
      final first = fixture.Harness(
        journal: journal,
        sessions: sessions,
        configuration: configuration,
      );
      first.now = DateTime(2026, 11, 19, 23, 50);
      await first.ready();
      await first.controller.toggle();
      final id = first.state.sessionId;
      first.advance(const Duration(minutes: 5));
      await first.controller.toggle();
      first.advance(const Duration(hours: 2));
      await first.controller.toggle();
      first.advance(const Duration(minutes: 10));
      final reopenAt = first.now.add(const Duration(minutes: 5));
      first.dispose();
      final restored = fixture.Harness(
        journal: journal,
        sessions: sessions,
        configuration: configuration,
      );
      addTearDown(restored.dispose);
      restored.now = reopenAt;
      await restored.ready();
      expect(restored.state.sessionId, id);
      expect(restored.state.runningSegmentAt, DateTime(2026, 11, 20, 1, 55));
      expect(
        restored.state.remainingAt(restored.now),
        const Duration(minutes: 5),
      );
      restored.advance(const Duration(minutes: 5));
      await restored.controller.reconcile();
      await restored.controller.reconcile();
      final record = sessions.sessions.values.single;
      expect(record.id, id);
      expect(segments(record), [
        [DateTime(2026, 11, 19, 23, 50), DateTime(2026, 11, 19, 23, 55)],
        [DateTime(2026, 11, 20, 1, 55), DateTime(2026, 11, 20, 2, 15)],
      ]);
      final stats = FocusStatistics([record]);
      expect(stats.hourlyDistribution()[0], 0);
      expect(
        stats
            .totals(range: periodRange(StatsPeriod.day, DateTime(2026, 11, 19)))
            .seconds,
        300,
      );
      expect(
        stats
            .totals(range: periodRange(StatsPeriod.day, DateTime(2026, 11, 20)))
            .seconds,
        1200,
      );
      expect(sessions.countedPomodoros, 1);
    },
  );

  test('legacy paused journals stay unknown after resume rather than inventing history', () async {
    final at = DateTime(2026, 11, 19, 10);
    final legacy = TimerState(
      status: TimerStatus.paused,
      sessionId: 'legacy',
      startedAt: at,
      plannedSeconds: 1500,
      pausedRemaining: const Duration(minutes: 20),
    ).toJson()..['version'] = 1;
    for (final key in [
      'intervals',
      'runningSegmentAt',
      'lastCompletion',
      'transition',
      'originalDeadline',
      'revision',
    ]) {
      legacy.remove(key);
    }
    final h = fixture.Harness(
      journal: fixture.MemoryJournal()..data = jsonEncode(legacy),
    );
    addTearDown(h.dispose);
    h.now = at.add(const Duration(hours: 2));
    await h.ready();
    expect(h.state.intervals, isNull);
    await h.controller.toggle();
    expect(h.state.intervals, isNull);
    expect(h.state.runningSegmentAt, isNull);
    h.advance(const Duration(minutes: 20));
    await h.controller.reconcile();
    expect(h.sessions.sessions.values.single.intervals, isNull);
    expect(h.sessions.sessions.values.single.actualSeconds, 1500);
  });

  test(
    'normal completion metadata survives automatic phase transition and review',
    () async {
      final h = fixture.Harness(
        configuration: const TimerConfiguration(
          focusMinutes: 1,
          autoStartBreak: true,
        ),
      );
      addTearDown(h.dispose);
      await h.ready();
      await h.controller.toggle();
      final focusId = h.state.sessionId;
      final focusDeadline = h.state.endAt;
      h.advance(const Duration(minutes: 1));
      await h.controller.reconcile();
      expect(h.state.sessionId, isNot(focusId));
      expect(h.state.lastCompletion!.id, focusId);
      expect(h.state.lastCompletion!.endedAt, focusDeadline);
      expect(h.state.lastCompletion!.intervals, hasLength(1));
      final recovered = TimerState.fromJson(
        jsonDecode(h.journal.data!) as Map<String, dynamic>,
      );
      expect(recovered.lastCompletion!.id, focusId);
      expect(
        recovered.lastCompletion!.intervals!.single.duration,
        const Duration(minutes: 1),
      );
      await h.controller.saveReview(note: 'Exact interval', rating: 5);
      expect(
        h.sessions.sessions[focusId]!.intervals!.single.duration,
        const Duration(minutes: 1),
      );
    },
  );

  test('session-specific notification actions are idempotent and guard runs under queue', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    final id = h.state.sessionId!;
    expect(
      await h.controller.toggleForSession('obsolete', pause: true),
      isFalse,
    );
    final result = await Future.wait([
      h.controller.toggleForSession(id, pause: true, guard: () async => true),
      h.controller.toggleForSession(id, pause: true, guard: () async => true),
    ]);
    expect(result, [true, false]);
    expect(h.state.status, TimerStatus.paused);
    expect(
      await h.controller.toggleForSession(
        id,
        pause: false,
        guard: () async => false,
      ),
      isFalse,
    );
    expect(h.state.status, TimerStatus.paused);
    expect(
      await h.controller.toggleForSession(
        id,
        pause: false,
        guard: () async => true,
      ),
      isTrue,
    );
  });
}
