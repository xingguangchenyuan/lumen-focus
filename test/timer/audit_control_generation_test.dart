import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/data/models.dart';

import 'timer_provider_test.dart' as fixture;

class FailingControlEffects implements TimerEffects {
  int failures = 0;
  final applied = <TimerState>[];
  @override
  Future<void> sync(
    TimerState state,
    DateTime now, {
    required bool allowPause,
  }) async {
    if (failures > 0) {
      failures--;
      throw StateError('Permissions IPC failed');
    }
    applied.add(state);
  }
}

void main() {
  late fixture.MemoryJournal journal;
  late FailingControlEffects effects;
  late fixture.MemorySessions sessions;
  late ProviderContainer container;
  late TimerController timer;
  late DateTime now;

  setUp(() async {
    journal = fixture.MemoryJournal();
    effects = FailingControlEffects();
    sessions = fixture.MemorySessions();
    now = DateTime(2026, 11, 20, 10);
    container = ProviderContainer(
      overrides: [
        timerJournalProvider.overrideWithValue(journal),
        timerSessionWriterProvider.overrideWithValue(sessions),
        timerClockProvider.overrideWithValue(() => now),
        timerEffectsProvider.overrideWithValue(effects),
        timerConfigurationProvider.overrideWithValue(
          const TimerConfiguration(focusMinutes: 1, autoStartBreak: true),
        ),
      ],
    );
    timer = container.read(timerProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await timer.reconcile();
  });
  tearDown(() => container.dispose());

  test('two failed platform updates cannot let old pause act after resume, even with same deadline', () async {
    await timer.toggle();
    final original = container.read(timerProvider);
    effects.failures = 2;
    now = now.add(const Duration(seconds: 10));
    expect(
      await timer.toggle(),
      isTrue,
    ); // Paused journal committed; IPC failed.
    final paused = container.read(timerProvider);
    expect(paused.status, TimerStatus.paused);
    expect(paused.controlGeneration, greaterThan(original.controlGeneration));
    expect(
      await timer.toggle(),
      isTrue,
    ); // Resumed journal committed; IPC failed.
    final resumed = container.read(timerProvider);
    expect(resumed.status, TimerStatus.running);
    expect(resumed.sessionId, original.sessionId);
    expect(
      resumed.endAt,
      original.endAt,
      reason: 'Immediate resume can reuse the exact deadline; generation is still necessary.',
    );
    expect(
      effects.applied.last.controlGeneration,
      original.controlGeneration,
      reason: 'Both platform/ledger effects are stale.',
    );
    var ledgerGuardCalled = false;
    final accepted = await timer.toggleForSession(
      original.sessionId!,
      pause: true,
      expectedControlGeneration: original.controlGeneration,
      expectedDeadline: original.endAt,
      guard: () async {
        ledgerGuardCalled = true;
        return true;
      },
    );
    expect(accepted, isFalse);
    expect(
      ledgerGuardCalled,
      isFalse,
      reason: 'The authoritative journal rejects stale controls before consulting an old ledger.',
    );
    expect(container.read(timerProvider).status, TimerStatus.running);
    final durable = TimerState.fromJson(
      jsonDecode(journal.data!) as Map<String, dynamic>,
    );
    expect(durable.controlGeneration, resumed.controlGeneration);
    expect(durable.controlChangedAt, resumed.controlChangedAt);
    expect(resumed.controlChangedAt, now);
  });

  test('ordinary immersive/review UI writes do not invalidate an otherwise valid control', () async {
    await timer.toggle();
    final original = container.read(timerProvider);
    await timer.setImmersive(true);
    await timer.dismissSettlement();
    final afterUi = container.read(timerProvider);
    expect(afterUi.revision, greaterThan(original.revision));
    expect(afterUi.controlGeneration, original.controlGeneration);
    expect(afterUi.controlChangedAt, original.controlChangedAt);
    expect(
      await timer.toggleForSession(
        original.sessionId!,
        pause: true,
        expectedControlGeneration: original.controlGeneration,
        expectedDeadline: original.endAt,
        guard: () async => true,
      ),
      isTrue,
    );
    expect(container.read(timerProvider).status, TimerStatus.paused);
  });

  test('persistent reminder exceptions never suppress durable completion or automatic break', () async {
    effects.failures = 20;
    expect(await timer.toggle(), isTrue);
    final id = container.read(timerProvider).sessionId;
    now = now.add(const Duration(minutes: 1));
    expect(await timer.reconcile(), isTrue);
    expect(sessions.sessions.keys, [id]);
    expect(sessions.countedPomodoros, 1);
    final state = container.read(timerProvider);
    expect(state.status, TimerStatus.running);
    expect(state.phase, TimerPhase.shortBreak);
    expect(state.pendingCompletion, isNull);
    expect(state.sessionId, isNot(id));
    expect(state.error, isNotNull);
  });

  test('correct generation with a mismatched deadline is rejected inside timer queue', () async {
    await timer.toggle();
    final state = container.read(timerProvider);
    expect(
      await timer.toggleForSession(
        state.sessionId!,
        pause: true,
        expectedControlGeneration: state.controlGeneration,
        expectedDeadline: state.endAt!.subtract(const Duration(seconds: 1)),
        guard: () async => true,
      ),
      isFalse,
    );
    expect(container.read(timerProvider).status, TimerStatus.running);
  });
  test('current sub-millisecond deadline accepts its canonical millisecond wire form', () async {
    now = DateTime(2026, 11, 20, 10, 0, 0, 123, 456);
    await timer.toggle();
    final current = container.read(timerProvider);
    final wireDeadline = DateTime.fromMillisecondsSinceEpoch(
      current.endAt!.millisecondsSinceEpoch,
      isUtc: current.endAt!.isUtc,
    );
    expect(wireDeadline.microsecond, 0);
    expect(current.endAt!.microsecond, 456);
    expect(
      await timer.toggleForSession(
        current.sessionId!,
        pause: true,
        expectedControlGeneration: current.controlGeneration,
        expectedDeadline: wireDeadline,
        guard: () async => true,
      ),
      isTrue,
    );
    expect(container.read(timerProvider).status, TimerStatus.paused);
  });
  test(
    'successful reminder retry clears only its transient effects error',
    () async {
      effects.failures = 1;
      expect(await timer.toggle(), isTrue);
      expect(container.read(timerProvider).error, isNotNull);
      expect(await timer.reconcile(), isTrue);
      expect(container.read(timerProvider).error, isNull);
    },
  );
}
