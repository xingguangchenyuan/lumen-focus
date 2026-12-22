import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/core/foreground_timer.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_timer_guard/lumen_timer_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.UTC);
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'a failed old cancellation cannot block the next phase effects',
    () async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      final oldDeadline = fixture.now.add(const Duration(minutes: 2));
      await fixture.start('old-focus', oldDeadline);
      final oldId = fixture.os.pending.values.single.id;
      fixture.os.rejectCancellation.add(oldId);

      await _allowPlatformFailure(
        fixture.service.syncTimer(
          endAt: null,
          originalDeadline: oldDeadline,
          phase: TimerPhase.focus,
          remaining: Duration.zero,
          active: false,
          paused: false,
          sessionId: 'old-focus',
          reason: TimerReminderReason.abandon,
        ),
      );
      final nextDeadline = fixture.now.add(const Duration(minutes: 3));
      await _allowPlatformFailure(
        fixture.start('next-break', nextDeadline, phase: TimerPhase.shortBreak),
      );

      expect(fixture.os.cancellationAttempts, contains(oldId));
      final next = fixture.os.pending.values.singleWhere(
        (request) => request.sessionId == 'next-break',
      );
      expect(next.deadline.isAtSameMomentAs(nextDeadline), isTrue);
      expect(next.id, isNot(oldId));
      expect(fixture.foreground.activeSession, 'next-break');
    },
  );

  for (final reason in [
    TimerReminderReason.pause,
    TimerReminderReason.abandon,
    TimerReminderReason.reset,
  ]) {
    test(
      '$reason committed before a deadline cancels after an IPC delay',
      () async {
        final fixture = _Fixture();
        addTearDown(fixture.dispose);
        final deadline = fixture.now.add(const Duration(seconds: 20));
        await fixture.start('pre-deadline-stop', deadline);
        final notificationId = fixture.os.pending.values.single.id;
        fixture.now = deadline.subtract(const Duration(milliseconds: 1));
        final permissionReadStarted = Completer<void>();
        final permissionReadReturns = Completer<ReminderPermissions>();
        fixture.os.permissionRead = () {
          fixture.os.permissionRead = null;
          permissionReadStarted.complete();
          return permissionReadReturns.future;
        };
        final paused = reason == TimerReminderReason.pause;
        final stopping = fixture.service.syncTimer(
          endAt: null,
          originalDeadline: deadline,
          phase: TimerPhase.focus,
          remaining: const Duration(milliseconds: 1),
          active: paused,
          paused: paused,
          sessionId: 'pre-deadline-stop',
          reason: reason,
          transitionAt: fixture.now,
        );
        await Future.any<void>([permissionReadStarted.future, stopping]);
        fixture.now = deadline.add(const Duration(milliseconds: 1));
        permissionReadReturns.complete(fixture.os.permissionBits);
        await stopping;

        expect(fixture.os.cancellationAttempts, contains(notificationId));
        expect(fixture.os.pending.containsKey(notificationId), isFalse);
      },
    );
  }

  test(
    'cold future reconcile and overdue next phase use durable separate IDs',
    () async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      final deadline = fixture.now.add(const Duration(minutes: 1));
      await fixture.start('focus', deadline);
      final firstId = fixture.os.pending.values.single.id;
      expect(fixture.os.pending[firstId]!.exact, isFalse);

      final cold = fixture.newService();
      await fixture.start('focus', deadline, target: cold);
      expect(fixture.os.pending.keys, [firstId]);
      fixture.now = deadline.add(const Duration(seconds: 10));
      final breakDeadline = fixture.now.add(const Duration(minutes: 3));
      await cold.syncTimer(
        endAt: breakDeadline,
        originalDeadline: breakDeadline,
        phase: TimerPhase.shortBreak,
        remaining: breakDeadline.difference(fixture.now),
        active: true,
        paused: false,
        sessionId: 'break',
        reason: TimerReminderReason.start,
        completion: TimerReminderCompletion(
          sessionId: 'focus',
          deadline: deadline,
          phase: TimerPhase.focus,
        ),
      );
      expect(fixture.os.pending[firstId]!.sessionId, 'focus');
      expect(
        fixture.os.pending.values.map((request) => request.sessionId).toSet(),
        {'focus', 'break'},
      );
      expect(fixture.os.cancellationAttempts, isNot(contains(firstId)));
      expect(
        await cold.claimForegroundCompletion(
          sessionId: 'focus',
          deadline: deadline,
          phase: TimerPhase.focus,
        ),
        isFalse,
      );
    },
  );

  test(
    'cold startup reasserts a future exact alarm under its original ID',
    () async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      fixture.os.permissionBits = const ReminderPermissions(
        notifications: true,
        exactAlarms: true,
      );
      final deadline = fixture.now.add(const Duration(minutes: 1));
      await fixture.start('exact', deadline);
      final firstId = fixture.os.pending.values.single.id;
      // Model a revoke/kill/regrant cycle before the next controller observes
      // permissions. Android may erase the alarm while preferences survive.
      fixture.os.pending.clear();
      fixture.now = fixture.now.add(const Duration(seconds: 20));
      final cold = fixture.newService();
      await fixture.start('exact', deadline, target: cold);

      expect(fixture.os.pending.keys, [firstId]);
      expect(
        fixture.os.pending[firstId]!.deadline.isAtSameMomentAs(deadline),
        isTrue,
      );
      expect(fixture.os.pending[firstId]!.exact, isTrue);
    },
  );

  test('declined rescheduling retains a predecessor alarm owner', () async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    final deadline = fixture.now.add(const Duration(minutes: 1));
    await fixture.start('existing-owner', deadline);
    final original = fixture.os.pending.values.single;
    fixture.os.declineNextSchedule = true;
    fixture.os.permissionBits = const ReminderPermissions(
      notifications: true,
      exactAlarms: true,
    );
    await _allowPlatformFailure(
      fixture.service.refreshPermissions().then((_) {}),
    );
    expect(fixture.os.declineNextSchedule, isFalse);
    fixture.now = deadline;
    expect(fixture.os.pending[original.id], same(original));
    expect(
      await fixture.service.claimForegroundCompletion(
        sessionId: 'existing-owner',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
  });

  test(
    'actual foreground wire payload can pause a sub-millisecond deadline',
    () async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      fixture.now = fixture.now.add(const Duration(microseconds: 671));
      final controller = await fixture.newController();
      addTearDown(controller.dispose);
      final timer = controller.read(timerProvider.notifier);
      await timer.reconcile();
      expect(await timer.toggle(), isTrue);
      final current = controller.read(timerProvider);
      final intent = await fixture.foreground.intent(fixture.service, 'pause');
      expect(current.endAt!.microsecondsSinceEpoch % 1000, 671);
      expect(intent.deadline!.microsecondsSinceEpoch % 1000, 0);
      expect(intent.sourceRevision, current.controlGeneration);

      expect(
        await timer.toggleForSession(
          intent.sessionId!,
          pause: true,
          expectedControlGeneration: intent.sourceRevision,
          expectedDeadline: intent.deadline,
          guard: () => fixture.service.canHandleTimerIntent(
            intent,
            currentSessionId: current.sessionId,
          ),
        ),
        isTrue,
      );
      expect(controller.read(timerProvider).status, TimerStatus.paused);
    },
  );

  test(
    'two permission IPC failures cannot validate an older pause after resume',
    () async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      fixture.now = fixture.now.add(const Duration(microseconds: 671));
      final controller = await fixture.newController();
      addTearDown(controller.dispose);
      final timer = controller.read(timerProvider.notifier);
      await timer.reconcile();
      expect(await timer.toggle(), isTrue);
      final original = controller.read(timerProvider);
      final stale = await fixture.foreground.intent(fixture.service, 'pause');

      fixture.now = fixture.now.add(const Duration(seconds: 7));
      fixture.os.failPermissionReads = 2;
      expect(await timer.toggle(), isTrue);
      expect(controller.read(timerProvider).status, TimerStatus.paused);
      expect(await timer.toggle(), isTrue);
      final resumed = controller.read(timerProvider);
      expect(fixture.os.failedPermissionReads, 2);
      expect(resumed.sessionId, original.sessionId);
      expect(resumed.endAt, original.endAt);
      expect(
        resumed.controlGeneration,
        greaterThan(original.controlGeneration),
      );

      var staleLedgerGuardConsulted = false;
      expect(
        await timer.toggleForSession(
          stale.sessionId!,
          pause: true,
          expectedControlGeneration: stale.sourceRevision,
          expectedDeadline: stale.deadline,
          guard: () async {
            staleLedgerGuardConsulted = true;
            return true;
          },
        ),
        isFalse,
      );
      expect(staleLedgerGuardConsulted, isFalse);
      expect(controller.read(timerProvider).status, TimerStatus.running);
    },
  );

  test(
    'formerly colliding plans remain distinct under the 60-plan cap',
    () async {
      final platform = _AlarmPlatform();
      final plugin = _PlanPlugin();
      final now = DateTime.utc(2026, 11, 20, 10);
      final tasks = [
        for (var index = 0; index < 64; index++)
          FocusTask(
            id: index == 0
                ? 'fixture-task-1'
                : index == 1
                ? 'fixture-task-250'
                : 'other-$index',
            title: 'Task $index',
            createdAt: now,
            reminderAt: now.add(Duration(minutes: index + 1)),
          ),
      ];
      ReminderService makeService() => ReminderService(
        plugin: plugin,
        platform: platform,
        foreground: _ForegroundRecorder(),
        clock: () => now,
      );
      final first = makeService();
      addTearDown(first.dispose);
      await first.syncPlans(tasks: tasks, schedules: const []);
      expect(plugin.pending, hasLength(60));
      expect(plugin.pending.values, containsAll(['Task 0', 'Task 1']));
      final firstIds = Map<int, String>.of(plugin.pending);

      final cold = makeService();
      addTearDown(cold.dispose);
      await cold.syncPlans(tasks: tasks.reversed.toList(), schedules: const []);
      expect(plugin.pending, firstIds);
    },
  );

  test(
    'a worker stop holds its lease until the next phase can publish',
    () async {
      final guard = _QueuedGuard();
      final now = DateTime.utc(2026, 11, 20, 1);
      final oldDeadline = now.add(const Duration(minutes: 1));
      var durable = _countdown('focus', oldDeadline, 7);
      final next = _countdown(
        'break',
        oldDeadline.add(const Duration(minutes: 3)),
        8,
      );
      final enteredStop = Completer<void>();
      final continueStop = Completer<void>();
      final effects = <String>[];
      final engine = ForegroundCountdownEngine(
        guard: guard,
        clock: () => now,
        readSnapshot: () async => durable,
        render: (snapshot, _) async =>
            effects.add('render ${snapshot['sessionId']}'),
        stop: () async {
          enteredStop.complete();
          await continueStop.future;
          effects.add('stop focus');
        },
        onAction: (action) =>
            effects.add('${action.action} ${action.sessionId}'),
      );
      await engine.start(now);
      final oldTick = engine.tick(oldDeadline);
      await enteredStop.future.timeout(const Duration(seconds: 5));
      final publish = guard.run<void>(() async {
        durable = next;
        effects.add('publish break');
      });
      await Future<void>.delayed(Duration.zero);
      expect(durable['sessionId'], 'focus');
      continueStop.complete();
      await oldTick;
      await publish;
      await engine.receiveSnapshot(next);
      expect(effects, [
        'render focus',
        'expired focus',
        'stop focus',
        'publish break',
        'render break',
      ]);
    },
  );

  test(
    'an old queued expiry cannot stop an already published next phase',
    () async {
      final guard = _QueuedGuard();
      final now = DateTime.utc(2026, 11, 20, 1);
      final oldDeadline = now.add(const Duration(minutes: 1));
      var durable = _countdown('focus', oldDeadline, 7);
      final next = _countdown(
        'break',
        oldDeadline.add(const Duration(minutes: 3)),
        8,
      );
      final enteredPublish = Completer<void>();
      final completePublish = Completer<void>();
      final effects = <String>[];
      final engine = ForegroundCountdownEngine(
        guard: guard,
        clock: () => now,
        readSnapshot: () async => durable,
        render: (snapshot, _) async =>
            effects.add('render ${snapshot['sessionId']}'),
        stop: () async => effects.add('stop'),
        onAction: (action) =>
            effects.add('${action.action} ${action.sessionId}'),
      );
      await engine.start(now);
      final publication = guard.run<void>(() async {
        enteredPublish.complete();
        await completePublish.future;
        durable = next;
      });
      await enteredPublish.future.timeout(const Duration(seconds: 5));
      final oldTick = engine.tick(oldDeadline);
      completePublish.complete();
      await publication;
      await oldTick;
      await engine.receiveSnapshot(next);
      expect(effects, ['render focus', 'render break']);
    },
  );

  test(
    'foreground completion claim persists across coordinator instances',
    () async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      fixture.os.permissionBits = const ReminderPermissions(
        notifications: false,
      );
      final deadline = fixture.now.add(const Duration(minutes: 1));
      await fixture.start('foreground-only', deadline);
      fixture.now = deadline;

      Future<bool> claim(ReminderService service) =>
          service.claimForegroundCompletion(
            sessionId: 'foreground-only',
            deadline: deadline,
            phase: TimerPhase.focus,
          );

      final firstAndSecond = await Future.wait([
        claim(fixture.service),
        claim(fixture.newService()),
      ]);
      expect(firstAndSecond.where((claimed) => claimed), hasLength(1));
      expect(await claim(fixture.newService()), isFalse);
      expect(fixture.os.pending, isEmpty);
    },
  );
}

