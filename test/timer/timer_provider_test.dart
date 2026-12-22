import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

class MemoryJournal implements TimerJournal {
  String? data;
  bool failNextWrite = false;
  int writes = 0;

  @override
  String? read() => data;

  @override
  Future<void> write(String json) async {
    writes++;
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('disk full');
    }
    data = json;
  }
}

class MemorySessions implements TimerSessionWriter {
  final Map<String, FocusSession> sessions = {};
  int calls = 0;
  int countedPomodoros = 0;
  bool failBeforeCommit = false;
  bool failAfterCommit = false;

  @override
  Future<void> complete(FocusSession session) async {
    calls++;
    if (failBeforeCommit) {
      failBeforeCommit = false;
      throw StateError('database unavailable');
    }
    if (!sessions.containsKey(session.id)) {
      sessions[session.id] = session;
      if (session.completed && session.phase == TimerPhase.focus) {
        countedPomodoros++;
      }
    }
    if (failAfterCommit) {
      failAfterCommit = false;
      throw StateError('process stopped after the transaction');
    }
  }

  @override
  Future<void> review(FocusSession session) async =>
      sessions[session.id] = session;
}

class RecordingEffects implements TimerEffects {
  final List<TimerState> calls = [];
  final List<bool> pausePermissions = [];

  @override
  Future<void> sync(
    TimerState state,
    DateTime now, {
    required bool allowPause,
  }) async {
    calls.add(state);
    pausePermissions.add(allowPause);
  }
}

class BlockingEffects implements TimerEffects {
  final entered = Completer<void>();
  final release = Completer<void>();
  int calls = 0;

  @override
  Future<void> sync(
    TimerState state,
    DateTime now, {
    required bool allowPause,
  }) async {
    calls++;
    if (!entered.isCompleted) entered.complete();
    await release.future;
  }
}

class Harness {
  Harness({
    MemoryJournal? journal,
    MemorySessions? sessions,
    TimerConfiguration configuration = const TimerConfiguration(
      focusMinutes: 1,
    ),
  }) : journal = journal ?? MemoryJournal(),
       sessions = sessions ?? MemorySessions() {
    container = ProviderContainer(
      overrides: [
        timerJournalProvider.overrideWithValue(this.journal),
        timerSessionWriterProvider.overrideWithValue(this.sessions),
        timerClockProvider.overrideWithValue(() => now),
        timerEffectsProvider.overrideWithValue(effects),
        timerConfigurationProvider.overrideWithValue(configuration),
        tasksProvider.overrideWith(
          (ref) => Stream.value([
            FocusTask(
              id: 'task-1',
              title: 'Write one thoughtful page',
              createdAt: now,
              estimatedPomodoros: 4,
              projectId: 'project-1',
            ),
          ]),
        ),
      ],
    );
    subscription = container.listen(timerProvider, (previous, next) {});
    controller = container.read(timerProvider.notifier);
  }

  final MemoryJournal journal;
  final MemorySessions sessions;
  final RecordingEffects effects = RecordingEffects();
  late final ProviderContainer container;
  late final ProviderSubscription<TimerState> subscription;
  late final TimerController controller;
  DateTime now = DateTime.utc(2026, 1, 6, 10);
  TimerState get state => container.read(timerProvider);
  void advance(Duration duration) => now = now.add(duration);
  Future<void> ready() async {
    await Future<void>.delayed(Duration.zero);
    await controller.reconcile();
  }

  void dispose() => container.dispose();
}

