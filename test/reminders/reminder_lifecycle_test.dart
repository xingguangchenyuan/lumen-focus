import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/core/foreground_timer.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/models.dart';

class MemoryReminderStore implements ReminderStateStore {
  Map<String, dynamic> state = {};
  Future<void> _tail = Future<void>.value();
  bool failNextCommit = false;
  int transactions = 0;

  @override
  Future<T> transaction<T>(T Function(Map<String, dynamic>) change) {
    transactions++;
    final result = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        final copy = jsonDecode(jsonEncode(state)) as Map<String, dynamic>;
        final value = change(copy);
        if (jsonEncode(copy) != jsonEncode(state) && failNextCommit) {
          failNextCommit = false;
          throw StateError('injected durable commit failure');
        }
        state = copy;
        result.complete(value);
      } on Object catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  Map<String, dynamic> record(String id) =>
      (state['sessions'] as Map<String, dynamic>)[id] as Map<String, dynamic>;
}

class FakeTimerPlatform implements TimerNotificationPlatform {
  @override
  bool supported = true;
  ReminderPermissions current = const ReminderPermissions(
    notifications: true,
    exactAlarms: false,
  );
  int initializationAttempts = 0;
  int permissionReads = 0;
  int failInitialization = 0;
  int failScheduling = 0;
  int failCancellation = 0;
  int failPermissions = 0;
  int settingsOpened = 0;
  final Set<int> cancellationFailures = {};
  VoidCallback? onPermissionRead;
  bool scheduleAccepted = true;
  bool acceptThenThrow = false;
  final requests = <TimerNotificationRequest>[];
  final scheduled = <int, TimerNotificationRequest>{};
  final cancelled = <int>[];
  void Function(ReminderIntent)? onIntent;

  @override
  Future<ReminderIntent?> initialize(
    void Function(ReminderIntent) callback,
  ) async {
    initializationAttempts++;
    if (failInitialization > 0) {
      failInitialization--;
      throw StateError('injected initialization failure');
    }
    onIntent = callback;
    return null;
  }

  @override
  Future<ReminderPermissions> permissions() async {
    permissionReads++;
    onPermissionRead?.call();
    if (failPermissions > 0) {
      failPermissions--;
      throw StateError('injected permission IPC failure');
    }
    return current;
  }

  @override
  Future<ReminderPermissions> requestPermissions() => permissions();
  @override
  Future<ReminderPermissions> requestExactAlarms() => permissions();
  @override
  Future<void> openSettings() async {
    settingsOpened++;
  }

  @override
  Future<bool> scheduleTimer(TimerNotificationRequest request) async {
    requests.add(request);
    if (failScheduling > 0) {
      failScheduling--;
      if (acceptThenThrow) scheduled[request.id] = request;
      throw StateError('injected schedule result loss');
    }
    if (scheduleAccepted) scheduled[request.id] = request;
    return scheduleAccepted;
  }

  @override
  Future<void> cancelTimer(int id) async {
    cancelled.add(id);
    if (cancellationFailures.contains(id)) {
      throw StateError('persistent cancellation failure for $id');
    }
    if (failCancellation > 0) {
      failCancellation--;
      throw StateError('injected cancellation failure');
    }
    scheduled.remove(id);
  }
}

class FakeForeground implements ForegroundTimerPort {
  ValueChanged<ForegroundTimerAction>? handler;
  ForegroundTimerAction? pending;
  final snapshots = <Map<String, dynamic>>[];

  @override
  void setActionHandler(ValueChanged<ForegroundTimerAction> value) =>
      handler = value;
  @override
  Future<ForegroundTimerAction?> initialize() async {
    final value = pending;
    pending = null;
    return value;
  }

  void emit(ForegroundTimerAction action) => handler?.call(action);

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
    snapshots.add({
      'endAt': endAt,
      'remaining': remaining,
      'active': active,
      'paused': paused,
      'allowPause': allowPause,
      'phase': phase,
      'sessionId': sessionId,
      'revision': revision,
      'sourceRevision': sourceRevision,
      'deadline': actionDeadline,
    });
  }

  @override
  void dispose() {}
}

class ReminderHarness {
  DateTime now = DateTime(2026, 11, 20, 10);
  final store = MemoryReminderStore();
  final platform = FakeTimerPlatform();
  final foreground = FakeForeground();
  final services = <ReminderService>[];
  late ReminderService service = makeService();

