import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lumen_timer_guard/lumen_timer_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'package:lumen_focus/core/foreground_timer.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/recurrence.dart' show TaskRecurrence;
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

import '../timer/timer_provider_test.dart' as timer_fixture;
import 'reminder_lifecycle_test.dart';

class PlanNotifications implements FlutterLocalNotificationsPlugin {
  final scheduled = <int>[];
  final cancelled = <int>[];
  final calls = <Map<Symbol, dynamic>>[];
  final pending = <int>{};
  void Function(int id)? onAccepted;
  bool loseAcknowledgement = false;
  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelled.add(id);
    pending.remove(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #zonedSchedule) {
      final id = invocation.namedArguments[#id] as int;
      scheduled.add(id);
      pending.add(id);
      calls.add(invocation.namedArguments);
      onAccepted?.call(id);
      if (loseAcknowledgement) {
        throw StateError('accepted plan but acknowledgement lost');
      }
      return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

class AsyncTestGuard implements AtomicTimerGuard {
  Future<void> _tail = Future<void>.value();
  int holders = 0;
  int maxHolders = 0;
  @override
  Future<T> run<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _tail = _tail.then((_) async {
      holders++;
      if (holders > maxHolders) {
        maxHolders = holders;
      }
      try {
        result.complete(await action());
      } on Object catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        holders--;
      }
    });
    return result.future;
  }
}

Future<void> syncControl(
  ReminderHarness h, {
  required String id,
  required DateTime deadline,
  required int generation,
  required bool paused,
  required TimerReminderReason reason,
  DateTime? transitionAt,
  bool active = true,
}) => h.service.syncTimer(
  sessionId: id,
  controlGeneration: generation,
  revision: generation + 100,
  transitionAt: transitionAt ?? h.now,
  originalDeadline: deadline,
  endAt: active && !paused ? deadline : null,
  phase: TimerPhase.focus,
  remaining: const Duration(seconds: 30),
  active: active,
  paused: paused,
  reason: reason,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tz_data.initializeTimeZones);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'persistent old A cancellation failure cannot starve B alarm or foreground',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      final aDeadline = await h.start('A');
      final aId = h.store.record('A')['notificationId'] as int;
      h.platform.cancellationFailures.add(aId);
      await expectLater(
        syncControl(
          h,
          id: 'A',
          deadline: aDeadline,
          generation: 2,
          paused: false,
          active: false,
          reason: TimerReminderReason.abandon,
        ),
        throwsStateError,
      );
      final bDeadline = await h.start('B');
      final bId = h.store.record('B')['notificationId'];
      expect(h.platform.scheduled[bId]?.deadline, bDeadline);
      expect(h.foreground.snapshots.last['sessionId'], 'B');
      expect(h.foreground.snapshots.last['active'], isTrue);
      expect(
        h.service.syncFailures.any((failure) => failure.sessionId == 'A'),
        isTrue,
      );
      expect(h.store.record('A')['lastFailure'], isNotNull);
      h.platform.cancellationFailures.clear();
      await h.service.refreshPermissions();
      expect(h.store.record('A')['osState'], 'cancelled');
      expect(h.store.record('A').containsKey('lastFailure'), isFalse);
      expect(h.platform.scheduled.containsKey(bId), isTrue);
    },
  );

  test('desired generation/deadline and foreground update before repeated permission failures return', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = h.now.add(const Duration(minutes: 1));
    await syncControl(
      h,
      id: 'ipc',
      deadline: deadline,
      generation: 1,
      paused: false,
      reason: TimerReminderReason.start,
    );
    final old = Map<String, dynamic>.of(h.foreground.snapshots.last);
    h.platform.failPermissions = 2;
    await expectLater(
      syncControl(
        h,
        id: 'ipc',
        deadline: deadline,
        generation: 2,
        paused: true,
        reason: TimerReminderReason.pause,
      ),
      throwsStateError,
    );
    expect(h.store.record('ipc')['status'], 'paused');
    expect(h.store.record('ipc')['sourceRevision'], 2);
    expect(h.foreground.snapshots.last['sourceRevision'], 2);
    expect(h.foreground.snapshots.last['paused'], isTrue);
    final newDeadline = h.now.add(const Duration(minutes: 3));
    await expectLater(
      syncControl(
        h,
        id: 'ipc',
        deadline: newDeadline,
        generation: 3,
        paused: false,
        reason: TimerReminderReason.resume,
      ),
      throwsStateError,
    );
    expect(
      h.store.record('ipc')['deadline'],
      newDeadline.millisecondsSinceEpoch,
    );
    expect(h.store.record('ipc')['sourceRevision'], 3);
    expect(h.foreground.snapshots.last['sourceRevision'], 3);
    expect(h.foreground.snapshots.last['endAt'], newDeadline);
    expect(
      await h.service.canHandleTimerIntent(
        ReminderIntent(
          kind: ReminderIntentKind.pause,
          sessionId: 'ipc',
          revision: old['revision'] as int,
          sourceRevision: old['sourceRevision'] as int?,
          deadline: old['deadline'] as DateTime?,
        ),
        currentSessionId: 'ipc',
      ),
      isFalse,
    );
  });

  for (final reason in [
    TimerReminderReason.pause,
    TimerReminderReason.abandon,
    TimerReminderReason.reset,
  ]) {
    test(
      'pre-deadline ${reason.name} still cancels after delayed IPC crosses endAt',
      () async {
        final h = ReminderHarness();
        addTearDown(h.dispose);
        final deadline = await h.start('stop-${reason.name}');
        final id = h.store.record('stop-${reason.name}')['notificationId'];
        final committedAt = deadline.subtract(const Duration(milliseconds: 5));
        h.now = committedAt;
        h.platform.onPermissionRead = () =>
            h.now = deadline.add(const Duration(milliseconds: 1));
        await h.service.syncTimer(
          sessionId: reason == TimerReminderReason.reset
              ? null
              : 'stop-${reason.name}',
          controlGeneration: 2,
          transitionAt: committedAt,
          originalDeadline: deadline,
          endAt: null,
          phase: TimerPhase.focus,
          remaining: const Duration(milliseconds: 5),
          active: reason == TimerReminderReason.pause,
          paused: reason == TimerReminderReason.pause,
          reason: reason,
        );
        expect(h.now.isAfter(deadline), isTrue);
        expect(h.platform.cancelled, contains(id));
        expect(h.store.record('stop-${reason.name}')['osState'], 'cancelled');
      },
    );
  }

  test('cold future active alarm is reasserted after OS erase with identical permission bits', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('erased');
    final id = h.store.record('erased')['notificationId'];
    h.platform.scheduled.clear();
    h.service = h.makeService();
    await h.service.refreshPermissions();
    expect(h.platform.scheduled[id]?.deadline, deadline);
    expect(h.platform.requests, hasLength(2));
    await h.service.refreshPermissions();
    expect(
      h.platform.requests,
      hasLength(2),
      reason: 'Only one cold reassertion is needed.',
    );
    h.now = deadline.add(const Duration(seconds: 1));
    h.service = h.makeService();
    await h.service.refreshPermissions();
    expect(
      h.platform.requests,
      hasLength(2),
      reason: 'An overdue cue is never rescheduled.',
    );
    expect(h.platform.cancelled, isEmpty);
  });

  for (final uncertain in [false, true]) {
    test(
      'same-ID rejected reschedule retains ${uncertain ? 'uncertain' : 'scheduled'} predecessor ownership',
      () async {
        final h = ReminderHarness();
        addTearDown(h.dispose);
        if (uncertain) {
          h.platform.failScheduling = 1;
          h.platform.acceptThenThrow = true;
        }
        final deadline = h.now.add(const Duration(minutes: 1));
        if (uncertain) {
          await expectLater(h.start('predecessor'), throwsStateError);
        } else {
          await h.start('predecessor');
        }
        final id = h.store.record('predecessor')['notificationId'];
        h.platform.scheduleAccepted = false;
        h.platform.current = const ReminderPermissions(
          notifications: true,
          exactAlarms: true,
        );
        await h.service.refreshPermissions();
        expect(h.platform.scheduled.containsKey(id), isTrue);
        expect(
          h.store.record('predecessor')['osState'],
          uncertain ? 'uncertain' : 'scheduled',
        );
        h.now = deadline;
        await h.complete('predecessor', deadline);
        expect(
          await h.service.claimForegroundCompletion(
            sessionId: 'predecessor',
            deadline: deadline,
            phase: TimerPhase.focus,
          ),
          isFalse,
        );
      },
    );
  }

  test('persistent native initialization failure does not block a proven no-OS foreground claim', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    h.platform.failInitialization = 100;
    final deadline = h.now.add(const Duration(minutes: 1));
    await expectLater(h.start('init-failed'), throwsStateError);
    expect(h.store.record('init-failed')['osState'], 'none');
    expect(h.platform.requests, isEmpty);
    h.now = deadline;
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'init-failed',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isTrue,
    );
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'init-failed',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
  });

  test('completed session identity cannot overwrite its overdue cue with a new future phase', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('never-reuse');
    final id = h.store.record('never-reuse')['notificationId'];
    h.now = deadline.add(const Duration(seconds: 1));
    await h.complete('never-reuse', deadline);
    await expectLater(h.start('never-reuse'), throwsStateError);
    expect(h.platform.scheduled[id]?.deadline, deadline);
    expect(h.platform.cancelled, isEmpty);
  });

  test('real timer journal generation rejects stale ledger guard after two failed control writes', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    h.now = h.now.add(const Duration(microseconds: 123));
    final container = ProviderContainer(
      overrides: [
        timerClockProvider.overrideWithValue(() => h.now),
        timerJournalProvider.overrideWithValue(timer_fixture.MemoryJournal()),
        timerSessionWriterProvider.overrideWithValue(
          timer_fixture.MemorySessions(),
        ),
        timerConfigurationProvider.overrideWithValue(
          const TimerConfiguration(focusMinutes: 1),
        ),
        timerEffectsProvider.overrideWithValue(
          CallbackTimerEffects(
            (state, at, allow) => h.service.syncTimer(
              endAt: state.status == TimerStatus.running ? state.endAt : null,
              phase: state.phase,
              remaining: state.remainingAt(at),
              active: state.isActive,
              paused: state.status == TimerStatus.paused,
              allowPause: allow,
              sessionId: state.sessionId ?? state.transitionSessionId,
              revision: state.revision,
              controlGeneration: state.controlGeneration,
              transitionAt: state.controlChangedAt,
              originalDeadline: state.originalDeadline,
              reason: TimerReminderReason.values.byName(state.transition.name),
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final timer = container.read(timerProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await timer.reconcile();
    expect(await timer.toggle(), isTrue);
    final initial = container.read(timerProvider);
    final snapshot = h.foreground.snapshots.last;
    final old = ReminderIntent(
      kind: ReminderIntentKind.pause,
      sessionId: initial.sessionId,
      revision: snapshot['revision'] as int,
      sourceRevision: snapshot['sourceRevision'] as int?,
      deadline: snapshot['deadline'] as DateTime?,
    );
    expect(
      old.deadline!.millisecondsSinceEpoch,
      initial.endAt!.millisecondsSinceEpoch,
    );
    h.store.failNextCommit = true;
    await timer.toggle();
    h.store.failNextCommit = true;
    await timer.toggle();
    final resumed = container.read(timerProvider);
    expect(resumed.status, TimerStatus.running);
    expect(resumed.controlGeneration, greaterThan(initial.controlGeneration));
    expect(
      resumed.endAt!.millisecondsSinceEpoch,
      initial.endAt!.millisecondsSinceEpoch,
      reason: 'Same-deadline resume still has a new control generation.',
    );
    expect(
      await h.service.canHandleTimerIntent(
        old,
        currentSessionId: resumed.sessionId,
      ),
      isTrue,
      reason: 'The reminder store is deliberately stale; only timer authority can reject.',
    );
    expect(
      await timer.toggleForSession(
        resumed.sessionId!,
        pause: true,
        expectedControlGeneration: old.sourceRevision,
        expectedDeadline: old.deadline,
        guard: () => h.service.canHandleTimerIntent(
          old,
          currentSessionId: resumed.sessionId,
        ),
      ),
      isFalse,
    );
    expect(container.read(timerProvider).status, TimerStatus.running);
  });

  test('v1 future active journal adopts its fixed ID instead of scheduling a duplicate', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = h.now.add(const Duration(minutes: 1));
    h.platform.scheduled[legacyTimerNotificationId] = TimerNotificationRequest(
      id: legacyTimerNotificationId,
      sessionId: 'old-unidentified',
      revision: 0,
      deadline: deadline,
      phase: TimerPhase.focus,
      exact: false,
      sound: 'bell',
      vibration: true,
      chinese: false,
    );
    await syncControl(
      h,
      id: 'v1-restored',
      deadline: deadline,
      generation: 0,
      paused: false,
      reason: TimerReminderReason.reconcile,
    );
    expect(
      h.store.record('v1-restored')['notificationId'],
      legacyTimerNotificationId,
    );
    expect(h.store.record('v1-restored')['legacyAdopted'], isTrue);
    expect(h.platform.scheduled.keys, [legacyTimerNotificationId]);
    h.now = deadline.add(const Duration(milliseconds: 1));
    await h.complete('v1-restored', deadline);
    expect(h.platform.cancelled, isEmpty);
    await h.start('new-phase');
    expect(
      h.store.record('new-phase')['notificationId'],
      isNot(legacyTimerNotificationId),
    );
    expect(h.platform.scheduled.containsKey(legacyTimerNotificationId), isTrue);
  });

  test(
    'formerly colliding plan keys receive distinct stable persistent IDs',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      final plugin = PlanNotifications();
      final service = ReminderService(
        plugin: plugin,
        platform: h.platform,
        foreground: h.foreground,
        store: h.store,
        clock: () => h.now,
      );
      addTearDown(service.dispose);
      final tasks = [
        FocusTask(
          id: 'fixture-task-1',
          title: 'One',
          createdAt: h.now,
          reminderAt: h.now.add(const Duration(hours: 1)),
        ),
        FocusTask(
          id: 'fixture-task-250',
          title: 'Two',
          createdAt: h.now,
          reminderAt: h.now.add(const Duration(hours: 2)),
        ),
      ];
      await service.syncPlans(tasks: tasks, schedules: []);
      final firstIds = plugin.scheduled.toList();
      expect(firstIds.toSet(), hasLength(2));
      expect(firstIds, everyElement(lessThan(legacyTimerNotificationId)));
      await service.syncPlans(tasks: tasks, schedules: []);
      expect(plugin.scheduled.skip(2).toList(), firstIds);
    },
  );

  test('plan allocation is bulk and capped to 60 selected rules, with absent source mappings pruned', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final plugin = PlanNotifications();
    final service = ReminderService(
      plugin: plugin,
      platform: h.platform,
      foreground: h.foreground,
      store: h.store,
      clock: () => h.now,
    );
    addTearDown(service.dispose);
    final tasks = List.generate(
      100,
      (index) => FocusTask(
        id: 'task-$index',
        title: '$index',
        createdAt: h.now,
        reminderAt: h.now.add(Duration(hours: 1, seconds: index)),
      ),
    );
    await service.syncPlans(tasks: tasks, schedules: []);
    expect(plugin.scheduled, hasLength(60));
    expect(h.store.state['planIdentities'] as Map, hasLength(60));
    final sequence = h.store.state['nextPlanNotificationId'] as int;
    await service.syncPlans(tasks: tasks.skip(2).toList(), schedules: []);
    expect(h.store.state['planIdentities'] as Map, hasLength(60));
    expect(h.store.state['nextPlanNotificationId'], sequence + 2);
  });

  test('an explicit stop 571us before deadline is not rounded into an inexact completed alarm', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final transition = DateTime(2026, 11, 20, 10, 0, 0, 0, 100);
    final deadline = DateTime(2026, 11, 20, 10, 0, 0, 0, 671);
    h.now = transition.subtract(const Duration(seconds: 1));
    await h.service.syncTimer(
      sessionId: 'sub-ms',
      controlGeneration: 1,
      transitionAt: h.now,
      originalDeadline: deadline,
      endAt: deadline,
      phase: TimerPhase.focus,
      remaining: const Duration(milliseconds: 1),
      active: true,
      paused: false,
      reason: TimerReminderReason.start,
    );
    final id = h.store.record('sub-ms')['notificationId'];
    expect(
      h.store.record('sub-ms')['deadlineMicros'],
      deadline.microsecondsSinceEpoch,
    );
    h.now = transition;
    h.platform.onPermissionRead = () =>
        h.now = deadline.add(const Duration(microseconds: 10));
    await h.service.syncTimer(
      sessionId: 'sub-ms',
      controlGeneration: 2,
      transitionAt: transition,
      originalDeadline: deadline,
      endAt: null,
      phase: TimerPhase.focus,
      remaining: const Duration(microseconds: 571),
      active: true,
      paused: true,
      reason: TimerReminderReason.pause,
    );
    expect(deadline.millisecondsSinceEpoch, transition.millisecondsSinceEpoch);
    expect(h.platform.cancelled, contains(id));
    expect(
      h.store.record('sub-ms')['stoppedAtMicros'],
      transition.microsecondsSinceEpoch,
    );
    expect(h.store.record('sub-ms')['osState'], 'cancelled');
  });

  test('actual foreground engine holds one cross-owner lease across old read and stop before B publishes', () async {
    final guard = AsyncTestGuard();
    final now = DateTime(2026, 11, 20, 10);
    Map<String, dynamic> value(String id, int generation, DateTime deadline) =>
        {
          'sessionId': id,
          'revision': generation,
          'sourceRevision': generation,
          'deadline': deadline.millisecondsSinceEpoch,
          'endAt': deadline.millisecondsSinceEpoch,
          'active': true,
          'paused': false,
          'allowPause': true,
        };
    var persisted = value('A', 1, now.add(const Duration(minutes: 1)));
    var clock = now;
    final readEntered = Completer<void>();
    final releaseRead = Completer<void>();
    var blockRead = false;
    final effects = <String>[];
    final events = <ForegroundTimerAction>[];
    final engine = ForegroundCountdownEngine(
      guard: guard,
      clock: () => clock,
      readSnapshot: () async {
        final captured = Map<String, dynamic>.of(persisted);
        if (blockRead) {
          blockRead = false;
          readEntered.complete();
          await releaseRead.future;
        }
        return captured;
      },
      render: (snapshot, _) async =>
          effects.add('render:${snapshot['sessionId']}'),
      stop: () async => effects.add('stop:${persisted['sessionId']}'),
      onAction: events.add,
    );
    await engine.start(now);
    clock = now.add(const Duration(minutes: 1, milliseconds: 1));
    blockRead = true;
    final expiry = engine.tick(clock);
    await readEntered.future;
    final next = TimerServiceGuard.run<void>(() async {
      persisted = value('B', 2, clock.add(const Duration(minutes: 5)));
      effects.add('start:B');
    }, guard: guard);
    await Future<void>.delayed(Duration.zero);
    expect(effects, isNot(contains('start:B')));
    releaseRead.complete();
    await Future.wait([expiry, next]);
    expect(effects.indexOf('stop:A'), lessThan(effects.indexOf('start:B')));
    expect(effects, isNot(contains('stop:B')));
    expect(events.single.sessionId, 'A');
    expect(guard.maxHolders, 1);
    // A late queued message/tick now reads B under the same lease and cannot
    // carry A's stop/update across B's publication.
    await engine.receiveSnapshot(
      value('A', 1, now.add(const Duration(minutes: 1))),
    );
    await engine.tick(clock);
    expect(effects.where((effect) => effect.startsWith('stop:')), ['stop:A']);
    expect(effects.last, 'render:B');
  });

  test('dated recurring task instance is one-shot at its future occurrence; template and schedule may repeat', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final plugin = PlanNotifications();
    final service = ReminderService(
      plugin: plugin,
      platform: h.platform,
      foreground: h.foreground,
      store: h.store,
      clock: () => h.now,
    );
    addTearDown(service.dispose);
    final future = h.now.add(const Duration(days: 3));
    await service.syncPlans(
      tasks: [
        FocusTask(
          id: 'dated',
          title: 'Future daily instance',
          createdAt: h.now,
          dueAt: future,
          occurrenceKey: '2026-11-23',
          recurrence: 'daily',
          reminderAt: future,
        ),
        FocusTask(
          id: 'template',
          title: 'Legacy undated template',
          createdAt: h.now,
          recurrence: 'daily',
          reminderAt: h.now.add(const Duration(hours: 1)),
        ),
      ],
      schedules: [
        FocusSchedule(id: 'weekly', hour: 9, minute: 0, weekdays: [1]),
      ],
    );
    final dated = plugin.calls.singleWhere(
      (value) => value[#title] == 'Future daily instance',
    );
    expect(dated[#matchDateTimeComponents], isNull);
    expect(
      (dated[#scheduledDate] as DateTime).millisecondsSinceEpoch,
      future.millisecondsSinceEpoch,
    );
    final template = plugin.calls.singleWhere(
      (value) => value[#title] == 'Legacy undated template',
    );
    expect(template[#matchDateTimeComponents], DateTimeComponents.time);
    expect(
      plugin.calls.where(
        (value) =>
            value[#matchDateTimeComponents] ==
            DateTimeComponents.dayOfWeekAndTime,
      ),
      hasLength(1),
    );
  });

  test('future-start undated daily templates use a bounded post-activation one-shot window', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final plugin = PlanNotifications();
    final service = ReminderService(
      plugin: plugin,
      platform: h.platform,
      foreground: h.foreground,
      store: h.store,
      clock: () => h.now,
    );
    addTearDown(service.dispose);
    final activation = h.now.add(const Duration(days: 5));
    await service.syncPlans(
      tasks: [
        FocusTask(
          id: 'future-template',
          title: 'Begin daily focus later',
          createdAt: h.now,
          recurrence: TaskRecurrence.daily,
          reminderAt: DateTime(
            activation.year,
            activation.month,
            activation.day,
            9,
            15,
          ),
        ),
      ],
      schedules: [],
    );
    final instances = plugin.calls
        .where((call) => call[#title] == 'Begin daily focus later')
        .toList();
    expect(instances, hasLength(14));
    for (final call in instances) {
      final date = call[#scheduledDate] as DateTime;
      expect(
        date.isBefore(
          DateTime(activation.year, activation.month, activation.day),
        ),
        isFalse,
      );
      expect(call[#matchDateTimeComponents], isNull);
    }
  });

  test('plan ownership is durable before acceptance and cold reconciliation cancels a lost acknowledgement', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final plugin = PlanNotifications()..loseAcknowledgement = true;
    final service = ReminderService(
      plugin: plugin,
      platform: h.platform,
      foreground: h.foreground,
      store: h.store,
      clock: () => h.now,
    );
    addTearDown(service.dispose);
    plugin.onAccepted = (id) {
      final entry = (h.store.state['planOwned'] as Map)['$id'] as Map;
      expect(
        entry['state'],
        'scheduling',
        reason: 'Must commit identity before invoking OS.',
      );
    };
    await service.syncPlans(
      tasks: [
        FocusTask(
          id: 'plan-crash',
          title: 'Plan',
          createdAt: h.now,
          reminderAt: h.now.add(const Duration(hours: 1)),
        ),
      ],
      schedules: [],
    );
    final id = plugin.scheduled.single;
    expect(plugin.pending, contains(id));
    expect((h.store.state['planOwned'] as Map)['$id'], isNotNull);
    // The legacy post-effect index is absent, as it would be after process
    // death before its write. The canonical prewrite must still recover it.
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('lumen.reminders.plan_ids.v1');
    plugin.loseAcknowledgement = false;
    final cold = ReminderService(
      plugin: plugin,
      platform: h.platform,
      foreground: h.foreground,
      store: h.store,
      clock: () => h.now,
    );
    addTearDown(cold.dispose);
    await cold.syncPlans(tasks: [], schedules: []);
    expect(plugin.cancelled, contains(id));
    expect(plugin.pending, isEmpty);
    expect(h.store.state['planOwned'] as Map, isEmpty);
  });

  test('unchanged due one-shot plan is not cancelled merely by a later reconciliation', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final plugin = PlanNotifications();
    final service = ReminderService(
      plugin: plugin,
      platform: h.platform,
      foreground: h.foreground,
      store: h.store,
      clock: () => h.now,
    );
    addTearDown(service.dispose);
    final task = FocusTask(
      id: 'due-plan',
      title: 'Wait for inexact OS',
      createdAt: h.now,
      reminderAt: h.now.add(const Duration(minutes: 1)),
    );
    await service.syncPlans(tasks: [task], schedules: []);
    final id = plugin.scheduled.single;
    h.now = task.reminderAt!.add(const Duration(seconds: 1));
    await service.syncPlans(tasks: [task], schedules: []);
    expect(plugin.cancelled, isNot(contains(id)));
    expect(plugin.scheduled, hasLength(1));
    expect(plugin.pending, contains(id));
  });

  test('thousands of past unknown completions do not cause per-history journal reloads on start', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    await h.service.initialize();
    final entries = h.store.state['sessions'] as Map<String, dynamic>;
    final next = h.store.state['nextNotificationId'] as int;
    for (var index = 0; index < 2000; index++) {
      entries['past-$index'] = <String, dynamic>{
        'sessionId': 'past-$index',
        'notificationId': next + index,
        'controlRevision': 1,
        'deadline': h.now
            .subtract(const Duration(days: 2))
            .millisecondsSinceEpoch,
        'phase': TimerPhase.focus.name,
        'status': 'completed',
        'allowPause': false,
        'osState': 'unknown',
        'foregroundClaimed': false,
      };
    }
    h.store.state['nextNotificationId'] = next + 2000;
    final before = h.store.transactions;
    await h.start('current-after-history');
    expect(h.platform.requests, hasLength(1));
    expect(h.platform.requests.single.sessionId, 'current-after-history');
    expect(
      h.store.transactions - before,
      lessThan(20),
      reason: 'One linear decode filters history; only active/actionable rows reload.',
    );
    expect(
      entries.length,
      2000,
      reason: 'Old local reference remains intact; history is not falsified as delivered.',
    );
    expect((h.store.state['sessions'] as Map), hasLength(2001));
  });
}