Map<String, dynamic> _countdown(
  String sessionId,
  DateTime deadline,
  int generation,
) => {
  'active': true,
  'paused': false,
  'allowPause': true,
  'sessionId': sessionId,
  'revision': generation,
  'sourceRevision': generation,
  'deadline': deadline.millisecondsSinceEpoch,
  'endAt': deadline.millisecondsSinceEpoch,
};

class _QueuedGuard implements AtomicTimerGuard {
  Future<void> _tail = Future<void>.value();

  @override
  Future<T> run<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}

Future<void> _allowPlatformFailure(Future<void> operation) async {
  try {
    await operation;
  } on Object {
    // A signaled platform failure is compatible with the test. The important
    // assertion is that the other session still gets both independent effects.
  }
}

class _Fixture {
  final os = _AlarmPlatform();
  final foreground = _ForegroundRecorder();
  final services = <ReminderService>[];
  DateTime now = DateTime.utc(2026, 11, 20, 1);
  late final ReminderService service = newService();

  ReminderService newService() {
    final reminder = ReminderService(
      platform: os,
      foreground: foreground,
      // Exercise the production preferences transaction code, with its native
      // SharedPreferences platform replaced by the test binding.
      store: PreferencesReminderStateStore(),
      clock: () => now,
    );
    services.add(reminder);
    return reminder;
  }