  ReminderService makeService({FakeForeground? foregroundPort}) {
    final value = ReminderService(
      platform: platform,
      foreground: foregroundPort ?? foreground,
      store: store,
      clock: () => now,
    );
    services.add(value);
    return value;
  }

  Future<DateTime> start(
    String id, {
    TimerPhase phase = TimerPhase.focus,
  }) async {
    final deadline = now.add(const Duration(minutes: 1));
    await service.syncTimer(
      sessionId: id,
      revision: 1,
      originalDeadline: deadline,
      endAt: deadline,
      phase: phase,
      remaining: const Duration(minutes: 1),
      active: true,
      paused: false,
      reason: TimerReminderReason.start,
    );
    return deadline;
  }

  Future<void> complete(
    String id,
    DateTime deadline, {
    TimerPhase phase = TimerPhase.focus,
  }) => service.syncTimer(
    sessionId: id,
    originalDeadline: deadline,
    endAt: null,
    phase: phase,
    remaining: Duration.zero,
    active: false,
    paused: false,
    reason: TimerReminderReason.complete,
    completion: TimerReminderCompletion(
      sessionId: id,
      deadline: deadline,
      phase: phase,
    ),
  );

  void dispose() {
    for (final item in services) {
      item.dispose();
    }
  }
}

class LegacyRecordingNotifications implements FlutterLocalNotificationsPlugin {
  final cancelled = <int>[];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<void> cancel({required int id, String? tag}) async =>
      cancelled.add(id);
}