void main() {
  test(
    'phase selection completes while startup reminder sync is still pending',
    () async {
      final effects = BlockingEffects();
      final journal = MemoryJournal();
      final container = ProviderContainer(
        overrides: [
          timerJournalProvider.overrideWithValue(journal),
          timerSessionWriterProvider.overrideWithValue(MemorySessions()),
          timerClockProvider.overrideWithValue(
            () => DateTime.utc(2026, 1, 6, 10),
          ),
          timerEffectsProvider.overrideWithValue(effects),
          timerConfigurationProvider.overrideWithValue(
            const TimerConfiguration(focusMinutes: 25),
          ),
        ],
      );
      final subscription = container.listen(timerProvider, (previous, next) {});
      addTearDown(() {
        subscription.close();
        container.dispose();
      });
      final timer = container.read(timerProvider.notifier);

      await effects.entered.future.timeout(const Duration(seconds: 1));
      final switched = await timer
          .setPhase(TimerPhase.shortBreak)
          .timeout(const Duration(seconds: 1));

      expect(switched, isTrue);
      expect(container.read(timerProvider).phase, TimerPhase.shortBreak);
      expect(container.read(timerProvider).plannedSeconds, 5 * 60);
      expect(journal.data, isNotNull);
      expect(effects.release.isCompleted, isFalse);

      effects.release.complete();
      await Future<void>.delayed(Duration.zero);
    },
  );

  test(
    'remaining time is derived from deadline after a background gap',
    () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.ready();
      expect(await h.controller.toggle(), isTrue);
      final deadline = h.state.endAt;
      h.advance(const Duration(seconds: 47));
      expect(h.state.remainingAt(h.now), const Duration(seconds: 13));
      expect(h.state.endAt, deadline);
      await h.controller.reconcile();
      expect(h.state.remainingAt(h.now), const Duration(seconds: 13));
    },
  );

  test('foreground reconcile does not consume a stale next phase on a running timer', () async {
    final journal = MemoryJournal();
    final startedAt = DateTime.utc(2026, 1, 6, 10);
    final deadline = startedAt.add(const Duration(minutes: 1));
    journal.data = jsonEncode(
      TimerState(
        status: TimerStatus.running,
        phase: TimerPhase.focus,
        plannedSeconds: 60,
        pausedRemaining: const Duration(seconds: 60),
        startedAt: startedAt,
        endAt: deadline,
        sessionId: 'active-focus',
        nextPhase: TimerPhase.shortBreak,
        nextAutoStart: true,
      ).toJson(),
    );
    final h = Harness(journal: journal);
    addTearDown(h.dispose);
    await h.ready();

    expect(h.state.status, TimerStatus.running);
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.sessionId, 'active-focus');
    expect(h.state.endAt, deadline);
  });

  test(
    'pause freezes remaining time; resume creates a fresh deadline',
    () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.controller.toggle();
      h.advance(const Duration(seconds: 17));
      await h.controller.toggle();
      expect(h.state.status, TimerStatus.paused);
      expect(h.state.endAt, isNull);
      h.advance(const Duration(hours: 2));
      expect(h.state.remainingAt(h.now), const Duration(seconds: 43));
      await h.controller.toggle();
      expect(h.state.endAt, h.now.add(const Duration(seconds: 43)));
      expect(h.effects.calls.last.status, TimerStatus.running);
    },
  );

  test('strict focus rejects pause and tells notification controls', () async {
    final h = Harness(
      configuration: const TimerConfiguration(
        focusMinutes: 1,
        strictMode: true,
      ),
    );
    addTearDown(h.dispose);
    await h.controller.toggle();
    expect(await h.controller.toggle(), isFalse);
    expect(h.state.status, TimerStatus.running);
    expect(h.effects.pausePermissions.last, isFalse);
  });

  test('an unexpired process restart preserves the exact deadline', () async {
    final journal = MemoryJournal();
    final h = Harness(journal: journal);
    await h.controller.toggle();
    final deadline = h.state.endAt;
    h.dispose();
    final restored = Harness(journal: journal);
    addTearDown(restored.dispose);
    restored.advance(const Duration(seconds: 40));
    await restored.ready();
    expect(restored.state.status, TimerStatus.running);
    expect(restored.state.endAt, deadline);
    expect(
      restored.state.remainingAt(restored.now),
      const Duration(seconds: 20),
    );
    expect(
      restored.effects.calls.where(
        (state) => state.status == TimerStatus.running,
      ),
      hasLength(1),
    );
  });

  test(
    'expired restart catches up once using scheduled end, not reopen time',
    () async {
      final journal = MemoryJournal();
      final sessions = MemorySessions();
      final h = Harness(journal: journal, sessions: sessions);
      await h.controller.toggle();
      final deadline = h.state.endAt;
      final sessionId = h.state.sessionId;
      h.dispose();
      final restored = Harness(journal: journal, sessions: sessions);
      addTearDown(restored.dispose);
      restored.advance(const Duration(hours: 8));
      await restored.ready();
      await Future.wait(
        List.generate(8, (_) => restored.controller.reconcile()),
      );
      expect(restored.state.status, TimerStatus.finished);
      expect(restored.state.completedRounds, 1);
      expect(restored.state.settlementPending, isTrue);
      expect(sessions.sessions.keys, [sessionId]);
      expect(sessions.sessions[sessionId]!.endedAt, deadline);
      expect(sessions.countedPomodoros, 1);
      expect(sessions.calls, 1);
    },
  );

  test(
    'completion outbox replays the same id after a committed transaction crash',
    () async {
      final journal = MemoryJournal();
      final sessions = MemorySessions();
      final h = Harness(journal: journal, sessions: sessions);
      await h.ready();
      await h.controller.toggle();
      sessions.failAfterCommit = true;
      h.advance(const Duration(minutes: 2));
      expect(await h.controller.reconcile(), isFalse);
      expect(h.state.pendingCompletion, isNotNull);
      final id = h.state.pendingCompletion!.id;
      h.dispose();
      final restored = Harness(journal: journal, sessions: sessions);
      addTearDown(restored.dispose);
      await restored.ready();
      expect(restored.state.pendingCompletion, isNull);
      expect(sessions.sessions.keys, [id]);
      expect(sessions.countedPomodoros, 1);
      expect(restored.state.completedRounds, 1);
    },
  );

  test(
    'a failed storage write does not start a non-durable timer or notification',
    () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.ready();
      final priorEffects = h.effects.calls.length;
      h.journal.failNextWrite = true;
      expect(await h.controller.toggle(), isFalse);
      expect(h.state.status, TimerStatus.idle);
      expect(h.effects.calls, hasLength(priorEffects));
      expect(h.state.error, isNotNull);
    },
  );

  test(
    'notification synchronization happens once per transition, not per frame',
    () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.ready();
      await h.controller.toggle();
      for (var index = 0; index < 10; index++) {
        await h.controller.reconcile();
      }
      expect(
        h.effects.calls.where((state) => state.status == TimerStatus.running),
        hasLength(1),
      );
      await h.controller.toggle();
      expect(h.effects.calls.last.status, TimerStatus.paused);
      expect(h.effects.calls.last.endAt, isNull);
      await h.controller.toggle();
      expect(
        h.effects.calls.where((state) => state.status == TimerStatus.running),
        hasLength(2),
      );
    },
  );

  test(
    'automatic breaks start once at the current time after an overdue restore',
    () async {
      final h = Harness(
        configuration: const TimerConfiguration(
          focusMinutes: 1,
          shortBreakMinutes: 2,
          autoStartBreak: true,
        ),
      );
      addTearDown(h.dispose);
      await h.controller.toggle();
      h.advance(const Duration(days: 1));
      await h.controller.reconcile();
      expect(h.state.phase, TimerPhase.shortBreak);
      expect(h.state.status, TimerStatus.running);
      expect(h.state.endAt, h.now.add(const Duration(minutes: 2)));
      expect(h.sessions.countedPomodoros, 1);
      expect(h.state.settlementPending, isTrue);
    },
  );

  test('persisted continuation survives a database failure before an automatic break', () async {
    final journal = MemoryJournal();
    final sessions = MemorySessions();
    const configuration = TimerConfiguration(
      focusMinutes: 1,
      autoStartBreak: true,
    );
    final h = Harness(
      journal: journal,
      sessions: sessions,
      configuration: configuration,
    );
    await h.ready();
    await h.controller.toggle();
    sessions.failBeforeCommit = true;
    h.advance(const Duration(minutes: 2));
    await h.controller.reconcile();
    expect(h.state.nextPhase, TimerPhase.shortBreak);
    h.dispose();
    final restored = Harness(
      journal: journal,
      sessions: sessions,
      configuration: configuration,
    );
    addTearDown(restored.dispose);
    await restored.ready();
    expect(restored.state.phase, TimerPhase.shortBreak);
    expect(restored.state.status, TimerStatus.running);
    expect(restored.state.nextPhase, isNull);
    expect(sessions.countedPomodoros, 1);
  });

  test('the configured fourth completed focus earns a long break', () async {
    final h = Harness(
      configuration: const TimerConfiguration(
        focusMinutes: 1,
        longBreakEvery: 4,
      ),
    );
    addTearDown(h.dispose);
    for (var index = 0; index < 4; index++) {
      if (index == 0) {
        await h.controller.toggle();
      } else {
        await h.controller.startAnother();
      }
      h.advance(const Duration(minutes: 1));
      await h.controller.reconcile();
    }
    expect(h.state.completedRounds, 4);
    await h.controller.startBreak();
    expect(h.state.phase, TimerPhase.longBreak);
    expect(h.state.status, TimerStatus.running);
  });

  test(
    'skip and abandon retain incomplete time without earning rounds',
    () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.controller.toggle();
      h.advance(const Duration(seconds: 12));
      await h.controller.skip();
      expect(h.state.phase, TimerPhase.shortBreak);
      expect(h.state.status, TimerStatus.idle);
      expect(h.state.completedRounds, 0);
      expect(h.sessions.sessions.values.single.actualSeconds, 12);
      expect(h.sessions.sessions.values.single.completed, isFalse);
      await h.controller.toggle();
      h.advance(const Duration(seconds: 9));
      await h.controller.abandon();
      expect(h.state.phase, TimerPhase.focus);
      expect(h.sessions.sessions, hasLength(2));
      expect(h.sessions.countedPomodoros, 0);
    },
  );

  test(
    'quick notes survive recovery and are saved in the finished session',
    () async {
      final journal = MemoryJournal();
      final sessions = MemorySessions();
      final h = Harness(journal: journal, sessions: sessions);
      await h.ready();
      await h.controller.toggle();
      final deadline = h.state.endAt;
      expect(await h.controller.addFocusNote('Follow up on the chart'), isTrue);
      expect(
        await h.controller.addFocusNote('Ask Mina about the source'),
        isTrue,
      );
      expect(h.state.status, TimerStatus.running);
      expect(h.state.endAt, deadline);
      expect(h.state.note, 'Follow up on the chart\nAsk Mina about the source');
      final expectedNote = h.state.note;

      final durable = TimerState.fromJson(
        jsonDecode(journal.data!) as Map<String, dynamic>,
      );
      expect(durable.note, h.state.note);
      final oldSnapshot = durable.toJson()..remove('note');
      expect(TimerState.fromJson(oldSnapshot).note, isEmpty);
      final sessionId = durable.sessionId;
      h.dispose();

      final restored = Harness(journal: journal, sessions: sessions);
      addTearDown(restored.dispose);
      await restored.ready();
      expect(restored.state.status, TimerStatus.running);
      expect(restored.state.note, expectedNote);
      restored.advance(const Duration(minutes: 1));
      await restored.controller.reconcile();
      expect(sessions.sessions[sessionId]!.note, expectedNote);
    },
  );

  test(
    'a task snapshot follows completion and review never increments it again',
    () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.ready();
      expect(await h.controller.startForTask('task-1'), isTrue);
      expect(await h.controller.startForTask('task-1'), isFalse);
      expect(await h.controller.selectTask(null), isFalse);
      h.advance(const Duration(minutes: 1));
      await h.controller.reconcile();
      final id = h.state.settlement!.id;
      expect(h.sessions.sessions[id]!.taskTitle, 'Write one thoughtful page');
      expect(h.sessions.sessions[id]!.projectId, 'project-1');
      await h.controller.saveReview(note: '  Finished the draft  ', rating: 5);
      expect(h.sessions.sessions[id]!.note, 'Finished the draft');
      expect(h.sessions.sessions[id]!.rating, 5);
      expect(h.sessions.countedPomodoros, 1);
    },
  );

  test('settings/data reset removes active deadline, task, completion and immersion', () async {
    final h = Harness();
    addTearDown(h.dispose);
    await h.controller.toggle();
    await h.controller.setImmersive(true);
    await h.controller.resetForDataChange();
    expect(h.state.status, TimerStatus.idle);
    expect(h.state.endAt, isNull);
    expect(h.state.immersive, isFalse);
    expect(h.state.pendingCompletion, isNull);
    expect(h.state.taskId, isNull);
    expect(h.effects.calls.last.isActive, isFalse);
    expect(
      TimerState.fromJson(jsonDecode(h.journal.data!) as Map<String, dynamic>)
          .status,
      TimerStatus.idle,
    );
  });

  test(
    'invalid durable snapshots recover to the configured idle duration',
    () async {
      final journal = MemoryJournal()
        ..data = '{"version":1,"status":"running"}';
      final h = Harness(
        journal: journal,
        configuration: const TimerConfiguration(focusMinutes: 50),
      );
      addTearDown(h.dispose);
      await h.ready();
      expect(h.state.status, TimerStatus.idle);
      expect(h.state.plannedSeconds, 3000);
    },
  );

  test('paused and idle snapshots round trip without precision loss', () {
    final state = TimerState(
      status: TimerStatus.paused,
      pausedRemaining: const Duration(microseconds: 12345678),
      startedAt: DateTime.utc(2026),
      sessionId: 'stable-id',
      taskId: 'task-1',
      completedRounds: 3,
      immersive: true,
    );
    final decoded = TimerState.fromJson(
      jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
    );
    expect(decoded.pausedRemaining, state.pausedRemaining);
    expect(decoded.status, TimerStatus.paused);
    expect(decoded.completedRounds, 3);
    expect(decoded.immersive, isTrue);
  });
}