  Future<void> start(
    String sessionId,
    DateTime deadline, {
    TimerPhase phase = TimerPhase.focus,
    ReminderService? target,
  }) => (target ?? service).syncTimer(
    endAt: deadline,
    originalDeadline: deadline,
    phase: phase,
    remaining: deadline.difference(now),
    active: true,
    paused: false,
    sessionId: sessionId,
    reason: TimerReminderReason.start,
  );

  Future<ProviderContainer> newController() async {
    final preferences = await SharedPreferences.getInstance();
    return ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        remindersProvider.overrideWithValue(service),
        timerClockProvider.overrideWithValue(() => now),
        timerConfigurationProvider.overrideWithValue(
          const TimerConfiguration(),
        ),
        timerSessionWriterProvider.overrideWithValue(
          CallbackTimerSessionWriter(
            onComplete: (_) async {},
            onReview: (_) async {},
          ),
        ),
      ],
    );
  }

  void dispose() {
    for (final reminder in services) {
      reminder.dispose();
    }
  }
}

class _AlarmPlatform implements TimerNotificationPlatform {
  ReminderPermissions permissionBits = const ReminderPermissions(
    notifications: true,
    exactAlarms: false,
  );
  Future<ReminderPermissions> Function()? permissionRead;
  int failPermissionReads = 0;
  int failedPermissionReads = 0;
  bool declineNextSchedule = false;
  final pending = <int, TimerNotificationRequest>{};
  final rejectCancellation = <int>{};
  final cancellationAttempts = <int>[];

