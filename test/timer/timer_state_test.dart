import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/timer/providers/timer_state.dart';

void main() {
  final now = DateTime.utc(2026, 1, 6, 10);

  test('the deadline projection retains sub-second precision and clamps expiration', () {
    final state = TimerState(
      status: TimerStatus.running,
      endAt: now.add(const Duration(milliseconds: 1250)),
      plannedSeconds: 60,
    );
    expect(state.remainingAt(now), const Duration(milliseconds: 1250));
    expect(state.progressAt(now), closeTo(1.25 / 60, .000001));
    expect(state.remainingAt(now.add(const Duration(hours: 8))), Duration.zero);
    expect(state.progressAt(now.add(const Duration(hours: 8))), 0);
  });

  test('paused projection is independent of the current wall clock', () {
    final state = TimerState(
      status: TimerStatus.paused,
      pausedRemaining: const Duration(microseconds: 34678901),
    );
    expect(
      state.remainingAt(now),
      state.remainingAt(now.add(const Duration(days: 90))),
    );
    expect(state.isActive, isTrue);
  });

  test(
    'completion and pending continuation survive an exact JSON round trip',
    () {
      final completion = TimerCompletion(
        id: 'stable-id',
        phase: TimerPhase.focus,
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 25)),
        plannedSeconds: 1500,
        actualSeconds: 1500,
        taskId: 'task-1',
        taskTitle: 'Read a chapter',
        projectId: 'study',
        note: 'Finished',
        rating: 4,
      );
      final state = TimerState(
        status: TimerStatus.finished,
        pendingCompletion: completion,
        settlement: completion,
        settlementPending: true,
        completedRounds: 4,
        nextPhase: TimerPhase.longBreak,
        nextAutoStart: true,
      );
      final restored = TimerState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
      );
      expect(restored.pendingCompletion!.toJson(), completion.toJson());
      expect(restored.settlement!.toSession().taskId, 'task-1');
      expect(restored.nextPhase, TimerPhase.longBreak);
      expect(restored.nextAutoStart, isTrue);
      expect(restored.completedRounds, 4);
    },
  );

  test('incomplete active snapshots are rejected before restoration', () {
    final json = const TimerState().toJson()..['status'] = 'running';
    expect(() => TimerState.fromJson(json), throwsFormatException);
    json['version'] = 999;
    expect(() => TimerState.fromJson(json), throwsFormatException);
  });

  test('duration settings are bounded and long break cadence is explicit', () {
    const configuration = TimerConfiguration(
      focusMinutes: 999,
      shortBreakMinutes: 0,
      longBreakEvery: 4,
    );
    expect(configuration.minutesFor(TimerPhase.focus), 12 * 60);
    expect(configuration.minutesFor(TimerPhase.shortBreak), 1);
    expect(
      const TimerConfiguration(shortBreakMinutes: 999)
          .minutesFor(TimerPhase.shortBreak),
      60,
    );
    expect(
      const TimerConfiguration(longBreakMinutes: 999)
          .minutesFor(TimerPhase.longBreak),
      120,
    );
    expect(configuration.breakAfter(0), TimerPhase.shortBreak);
    expect(configuration.breakAfter(3), TimerPhase.shortBreak);
    expect(configuration.breakAfter(4), TimerPhase.longBreak);
    expect(configuration.breakAfter(8), TimerPhase.longBreak);
  });
}
