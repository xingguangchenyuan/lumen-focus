import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/core/data_mutation_gate.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

import 'timer_provider_test.dart' as fixture;

class BlockingJournal extends fixture.MemoryJournal {
  Completer<void>? block;
  @override
  Future<void> write(String json) async {
    final gate = block;
    block = null;
    if (gate != null) await gate.future;
    await super.write(json);
  }
}

TimerState durable(fixture.MemoryJournal journal) =>
    TimerState.fromJson(jsonDecode(journal.data!) as Map<String, dynamic>);

void main() {
  test('R4 preserve preparation aborts without erasing a repeatedly failing completion', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    final id = h.state.sessionId;
    h.sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    expect(await h.controller.reconcile(), isFalse);
    h.sessions.failBeforeCommit = true;
    await expectLater(h.controller.prepareDataChange(), throwsStateError);
    expect(h.controller.dataChangeInProgress, isFalse);
    expect(durable(h.journal).pendingCompletion!.id, id);
    expect(h.sessions.sessions, isEmpty);
    expect(await h.controller.reconcile(), isTrue);
    expect(h.sessions.sessions.keys, [id]);
    expect(h.sessions.countedPomodoros, 1);
  });

  test('pending outbox flush precedes snapshot and successful replacement cannot replay it', () async {
    final journal = fixture.MemoryJournal();
    final sessions = fixture.MemorySessions();
    final h = fixture.Harness(journal: journal, sessions: sessions);
    await h.ready();
    await h.controller.toggle();
    final id = h.state.sessionId;
    h.sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    await h.controller.reconcile();
    final checkpoint = await h.controller.prepareDataChange();
    expect(sessions.sessions.keys, [
      id,
    ], reason: 'The rollback database snapshot must include the flush.');
    expect(durable(journal).pendingCompletion, isNull);
    expect(h.state.status, TimerStatus.idle);
    sessions.sessions
        .clear(); // The user successfully replaces the old database.
    await checkpoint.commit();
    expect(h.controller.dataChangeInProgress, isFalse);
    h.dispose();
    final restored = fixture.Harness(journal: journal, sessions: sessions);
    addTearDown(restored.dispose);
    await restored.ready();
    expect(sessions.sessions, isEmpty);
    expect(restored.state.pendingCompletion, isNull);
  });

  test('committed-then-error outbox replays idempotently before rollback checkpoint', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    final id = h.state.sessionId;
    h.sessions.failAfterCommit = true;
    h.advance(const Duration(minutes: 1));
    expect(await h.controller.reconcile(), isFalse);
    expect(h.state.pendingCompletion!.id, id);
    expect(h.sessions.sessions.keys, [id]);
    final checkpoint = await h.controller.prepareDataChange();
    await checkpoint.rollback();
    await h.controller.reconcile();
    expect(h.sessions.sessions.keys, [id]);
    expect(h.sessions.countedPomodoros, 1);
    expect(durable(h.journal).pendingCompletion, isNull);
  });

  test(
    'lease excludes already-queued and new timer mutations until rollback',
    () async {
      final journal = BlockingJournal();
      final h = fixture.Harness(journal: journal);
      addTearDown(h.dispose);
      h.now = DateTime(2026, 11, 19, 10);
      await h.ready();
      await h.controller.toggle();
      h.advance(const Duration(seconds: 10));
      final id = h.state.sessionId;
      final gate = Completer<void>();
      journal.block = gate;
      final preparing = h.controller.prepareDataChange();
      final queuedBeforeAcquisition = h.controller.toggle();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.dataChangeInProgress, isTrue);
      expect(await h.controller.adjustMinutes(90), isFalse);
      expect(await h.controller.reconcile(), isFalse);
      expect(await h.controller.startForTask(null), isFalse);
      gate.complete();
      final checkpoint = await preparing;
      expect(await queuedBeforeAcquisition, isFalse);
      await expectLater(h.controller.prepareDataChange(), throwsStateError);
      h.advance(const Duration(hours: 2));
      await checkpoint.rollback();
      expect(h.state.sessionId, id);
      expect(h.state.status, TimerStatus.running);
      expect(h.state.remainingAt(h.now), const Duration(seconds: 50));
      expect(h.state.intervals!.single.duration, const Duration(seconds: 10));
      expect(h.state.runningSegmentAt, h.now);
      h.advance(const Duration(seconds: 50));
      await h.controller.reconcile();
      final record = h.sessions.sessions.values.single;
      expect(record.id, id);
      expect(record.actualSeconds, 60);
      expect(record.intervals!.map((part) => part.duration.inSeconds), [
        10,
        50,
      ]);
      expect(
        record.intervals!.last.startedAt.difference(
          record.intervals!.first.endedAt,
        ),
        const Duration(hours: 2),
      );
    },
  );

  test(
    'failed commit remains leased until rollback restores a paused checkpoint',
    () async {
      final h = fixture.Harness();
      addTearDown(h.dispose);
      await h.ready();
      await h.controller.toggle();
      h.advance(const Duration(seconds: 13));
      await h.controller.toggle();
      final original = h.state;
      final checkpoint = await h.controller.prepareDataChange();
      h.journal.failNextWrite = true;
      await expectLater(checkpoint.commit(), throwsStateError);
      expect(h.controller.dataChangeInProgress, isTrue);
      expect(await h.controller.toggle(), isFalse);
      await checkpoint.rollback();
      expect(h.controller.dataChangeInProgress, isFalse);
      expect(h.state.status, TimerStatus.paused);
      expect(h.state.sessionId, original.sessionId);
      expect(h.state.pausedRemaining, original.pausedRemaining);
      expect(h.state.intervals!.single.duration, const Duration(seconds: 13));
      expect(durable(h.journal).sessionId, original.sessionId);
    },
  );

  test('preparation journal failure restores logical active state and releases exclusion', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 9));
    final id = h.state.sessionId;
    h.journal.failNextWrite = true;
    await expectLater(h.controller.prepareDataChange(), throwsStateError);
    expect(h.controller.dataChangeInProgress, isFalse);
    expect(h.state.sessionId, id);
    expect(h.state.status, TimerStatus.running);
    expect(h.state.remainingAt(h.now), const Duration(seconds: 51));
    expect(durable(h.journal).sessionId, id);
    expect(await h.controller.toggle(), isTrue);
  });

  test('explicit clear can discard on success yet preserves uncommitted work through failed-clear rollback', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    await h.controller.reconcile();
    final id = h.state.pendingCompletion!.id;
    final calls = h.sessions.calls;
    final checkpoint = await h.controller.prepareDataChange(
      discardPending: true,
    );
    expect(h.sessions.calls, calls);
    expect(durable(h.journal).pendingCompletion, isNull);
    await checkpoint.rollback();
    // Recovery now flushes the retained outbox under the lease, into the old
    // database, before returning a usable stopped/reviewable timer. Retention
    // is stronger than leaving it pending: the same ID must already be durable.
    expect(h.sessions.sessions[id]?.id, id);
    expect(h.sessions.sessions[id]?.actualSeconds, 60);
    expect(h.sessions.sessions[id]?.completed, isTrue);
    expect(durable(h.journal).pendingCompletion, isNull);
    expect(h.sessions.calls, calls + 1);
    await h.controller.reconcile();
    expect(h.sessions.sessions.keys, [id]);
    expect(h.sessions.countedPomodoros, 1);
    expect(
      h.sessions.calls,
      calls + 1,
      reason:
          'Already flushed work must not be replayed during reconciliation.',
    );
    final cleared = await h.controller.prepareDataChange(discardPending: true);
    h.sessions.sessions.clear();
    await cleared.commit();
    await h.controller.reconcile();
    expect(h.sessions.sessions, isEmpty);
  });

  test('uncertain database compensation can discard a prepared lease without replay', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    late TimerState suspended;
    final checkpoint = await h.controller.prepareDataChange(
      beforeQuiesce: (value, _) async {
        suspended = value;
      },
    );
    h.journal.failNextWrite = true;
    await expectLater(checkpoint.commit(), throwsStateError);
    await checkpoint.discard(keepBlocked: true);
    expect(h.controller.dataChangeInProgress, isTrue);
    expect(h.state.status, TimerStatus.idle);
    expect(durable(h.journal).pendingCompletion, isNull);
    expect(await h.controller.reconcile(), isFalse);
    expect(await h.controller.toggle(), isFalse);
    await h.controller.recoverDataChangeTimer(suspended);
    expect(h.controller.dataChangeInProgress, isFalse);
    expect(h.state.status, TimerStatus.paused);
  });

  test('overdue preparation retains reviewable focus without automatically starting a recovered phase', () async {
    final h = fixture.Harness(
      configuration: const TimerConfiguration(
        focusMinutes: 1,
        autoStartBreak: true,
      ),
    );
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(minutes: 2));
    final checkpoint = await h.controller.prepareDataChange();
    expect(h.sessions.sessions.values.single.phase, TimerPhase.focus);
    expect(h.sessions.countedPomodoros, 1);
    expect(h.state.status, TimerStatus.idle);
    await checkpoint.rollback();
    expect(h.state.lastCompletion, isNotNull);
    await h.controller.reconcile();
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.status, TimerStatus.finished);
    expect(h.state.settlementPending, isTrue);
    expect(h.state.nextAutoStart, isFalse);
    expect(await h.controller.startBreak(), isTrue);
    expect(h.state.phase, TimerPhase.shortBreak);
    expect(h.sessions.countedPomodoros, 1);
  });
  test('durable checkpoint callback precedes idle and committed marker precedes release', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 10));
    final id = h.state.sessionId;
    final events = <String>[];
    final checkpoint = await h.controller.prepareDataChange(
      beforeQuiesce: (suspended, wasRunning) async {
        events.add('prepared');
        expect(wasRunning, isTrue);
        expect(suspended.status, TimerStatus.paused);
        expect(suspended.sessionId, id);
        expect(suspended.runningSegmentAt, isNull);
        expect(suspended.pausedRemaining, const Duration(seconds: 50));
        expect(
          suspended.intervals!.single.duration,
          const Duration(seconds: 10),
        );
        expect(durable(h.journal).status, TimerStatus.running);
        expect(await h.controller.toggle(), isFalse);
      },
      beforeCommitRelease: () async {
        events.add('committed');
        expect(durable(h.journal).status, TimerStatus.idle);
        expect(h.controller.dataChangeInProgress, isTrue);
        expect(await h.controller.toggle(), isFalse);
      },
    );
    await checkpoint.commit();
    expect(events, ['prepared', 'committed']);
    expect(h.controller.dataChangeInProgress, isFalse);
  });

  test('failed pre-quiesce persistence never overwrites the original timer journal', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 10));
    final before = h.journal.data;
    await expectLater(
      h.controller.prepareDataChange(
        beforeQuiesce: (suspended, wasRunning) async {
          h.advance(const Duration(seconds: 2));
          throw StateError('Recovery copy unavailable');
        },
      ),
      throwsStateError,
    );
    expect(h.journal.data, before);
    expect(h.state.status, TimerStatus.running);
    expect(h.state.remainingAt(h.now), const Duration(seconds: 48));
    expect(h.controller.dataChangeInProgress, isFalse);
  });

  test(
    'failed committed-marker publication keeps lease rollback-capable',
    () async {
      final h = fixture.Harness();
      addTearDown(h.dispose);
      await h.ready();
      await h.controller.toggle();
      h.advance(const Duration(seconds: 7));
      final id = h.state.sessionId;
      final checkpoint = await h.controller.prepareDataChange(
        beforeCommitRelease: () async {
          throw StateError('Commit marker write failed');
        },
        beforeRollbackRelease: () async {},
      );
      await expectLater(checkpoint.commit(), throwsStateError);
      expect(h.controller.dataChangeInProgress, isTrue);
      expect(await h.controller.reconcile(), isFalse);
      await checkpoint.rollback();
      expect(h.state.sessionId, id);
      expect(h.state.status, TimerStatus.paused);
      expect(h.state.remainingAt(h.now), const Duration(seconds: 53));
      expect(await h.controller.toggle(), isTrue);
    },
  );

  test('raw bootstrap recovery restores paused segments before constructing a controller', () async {
    final journal = fixture.MemoryJournal();
    final sessions = fixture.MemorySessions();
    final h = fixture.Harness(journal: journal, sessions: sessions);
    h.now = DateTime(2026, 11, 20, 10);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 10));
    final id = h.state.sessionId;
    late TimerState saved;
    await h.controller.prepareDataChange(
      beforeQuiesce: (suspended, _) async {
        saved = suspended;
      },
    );
    final quiescentGeneration = durable(journal).controlGeneration;
    final recoverAt = h.now.add(const Duration(hours: 2));
    h.dispose(); // Simulated process death after prepared recovery was durable.
    final recovered = await recoverTimerJournal(
      journal,
      saved,
      recoveredAt: recoverAt,
    );
    expect(recovered.status, TimerStatus.paused);
    expect(recovered.sessionId, id);
    expect(recovered.controlGeneration, greaterThan(quiescentGeneration));
    expect(recovered.controlChangedAt, recoverAt);
    expect(recovered.endAt, isNull);
    expect(recovered.runningSegmentAt, isNull);
    expect(recovered.pausedRemaining, const Duration(seconds: 50));
    final restored = fixture.Harness(journal: journal, sessions: sessions);
    addTearDown(restored.dispose);
    restored.now = recoverAt;
    await restored.ready();
    expect(sessions.sessions, isEmpty);
    expect(restored.state.status, TimerStatus.paused);
    await restored.controller.toggle();
    restored.advance(const Duration(seconds: 50));
    await restored.controller.reconcile();
    final record = sessions.sessions.values.single;
    expect(record.actualSeconds, 60);
    expect(record.intervals!.map((part) => part.duration.inSeconds), [10, 50]);
  });

  test('raw failed-clear recovery replays old pending only after old data is available', () async {
    final journal = fixture.MemoryJournal();
    final sessions = fixture.MemorySessions();
    final h = fixture.Harness(
      journal: journal,
      sessions: sessions,
      configuration: const TimerConfiguration(
        focusMinutes: 1,
        autoStartBreak: true,
      ),
    );
    await h.ready();
    await h.controller.toggle();
    sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    await h.controller.reconcile();
    final id = h.state.pendingCompletion!.id;
    late TimerState saved;
    await h.controller.prepareDataChange(
      discardPending: true,
      beforeQuiesce: (suspended, _) async {
        saved = suspended;
      },
    );
    h.dispose();
    expect(sessions.sessions, isEmpty);
    await recoverTimerJournal(journal, saved);
    expect(durable(journal).pendingCompletion!.id, id);
    final restored = fixture.Harness(
      journal: journal,
      sessions: sessions,
      configuration: const TimerConfiguration(
        focusMinutes: 1,
        autoStartBreak: true,
      ),
    );
    addTearDown(restored.dispose);
    await restored.ready();
    expect(sessions.sessions.keys, [id]);
    expect(sessions.countedPomodoros, 1);
    expect(restored.state.status, TimerStatus.finished);
    expect(restored.state.nextAutoStart, isFalse);
  });
  test('failed rollback-marker cleanup leaves durable paused work, never resumes early', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 11));
    final id = h.state.sessionId;
    final checkpoint = await h.controller.prepareDataChange(
      beforeRollbackRelease: () async {
        expect(h.controller.dataChangeInProgress, isTrue);
        expect(durable(h.journal).status, TimerStatus.paused);
        expect(durable(h.journal).endAt, isNull);
        expect(durable(h.journal).nextAutoStart, isFalse);
        throw StateError('Recovery marker could not be removed');
      },
    );
    await expectLater(checkpoint.rollback(), throwsStateError);
    expect(h.controller.dataChangeInProgress, isTrue);
    expect(h.state.status, TimerStatus.paused);
    expect(h.state.sessionId, id);
    expect(h.state.pausedRemaining, const Duration(seconds: 49));
    expect(durable(h.journal).status, TimerStatus.paused);
    expect(await h.controller.toggle(), isFalse);
    expect(await h.controller.reconcile(), isFalse);
    await h.controller.recoverDataChangeTimer(
      h.state,
      beforeRelease: () async {},
    );
    expect(h.controller.dataChangeInProgress, isFalse);
  });

  test('runtime persistent recovery clears marker under token while timer stays parked', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 17));
    late TimerState suspended;
    final oldLease = await h.controller.prepareDataChange(
      beforeQuiesce: (value, _) async {
        suspended = value;
      },
    );
    var cleanup = false;
    await h.controller.recoverDataChangeTimer(
      suspended,
      beforeRelease: () async {
        cleanup = true;
        expect(h.controller.dataChangeInProgress, isTrue);
        expect(durable(h.journal).status, TimerStatus.paused);
        expect(await h.controller.toggle(), isFalse);
      },
    );
    expect(cleanup, isTrue);
    expect(h.controller.dataChangeInProgress, isFalse);
    expect(h.state.status, TimerStatus.paused);
    expect(h.state.pausedRemaining, const Duration(seconds: 43));
    await expectLater(oldLease.commit(), throwsStateError);
    expect(h.state.status, TimerStatus.paused);
  });
  test('shared pending gate blocks autonomous writes after preparation acknowledgement error', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(seconds: 10));
    final journalBefore = h.journal.data;
    h.container.read(dataMutationBlockedProvider.notifier).setBlocked(true);
    late TimerState suspended;
    await expectLater(
      h.controller.prepareDataChange(
        beforeQuiesce: (value, _) async {
          suspended = value;
          throw StateError('Prepared marker acknowledgement uncertain');
        },
      ),
      throwsStateError,
    );
    expect(h.journal.data, journalBefore);
    h.advance(const Duration(hours: 1));
    expect(await h.controller.reconcile(), isFalse);
    expect(await h.controller.toggle(), isFalse);
    expect(h.sessions.sessions, isEmpty);
    await h.controller.recoverDataChangeTimer(suspended);
    expect(h.state.status, TimerStatus.paused);
    expect(
      await h.controller.toggle(),
      isFalse,
      reason:
          'Global pending gate remains authoritative after private recovery.',
    );
    h.container.read(dataMutationBlockedProvider.notifier).setBlocked(false);
    expect(await h.controller.toggle(), isTrue);
    h.advance(const Duration(seconds: 50));
    await h.controller.reconcile();
    expect(h.sessions.sessions.values.single.actualSeconds, 60);
  });

  test('clearing shared gate re-arms without spuriously retrying a finished outbox', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    h.sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    await h.controller.reconcile();
    final calls = h.sessions.calls;
    h.container.read(dataMutationBlockedProvider.notifier).setBlocked(true);
    h.container.read(dataMutationBlockedProvider.notifier).setBlocked(false);
    await Future<void>.delayed(Duration.zero);
    expect(h.sessions.calls, calls);
    expect(h.state.pendingCompletion, isNotNull);
    await h.controller.reconcile();
    expect(h.sessions.countedPomodoros, 1);
  });
  test('failed import rollback of a flushed pending break immediately permits focus', () async {
    const config = TimerConfiguration(focusMinutes: 50, shortBreakMinutes: 1);
    final h = fixture.Harness(configuration: config);
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.setPhase(TimerPhase.shortBreak);
    await h.controller.toggle();
    final id = h.state.sessionId;
    h.sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    expect(await h.controller.reconcile(), isFalse);
    expect(h.state.status, TimerStatus.finished);
    expect(h.state.settlement, isNull);
    final lease = await h.controller.prepareDataChange(
      beforeRollbackRelease: () async {},
    );
    expect(h.sessions.sessions.keys, [id]);
    final callsAfterFlush = h.sessions.calls;
    await lease.rollback();
    expect(h.state.status, TimerStatus.idle);
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.plannedSeconds, 3000);
    expect(h.state.pendingCompletion, isNull);
    expect(h.state.settlement, isNull);
    expect(h.state.settlementPending, isFalse);
    expect(await h.controller.toggle(), isTrue);
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.sessionId, isNot(id));
    expect(
      h.sessions.calls,
      callsAfterFlush,
      reason: 'Recovered break was already flushed; starting focus must not replay it.',
    );
    expect(h.sessions.countedPomodoros, 0);
  });

  test('cold prepared recovery of a flushed pending break returns usable configured focus idle', () async {
    const config = TimerConfiguration(focusMinutes: 50, shortBreakMinutes: 1);
    final journal = fixture.MemoryJournal();
    final sessions = fixture.MemorySessions();
    final h = fixture.Harness(
      configuration: config,
      journal: journal,
      sessions: sessions,
    );
    await h.ready();
    await h.controller.setPhase(TimerPhase.shortBreak);
    await h.controller.toggle();
    final id = h.state.sessionId;
    sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 1));
    await h.controller.reconcile();
    late TimerState suspended;
    await h.controller.prepareDataChange(
      beforeQuiesce: (value, _) async {
        suspended = value;
      },
    );
    final callsAfterFlush = sessions.calls;
    h.dispose();
    final normalized = await recoverTimerJournal(
      journal,
      suspended,
      configuration: config,
    );
    expect(normalized.status, TimerStatus.idle);
    expect(normalized.phase, TimerPhase.focus);
    expect(normalized.plannedSeconds, 3000);
    expect(normalized.pendingCompletion, isNull);
    final restored = fixture.Harness(
      configuration: config,
      journal: journal,
      sessions: sessions,
    );
    addTearDown(restored.dispose);
    await restored.ready();
    expect(await restored.controller.toggle(), isTrue);
    expect(restored.state.phase, TimerPhase.focus);
    expect(restored.state.sessionId, isNot(id));
    expect(sessions.calls, callsAfterFlush);
    expect(sessions.sessions.keys, [id]);
  });

  test('finished break with stale non-pending focus settlement normalizes to idle too', () async {
    final at = DateTime(2026, 11, 20, 10);
    final oldFocus = TimerCompletion(
      id: 'old-focus',
      phase: TimerPhase.focus,
      startedAt: at,
      endedAt: at.add(const Duration(minutes: 1)),
      plannedSeconds: 60,
      actualSeconds: 60,
    );
    final snapshot = TimerState(
      status: TimerStatus.finished,
      phase: TimerPhase.shortBreak,
      sessionId: 'done-break',
      startedAt: at.add(const Duration(minutes: 1)),
      plannedSeconds: 60,
      settlement: oldFocus,
      settlementPending: false,
      nextPhase: TimerPhase.focus,
      nextAutoStart: true,
    );
    final journal = fixture.MemoryJournal();
    final recovered = await recoverTimerJournal(journal, snapshot);
    expect(recovered.status, TimerStatus.idle);
    expect(recovered.phase, TimerPhase.focus);
    expect(recovered.settlement, isNull);
    expect(recovered.settlementPending, isFalse);
    final h = fixture.Harness(journal: journal);
    addTearDown(h.dispose);
    await h.ready();
    expect(h.sessions.sessions, isEmpty);
    expect(await h.controller.toggle(), isTrue);
  });

  test('failed abandoned-focus record flush does not leave rollback finished without an exit', () async {
    final h = fixture.Harness();
    addTearDown(h.dispose);
    await h.ready();
    await h.controller.toggle();
    final id = h.state.sessionId;
    h.advance(const Duration(seconds: 9));
    h.sessions.failBeforeCommit = true;
    expect(await h.controller.abandon(), isFalse);
    expect(h.state.status, TimerStatus.finished);
    expect(h.state.settlement, isNull);
    final lease = await h.controller.prepareDataChange(
      beforeRollbackRelease: () async {},
    );
    await lease.rollback();
    expect(h.state.status, TimerStatus.idle);
    expect(h.state.phase, TimerPhase.focus);
    expect(h.sessions.sessions[id]!.actualSeconds, 9);
    expect(h.sessions.sessions[id]!.completed, isFalse);
    expect(h.sessions.countedPomodoros, 0);
    expect(await h.controller.startForTask(null), isTrue);
    expect(h.state.sessionId, isNot(id));
  });
  test('cold idle break outbox flushes on first start without a bootstrap or permission event', () async {
    final at = DateTime(2026, 11, 20, 10);
    final completion = TimerCompletion(
      id: 'pending-break',
      phase: TimerPhase.shortBreak,
      startedAt: at,
      endedAt: at.add(const Duration(minutes: 1)),
      plannedSeconds: 60,
      actualSeconds: 60,
    );
    final suspended = TimerState(
      status: TimerStatus.finished,
      phase: TimerPhase.shortBreak,
      sessionId: completion.id,
      startedAt: at,
      plannedSeconds: 60,
      pendingCompletion: completion,
      lastCompletion: completion,
      nextPhase: TimerPhase.focus,
      nextAutoStart: true,
    );
    final journal = fixture.MemoryJournal();
    await recoverTimerJournal(journal, suspended);
    final h = fixture.Harness(journal: journal);
    addTearDown(h.dispose);
    // Suppress bootstrap reconciliation, then unblock without a flush. This
    // models startup recovery finishing before any UI/native lifecycle event.
    h.container.read(dataMutationBlockedProvider.notifier).setBlocked(true);
    await h.ready();
    expect(h.state.pendingCompletion!.id, completion.id);
    expect(h.state.status, TimerStatus.idle);
    expect(h.sessions.sessions, isEmpty);
    h.container.read(dataMutationBlockedProvider.notifier).setBlocked(false);
    expect(await h.controller.toggle(), isTrue);
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.status, TimerStatus.running);
    expect(h.sessions.sessions.keys, [completion.id]);
    expect(h.sessions.countedPomodoros, 0);
    expect(h.state.pendingCompletion, isNull);
    await h.controller.reconcile();
    expect(h.sessions.calls, 1);
  });
}