  @override
  bool get supported => true;

  @override
  Future<ReminderIntent?> initialize(
    void Function(ReminderIntent) onIntent,
  ) async => null;

  @override
  Future<ReminderPermissions> permissions() async {
    if (failPermissionReads > 0) {
      failPermissionReads--;
      failedPermissionReads++;
      throw StateError('Permissions IPC unavailable');
    }
    return await permissionRead?.call() ?? permissionBits;
  }

  @override
  Future<ReminderPermissions> requestPermissions() => permissions();

  @override
  Future<ReminderPermissions> requestExactAlarms() => permissions();

  @override
  Future<void> openSettings() async {}

  @override
  Future<bool> scheduleTimer(TimerNotificationRequest request) async {
    if (declineNextSchedule) {
      declineNextSchedule = false;
      return false;
    }
    pending[request.id] = request;
    return true;
  }

  @override
  Future<void> cancelTimer(int id) async {
    cancellationAttempts.add(id);
    if (rejectCancellation.contains(id)) {
      throw StateError('OS cancellation unavailable for the older session');
    }
    pending.remove(id);
  }
}

class _PlanPlugin implements FlutterLocalNotificationsPlugin {
  final pending = <int, String>{};

  @override
  Future<void> cancel({required int id, String? tag}) async {
    pending.remove(id);
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    pending[id] = title!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ForegroundRecorder implements ForegroundTimerPort {
  String? activeSession;
  int _revision = 0;
  int? _sourceRevision;
  DateTime? _deadline;
  ValueChanged<ForegroundTimerAction>? _action;

  @override
  void setActionHandler(ValueChanged<ForegroundTimerAction> handler) {
    _action = handler;
  }

  Future<ReminderIntent> intent(ReminderService service, String action) async {
    final foregroundAction = ForegroundTimerAction(
      action: action,
      sessionId: activeSession!,
      revision: _revision,
      sourceRevision: _sourceRevision,
      deadline: _deadline,
    );
    final received = service.intents.first;
    _action!(ForegroundTimerAction.decode(foregroundAction.toJson())!);
    return received;
  }

  @override
  Future<ForegroundTimerAction?> initialize() async => null;

  @override
  Future<void> sync({
    required DateTime? endAt,
    required Duration remaining,
    required bool active,
    required bool paused,
    required bool allowPause,
    required String phase,
    required bool chinese,
    String? sessionId,
    String? taskTitle,
    int revision = 0,
    int? sourceRevision,
    DateTime? actionDeadline,
  }) async {
    activeSession = active ? sessionId : null;
    _revision = revision;
    _sourceRevision = sourceRevision;
    _deadline = actionDeadline ?? endAt;
  }

  @override
  void dispose() {}
}