class LegacyInitializedReminders extends ReminderService {
  LegacyInitializedReminders(FlutterLocalNotificationsPlugin plugin)
    : super(plugin: plugin);
  @override
  Future<void> initialize() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'R5 legacy cold inactive never cancels the unidentified v1 deadline',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final plugin = LegacyRecordingNotifications();
      final service = LegacyInitializedReminders(plugin);
      addTearDown(service.dispose);
      await service.syncTimer(
        endAt: null,
        phase: TimerPhase.focus,
        remaining: Duration.zero,
        active: false,
        paused: false,
      );
      expect(plugin.cancelled, isNot(contains(legacyTimerNotificationId)));
      expect(plugin.cancelled, isEmpty);
    },
  );

  test('warm completion leaves exact or inexact OS authority intact', () async {
    for (final exact in [false, true]) {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      h.platform.current = ReminderPermissions(
        notifications: true,
        exactAlarms: exact,
      );
      final deadline = await h.start('focus-$exact');
      final id = h.store.record('focus-$exact')['notificationId'];
      h.now = deadline.add(const Duration(seconds: 5));
      await h.complete('focus-$exact', deadline);
      expect(h.platform.cancelled, isEmpty);
      expect(h.platform.scheduled[id]?.deadline, deadline);
      expect(h.store.record('focus-$exact')['osState'], 'scheduled');
      expect(
        await h.service.claimForegroundCompletion(
          sessionId: 'focus-$exact',
          deadline: deadline,
          phase: TimerPhase.focus,
        ),
        isFalse,
      );
    }
  });

  test('cold overdue reconciliation preserves the persisted per-session OS identity', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('cold');
    final id = h.store.record('cold')['notificationId'];
    h.service = h.makeService();
    h.now = deadline.add(const Duration(minutes: 1));
    await h.complete('cold', deadline);
    expect(h.store.record('cold')['notificationId'], id);
    expect(h.platform.scheduled.containsKey(id), isTrue);
    expect(h.platform.cancelled, isEmpty);
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'cold',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
  });

  test('automatic next phase allocates another durable ID without replacing overdue cue', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('focus-a');
    final firstId = h.store.record('focus-a')['notificationId'];
    h.now = deadline.add(const Duration(seconds: 2));
    final breakDeadline = h.now.add(const Duration(minutes: 5));
    await h.service.syncTimer(
      sessionId: 'break-b',
      originalDeadline: breakDeadline,
      endAt: breakDeadline,
      phase: TimerPhase.shortBreak,
      remaining: const Duration(minutes: 5),
      active: true,
      paused: false,
      reason: TimerReminderReason.start,
      completion: TimerReminderCompletion(
        sessionId: 'focus-a',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
    );
    final secondId = h.store.record('break-b')['notificationId'];
    expect(secondId, isNot(firstId));
    expect(h.platform.scheduled.keys, containsAll([firstId, secondId]));
    expect(h.platform.scheduled[firstId]?.deadline, deadline);
    expect(h.platform.cancelled, isEmpty);
    expect(h.foreground.snapshots.last['sessionId'], 'break-b');
    h.service = h.makeService();
    await h.service.refreshPermissions();
    expect(h.store.record('break-b')['notificationId'], secondId);
    expect(h.platform.scheduled.containsKey(firstId), isTrue);
  });

  test('pause cancels only its future alarm and resume reuses its identity with a new control generation', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('pause');
    final before = Map<String, dynamic>.of(h.store.record('pause'));
    h.now = h.now.add(const Duration(seconds: 20));
    await h.service.syncTimer(
      sessionId: 'pause',
      originalDeadline: deadline,
      endAt: null,
      phase: TimerPhase.focus,
      remaining: const Duration(seconds: 40),
      active: true,
      paused: true,
      reason: TimerReminderReason.pause,
    );
    expect(h.platform.cancelled, [before['notificationId']]);
    expect(h.store.record('pause')['osState'], 'cancelled');
    final newDeadline = h.now.add(const Duration(minutes: 2));
    await h.service.syncTimer(
      sessionId: 'pause',
      originalDeadline: newDeadline,
      endAt: newDeadline,
      phase: TimerPhase.focus,
      remaining: const Duration(minutes: 2),
      active: true,
      paused: false,
      reason: TimerReminderReason.resume,
    );
    expect(h.store.record('pause')['notificationId'], before['notificationId']);
    expect(
      h.store.record('pause')['controlRevision'],
      greaterThan(before['controlRevision'] as int),
    );
    final old = ReminderIntent(
      kind: ReminderIntentKind.pause,
      sessionId: 'pause',
      revision: before['controlRevision'] as int,
      deadline: deadline,
    );
    expect(
      await h.service.canHandleTimerIntent(old, currentSessionId: 'pause'),
      isFalse,
    );
    final fresh = h.foreground.snapshots.last;
    expect(
      await h.service.canHandleTimerIntent(
        ReminderIntent(
          kind: ReminderIntentKind.pause,
          sessionId: 'pause',
          revision: fresh['revision'] as int,
          deadline: newDeadline,
        ),
        currentSessionId: 'pause',
      ),
      isTrue,
    );
  });

  test(
    'abandon and reset cancel future cues but retain a previous due cue',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      final oldDeadline = await h.start('old');
      final oldId = h.store.record('old')['notificationId'];
      h.now = oldDeadline.add(const Duration(seconds: 1));
      await h.complete('old', oldDeadline);
      final future = await h.start('abandon');
      final abandonedId = h.store.record('abandon')['notificationId'];
      await h.service.syncTimer(
        sessionId: 'abandon',
        originalDeadline: future,
        endAt: null,
        phase: TimerPhase.focus,
        remaining: Duration.zero,
        active: false,
        paused: false,
        reason: TimerReminderReason.abandon,
      );
      expect(h.platform.cancelled, contains(abandonedId));
      await h.start('reset');
      final resetId = h.store.record('reset')['notificationId'];
      await h.service.syncTimer(
        endAt: null,
        phase: TimerPhase.focus,
        remaining: Duration.zero,
        active: false,
        paused: false,
        reason: TimerReminderReason.reset,
      );
      expect(h.platform.cancelled, contains(resetId));
      expect(h.platform.cancelled, isNot(contains(oldId)));
      expect(h.platform.scheduled.containsKey(oldId), isTrue);
    },
  );

  test('permission reads and system settings remain available when notification initialization fails', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    h.platform.failInitialization = 1;

    final permissions = await h.service.permissions();
    expect(permissions.notifications, isTrue);
    expect(permissions.exactAlarms, isFalse);
    expect(h.platform.initializationAttempts, 0);

    await h.service.openSettings();
    expect(h.platform.settingsOpened, 1);
    expect(h.platform.initializationAttempts, 0);
  });

  test(
    'permission request returns OS state if reminder initialization fails',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      h.platform.failInitialization = 1;

      final permissions = await h.service.requestPermissions();
      expect(permissions.notifications, isTrue);
      expect(h.platform.initializationAttempts, 1);
      expect(h.platform.permissionReads, greaterThan(0));
    },
  );

  test('same endAt is resynchronized after exact permission flips', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('permissions');
    final id = h.store.record('permissions')['notificationId'];
    final reads = h.platform.permissionReads;
    h.platform.current = const ReminderPermissions(
      notifications: true,
      exactAlarms: true,
    );
    await h.service.refreshPermissions();
    expect(h.platform.requests.last.exact, isTrue);
    expect(h.platform.requests.last.id, id);
    expect(h.platform.requests.last.deadline, deadline);
    h.platform.current = const ReminderPermissions(
      notifications: true,
      exactAlarms: false,
    );
    await h.service.refreshPermissions();
    expect(h.platform.requests.last.exact, isFalse);
    expect(h.platform.requests, hasLength(3));
    expect(h.platform.permissionReads, greaterThan(reads));
  });

  test('denial before deadline cancels known future OS owner; grant reschedules same ID', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('grant');
    final id = h.store.record('grant')['notificationId'];
    h.platform.current = const ReminderPermissions(
      notifications: false,
      exactAlarms: false,
    );
    await h.service.refreshPermissions();
    expect(h.platform.cancelled, [id]);
    expect(h.store.record('grant')['osState'], 'cancelled');
    h.platform.current = const ReminderPermissions(
      notifications: true,
      exactAlarms: false,
    );
    await h.service.refreshPermissions();
    expect(h.platform.scheduled[id]?.deadline, deadline);
    expect(h.store.record('grant')['osState'], 'scheduled');
  });

  test('revoked permission after deadline is not delivery proof or fallback authority', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = await h.start('revoke-due');
    h.now = deadline.add(const Duration(seconds: 1));
    h.platform.current = const ReminderPermissions(
      notifications: false,
      exactAlarms: false,
    );
    await h.service.refreshPermissions();
    await h.complete('revoke-due', deadline);
    expect(h.platform.cancelled, isEmpty);
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'revoke-due',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
  });

  test(
    'permission true is not ownership when port explicitly did not schedule',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      h.platform.scheduleAccepted = false;
      final deadline = await h.start('not-scheduled');
      expect(h.store.record('not-scheduled')['osState'], 'none');
      h.now = deadline;
      await h.complete('not-scheduled', deadline);
      expect(
        await h.service.claimForegroundCompletion(
          sessionId: 'not-scheduled',
          deadline: deadline,
          phase: TimerPhase.focus,
        ),
        isTrue,
      );
      expect(
        await h.service.claimForegroundCompletion(
          sessionId: 'not-scheduled',
          deadline: deadline,
          phase: TimerPhase.focus,
        ),
        isFalse,
      );
    },
  );

  test('denied OS completion can be durably claimed once across cold services and concurrent callers', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    h.platform.current = const ReminderPermissions(
      notifications: false,
      exactAlarms: false,
    );
    final deadline = await h.start('fallback');
    expect(h.platform.requests, isEmpty);
    h.now = deadline.add(const Duration(seconds: 3));
    final second = h.makeService();
    final results = await Future.wait([
      h.service.claimForegroundCompletion(
        sessionId: 'fallback',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      second.claimForegroundCompletion(
        sessionId: 'fallback',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
    ]);
    expect(results.where((value) => value), hasLength(1));
    h.service = h.makeService();
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'fallback',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
    expect(h.store.record('fallback')['foregroundClaimed'], isTrue);
  });

  test('failed durable claim does not consume the completion event', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    h.platform.current = const ReminderPermissions(notifications: false);
    final deadline = await h.start('claim-failure');
    h.now = deadline;
    h.store.failNextCommit = true;
    await expectLater(
      h.service.claimForegroundCompletion(
        sessionId: 'claim-failure',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      throwsStateError,
    );
    expect(h.store.record('claim-failure')['foregroundClaimed'], isFalse);
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'claim-failure',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isTrue,
    );
  });

  test(
    'initialization failure is retryable and never invents a scheduled owner',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      h.platform.failInitialization = 1;
      await expectLater(h.service.initialize(), throwsStateError);
      expect(h.platform.requests, isEmpty);
      await h.service.initialize();
      expect(h.platform.initializationAttempts, 2);
      await h.start('after-init');
      expect(h.store.record('after-init')['osState'], 'scheduled');
    },
  );

  test('schedule exception records uncertainty, retries same ID, and never falsely marks delivered', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    h.platform.failScheduling = 1;
    h.platform.acceptThenThrow = true;
    final deadline = h.now.add(const Duration(minutes: 1));
    await expectLater(h.start('uncertain'), throwsStateError);
    final id = h.store.record('uncertain')['notificationId'];
    expect(h.store.record('uncertain')['osState'], 'uncertain');
    expect(h.platform.scheduled.containsKey(id), isTrue);
    await h.service.syncTimer(
      sessionId: 'uncertain',
      originalDeadline: deadline,
      endAt: deadline,
      phase: TimerPhase.focus,
      remaining: const Duration(minutes: 1),
      active: true,
      paused: false,
    );
    expect(h.platform.requests.map((request) => request.id).toSet(), {id});
    expect(h.store.record('uncertain')['osState'], 'scheduled');
    h.now = deadline;
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'uncertain',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
  });

  test('untracked overdue restoration remains unknown rather than inventing a fallback', () async {
    final h = ReminderHarness();
    addTearDown(h.dispose);
    final deadline = h.now.subtract(const Duration(minutes: 1));
    await h.complete('pre-v2-unknown', deadline);
    expect(h.store.record('pre-v2-unknown')['osState'], 'unknown');
    expect(h.platform.cancelled, isEmpty);
    expect(h.platform.requests, isEmpty);
    expect(
      await h.service.claimForegroundCompletion(
        sessionId: 'pre-v2-unknown',
        deadline: deadline,
        phase: TimerPhase.focus,
      ),
      isFalse,
    );
  });

  test(
    'failure to allocate durable identity prevents any OS side effect',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      await h.service.initialize();
      h.store.failNextCommit = true;
      await expectLater(h.start('commit-failure'), throwsStateError);
      expect(h.platform.requests, isEmpty);
      expect((h.store.state['sessions'] as Map), isEmpty);
      await h.start('commit-failure');
      expect(h.platform.requests, hasLength(1));
    },
  );

  test(
    'old FGS actions and bare v1 actions cannot control another session',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      final deadline = await h.start('old-action');
      final snapshot = h.foreground.snapshots.last;
      final firstIntent = h.service.intents.first;
      h.foreground.emit(
        ForegroundTimerAction(
          action: 'pause',
          sessionId: 'old-action',
          revision: snapshot['revision'] as int,
          deadline: deadline,
        ),
      );
      final intent = await firstIntent;
      expect(
        await h.service.canHandleTimerIntent(
          intent,
          currentSessionId: 'old-action',
        ),
        isTrue,
      );
      await h.start('new-action');
      expect(
        await h.service.canHandleTimerIntent(
          intent,
          currentSessionId: 'new-action',
        ),
        isFalse,
      );
      expect(
        await h.service.canHandleTimerIntent(
          intent,
          currentSessionId: 'old-action',
        ),
        isFalse,
      );
      expect(
        await h.service.canHandleTimerIntent(
          const ReminderIntent(kind: ReminderIntentKind.pause),
          currentSessionId: 'new-action',
        ),
        isFalse,
      );
      expect(ForegroundTimerAction.decode('pause'), isNull);
      expect(
        ForegroundTimerAction.decode(jsonEncode({'action': 'pause'})),
        isNull,
      );
    },
  );

  test(
    'only a genuine OS response changes scheduled ownership to responded',
    () async {
      final h = ReminderHarness();
      addTearDown(h.dispose);
      final deadline = await h.start('response');
      final request = h.platform.requests.single;
      h.now = deadline;
      await h.complete('response', deadline);
      final observed = h.service.intents.first;
      h.platform.onIntent!(
        ReminderIntent(
          kind: ReminderIntentKind.expired,
          sessionId: 'response',
          revision: request.revision,
          deadline: deadline,
          notificationId: request.id,
          origin: ReminderIntentOrigin.notificationResponse,
        ),
      );
      await observed;
      expect(h.store.record('response')['osState'], 'responded');
      expect(
        await h.service.claimForegroundCompletion(
          sessionId: 'response',
          deadline: deadline,
          phase: TimerPhase.focus,
        ),
        isFalse,
      );
    },
  );
}
