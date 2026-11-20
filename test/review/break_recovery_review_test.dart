// Independent source-only review probes. Lead executes serially.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cold data recovery of a finished break preserves its outbox and permits focus', () async {
    final started = DateTime.utc(2026, 11, 20, 8);
    final ended = started.add(const Duration(minutes: 5));
    final segments = [FocusInterval(startedAt: started, endedAt: ended)];
    final completion = TimerCompletion(
      id: 'finished-break',
      phase: TimerPhase.shortBreak,
      startedAt: started,
      endedAt: ended,
      plannedSeconds: 300,
      actualSeconds: 300,
      intervals: segments,
    );
    final suspended = TimerState(
      status: TimerStatus.finished,
      phase: TimerPhase.shortBreak,
      plannedSeconds: 300,
      pausedRemaining: Duration.zero,
      startedAt: started,
      sessionId: completion.id,
      pendingCompletion: completion,
      intervals: segments,
      lastCompletion: completion,
      transition: TimerTransition.complete,
      transitionSessionId: completion.id,
      originalDeadline: ended,
      nextPhase: TimerPhase.focus,
      // A break entered directly from idle has no focus settlement to reopen.
      settlement: null,
      settlementPending: false,
    );
    final journal = _ReviewJournal();
    await recoverTimerJournal(journal, suspended, recoveredAt: ended);
    final saved = TimerState.fromJson(
      jsonDecode(journal.value!) as Map<String, dynamic>,
    );
    expect(saved.pendingCompletion?.id, completion.id);
    final records = <FocusSession>[];
    final container = _timerContainer(
      journal: journal,
      clock: () => ended,
      complete: (record) async {
        records.add(record);
      },
    );
    try {
      final timer = container.read(timerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(await timer.reconcile(), isTrue);
      expect(records.map((record) => record.id), [completion.id]);
      expect(records.single.phase, TimerPhase.shortBreak);
      expect(
        await timer.toggle(),
        isTrue,
        reason:
            'A restored finished break must not require a nonexistent '
            'focus settlement or a data wipe to escape finished state.',
      );
      expect(container.read(timerProvider).status, TimerStatus.running);
      expect(container.read(timerProvider).phase, TimerPhase.focus);
    } finally {
      container.dispose();
    }
  });

  test('warm durable rollback of a flushed finished break leaves focus usable', () async {
    var now = DateTime.utc(2026, 11, 20, 8);
    final records = <FocusSession>[];
    var failNextCompletion = true;
    final container = _timerContainer(
      journal: _ReviewJournal(),
      clock: () => now,
      complete: (record) async {
        if (failNextCompletion) {
          failNextCompletion = false;
          throw StateError('First completion write is unavailable');
        }
        records.add(record);
      },
    );
    try {
      final timer = container.read(timerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(await timer.reconcile(), isTrue);
      expect(await timer.setPhase(TimerPhase.shortBreak), isTrue);
      expect(await timer.toggle(), isTrue);
      final id = container.read(timerProvider).sessionId;
      now = now.add(const Duration(minutes: 5));
      expect(await timer.reconcile(), isFalse);
      expect(container.read(timerProvider).pendingCompletion?.id, id);
      expect(container.read(timerProvider).settlement, isNull);
      var prepared = false;
      var rollbackMarkerCleared = false;
      final lease = await timer.prepareDataChange(
        beforeQuiesce: (snapshot, wasRunning) async {
          prepared = true;
          expect(snapshot.pendingCompletion, isNull);
          expect(wasRunning, isFalse);
        },
        beforeRollbackRelease: () async {
          rollbackMarkerCleared = true;
        },
      );
      expect(prepared, isTrue);
      // The coordinator would arrive here after settings/DB replacement failed.
      await lease.rollback();
      expect(rollbackMarkerCleared, isTrue);
      expect(await timer.reconcile(), isTrue);
      expect(records.map((record) => record.id), [id]);
      expect(await timer.toggle(), isTrue);
      expect(container.read(timerProvider).status, TimerStatus.running);
      expect(container.read(timerProvider).phase, TimerPhase.focus);
    } finally {
      container.dispose();
    }
  });
}

ProviderContainer _timerContainer({
  required _ReviewJournal journal,
  required DateTime Function() clock,
  required Future<void> Function(FocusSession) complete,
}) => ProviderContainer(
  overrides: [
    timerJournalProvider.overrideWithValue(journal),
    timerClockProvider.overrideWithValue(clock),
    timerConfigurationProvider.overrideWithValue(
      const TimerConfiguration(focusMinutes: 1, shortBreakMinutes: 5),
    ),
    timerSessionWriterProvider.overrideWithValue(
      CallbackTimerSessionWriter(onComplete: complete, onReview: (_) async {}),
    ),
    timerEffectsProvider.overrideWithValue(
      CallbackTimerEffects((_, _, _) async {}),
    ),
  ],
);

class _ReviewJournal implements TimerJournal {
  String? value;
  @override
  String? read() => value;
  @override
  Future<void> write(String json) async {
    value = json;
  }
}
