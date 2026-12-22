// Public injectable dependency names intentionally differ from private fields.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:lumen_timer_guard/lumen_timer_guard.dart';

import 'android_timer_display.dart';
import 'timer_limits.dart';

const foregroundTimerSnapshotKey = 'lumen.foreground.snapshot.v2';
const foregroundTimerActionKey = 'lumen.foreground.action.v2';

@immutable
class ForegroundTimerAction {
  const ForegroundTimerAction({
    required this.action,
    required this.sessionId,
    required this.revision,
    this.sourceRevision,
    this.deadline,
  });
  final String action, sessionId;
  final int revision;

  /// Timer journal controlGeneration, independent of UI/review revisions.
  final int? sourceRevision;
  final DateTime? deadline;

  Map<String, dynamic> toJson() => {
    'action': action,
    'sessionId': sessionId,
    'revision': revision,
    'sourceRevision': sourceRevision,
    'deadline': deadline?.millisecondsSinceEpoch,
  };

  static ForegroundTimerAction? decode(Object? data) {
    try {
      final value = data is String ? jsonDecode(data) : data;
      if (value is! Map ||
          value['sessionId'] is! String ||
          (value['sessionId'] as String).isEmpty ||
          value['revision'] is! int ||
          !const ['pause', 'resume', 'expired'].contains(value['action'])) {
        return null;
      }
      return ForegroundTimerAction(
        action: value['action'] as String,
        sessionId: value['sessionId'] as String,
        revision: value['revision'] as int,
        sourceRevision: value['sourceRevision'] as int?,
        deadline: value['deadline'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(value['deadline'] as int),
      );
    } on Object {
      return null;
    }
  }
}

abstract interface class ForegroundTimerPort {
  void setActionHandler(ValueChanged<ForegroundTimerAction> handler);
  Future<ForegroundTimerAction?> initialize();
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
  });
  void dispose();
}

/// Main and worker use the same native, cross-FlutterEngine lease. Persistence,
/// fresh snapshot reads, comparison and native start/update/stop stay under that
/// lease; a repeated Dart read is not used as a substitute for atomicity.
class ForegroundTimer implements ForegroundTimerPort {
  ForegroundTimer({
    required this.onAction,
    AtomicTimerGuard? guard,
    String Function()? displayMode,
  }) : _guard = guard,
       _displayMode = displayMode;
  final ValueChanged<ForegroundTimerAction> onAction;
  final AtomicTimerGuard? _guard;
  final String Function()? _displayMode;
  ValueChanged<ForegroundTimerAction>? _actionHandler;
  bool _initialized = false;
  Future<ForegroundTimerAction?>? _initializing;
  Future<void> _operations = Future<void>.value();

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  @override
  void setActionHandler(ValueChanged<ForegroundTimerAction> handler) =>
      _actionHandler = handler;

  @override
  Future<ForegroundTimerAction?> initialize() =>
      _initializing ??= _initializeInternal().onError<Object>((error, stack) {
        _initializing = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<ForegroundTimerAction?> _initializeInternal() async {
    if (!supported || _initialized) return null;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'lumen_countdown_v1',
        channelName: 'Active timer / 进行中的计时',
        channelDescription: 'Remaining time and timer controls / 剩余时间与计时操作',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(1000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: false,
        allowAutoRestart: true,
        stopWithTask: false,
      ),
    );
    FlutterForegroundTask.addTaskDataCallback(_receive);
    // initialize is called before sync takes its lease: no nested acquisition.
    final pending = await TimerServiceGuard.run<ForegroundTimerAction?>(
      () async {
        final value = await FlutterForegroundTask.getData<String>(
          key: foregroundTimerActionKey,
        );
        await FlutterForegroundTask.removeData(key: foregroundTimerActionKey);
        return ForegroundTimerAction.decode(value);
      },
      guard: _guard,
    );
    _initialized = true;
    return pending;
  }

  void _receive(Object data) {
    final action = ForegroundTimerAction.decode(data);
    if (action != null) (_actionHandler ?? onAction)(action);
    // Main's durable timer authority makes replay idempotent; do not erase a
    // newer pending action concurrently written by the worker.
  }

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
  }) {
    final next = _operations.then((_) async {
      if (!supported) return;
      await initialize();
      await TimerServiceGuard.run<void>(() async {
        final snapshot = <String, dynamic>{
          'sessionId': sessionId,
          'taskTitle': taskTitle,
          'revision': revision,
          'sourceRevision': sourceRevision,
          'deadline': (actionDeadline ?? endAt)?.millisecondsSinceEpoch,
          'endAt': endAt?.millisecondsSinceEpoch,
          'remainingMs': remaining.inMilliseconds,
          'active': active,
          'paused': paused,
          'allowPause': allowPause,
          'phase': phase,
          'chinese': chinese,
          'displayMode': _displayMode?.call() ?? 'off',
        };
        if (!await FlutterForegroundTask.saveData(
          key: foregroundTimerSnapshotKey,
          value: jsonEncode(snapshot),
        )) {
          throw StateError('Cannot persist the foreground timer');
        }
        // The widget has a separate app-private native snapshot. It never
        // reads flutter_foreground_task's internal preference namespace.
        await AndroidTimerDisplay.syncWidget(snapshot);
        final running = await FlutterForegroundTask.isRunningService;
        if (!active ||
            sessionId == null ||
            (!paused && (endAt == null || !endAt.isAfter(DateTime.now())))) {
          if (running) _check(await FlutterForegroundTask.stopService());
          return;
        }
        if (running) {
          FlutterForegroundTask.sendDataToTask(snapshot);
          _check(
            await FlutterForegroundTask.updateService(
              notificationTitle: _title(snapshot),
              notificationText: _text(snapshot, DateTime.now()),
              notificationButtons: _buttons(snapshot),
            ),
          );
          return;
        }
        _check(
          await FlutterForegroundTask.startService(
            serviceId: 0x4c554d02,
            serviceTypes: const [ForegroundServiceTypes.specialUse],
            notificationTitle: _title(snapshot),
            notificationText: _text(snapshot, DateTime.now()),
            notificationButtons: _buttons(snapshot),
            callback: foregroundTimerEntry,
          ),
        );
      }, guard: _guard);
    });
    _operations = next.catchError((Object _) {});
    return next;
  }

  @override
  void dispose() {
    if (_initialized) FlutterForegroundTask.removeTaskDataCallback(_receive);
  }

  static void _check(ServiceRequestResult value) {
    if (value is ServiceRequestFailure) throw value.error;
  }
}

String _snapshotIdentity(Map<String, dynamic> value) =>
    '${value['sessionId']}|${value['revision']}|${value['sourceRevision']}|${value['deadline']}';

bool _isOverlayMode(Object? mode) => mode == 'floating' || mode == 'capsule';

bool _canControl(
  Map<String, dynamic> snapshot,
  ForegroundTimerAction action,
  DateTime now,
) {
  if (snapshot['active'] != true ||
      _snapshotIdentity(snapshot) != _snapshotIdentity(action.toJson())) {
    return false;
  }
  if (action.action == 'resume') return snapshot['paused'] == true;
  if (action.action != 'pause' ||
      snapshot['paused'] == true ||
      snapshot['allowPause'] != true) {
    return false;
  }
  final endAt = snapshot['endAt'];
  return endAt is int && endAt > now.millisecondsSinceEpoch;
}

/// The real handler delegates to this engine. Tests inject an asynchronous fake
/// native lease and durable reader to reproduce an old A tick competing with B.
class ForegroundCountdownEngine {
  ForegroundCountdownEngine({
    required this.render,
    required this.onAction,
    Future<void> Function()? stop,
    Future<Map<String, dynamic>> Function()? readSnapshot,
    AtomicTimerGuard? guard,
    DateTime Function()? clock,
  }) : _stop = stop ?? _noStop,
       _readSnapshot = readSnapshot,
       _guard = guard,
       _now = clock ?? DateTime.now;
  final Future<void> Function(Map<String, dynamic>, DateTime) render;
  final ValueChanged<ForegroundTimerAction> onAction;
  final Future<void> Function() _stop;
  final Future<Map<String, dynamic>> Function()? _readSnapshot;
  final AtomicTimerGuard? _guard;
  final DateTime Function() _now;
  Map<String, dynamic> _snapshot = {};
  Future<void> _operations = Future<void>.value();
  String? _expiredIdentity;

  static Future<void> _noStop() async {}
  Map<String, dynamic> get snapshot => Map.unmodifiable(_snapshot);

  Future<void> start(DateTime now) => _serial(() => _apply(now: now));
  Future<void> receiveSnapshot(Map<String, dynamic> incoming) => _serial(
    () => _apply(
      now: _now(),
      expected: _snapshotIdentity(incoming),
      incoming: incoming,
    ),
  );
  Future<void> tick(DateTime now) {
    final expected = _snapshot.isEmpty ? null : _snapshotIdentity(_snapshot);
    return _serial(() => _apply(now: now, expected: expected));
  }

  Future<void> _apply({
    required DateTime now,
    String? expected,
    Map<String, dynamic>? incoming,
  }) => TimerServiceGuard.run<void>(() async {
    final value = _readSnapshot == null
        ? Map<String, dynamic>.of(incoming ?? _snapshot)
        : await _readSnapshot();
    _snapshot = Map<String, dynamic>.of(value);
    // Comparison and effects stay under the SAME native lease. Main cannot
    // publish/start B between this comparison and an A stop/update.
    if (expected != null && expected != _snapshotIdentity(value)) return;
    if (value['active'] != true ||
        value['sessionId'] is! String ||
        value['revision'] is! int) {
      await _stop();
      return;
    }
    final deadline = value['endAt'] as int?;
    final identity = _snapshotIdentity(value);
    if (value['paused'] != true &&
        (deadline == null || now.millisecondsSinceEpoch >= deadline)) {
      if (_expiredIdentity != identity) {
        _expiredIdentity = identity;
        // Send, but do not await a main response needing this lease.
        onAction(_action(value, 'expired'));
      }
      // stop can destroy this engine; the native registry releases a lease
      // owned by a detached engine. A late finally release cannot free B.
      await _stop();
      return;
    }
    await render(value, now);
  }, guard: _guard);

  bool accepts(ForegroundTimerAction action) =>
      _canControl(_snapshot, action, _now());

  Future<void> _serial(Future<void> Function() action) {
    final next = _operations.then((_) => action());
    _operations = next.catchError((Object _) {});
    return next;
  }
}

@pragma('vm:entry-point')
void foregroundTimerEntry() =>
    FlutterForegroundTask.setTaskHandler(_CountdownHandler());

class _CountdownHandler extends TaskHandler {
  Map<String, dynamic>? _displayed;

  // Only the foreground service owns the external display. The native view
  // derives seconds from the deadline and needs only snapshot changes.
  Future<void> _syncDisplay(Map<String, dynamic> snapshot) async {
    final enabled = _isOverlayMode(snapshot['displayMode']);
    if (enabled && !mapEquals(_displayed, snapshot)) {
      if (await AndroidTimerDisplay.sync(snapshot)) _displayed = snapshot;
    } else if (!enabled && _displayed != null) {
      if (await AndroidTimerDisplay.sync(const {})) _displayed = null;
    }
  }

  late final ForegroundCountdownEngine _engine = ForegroundCountdownEngine(
    readSnapshot: () async {
      final saved = await FlutterForegroundTask.getData<String>(
        key: foregroundTimerSnapshotKey,
      );
      if (saved == null) return {};
      return jsonDecode(saved) as Map<String, dynamic>;
    },
    render: (snapshot, now) async {
      await _syncDisplay(snapshot);
      ForegroundTimer._check(
        await FlutterForegroundTask.updateService(
          notificationTitle: _title(snapshot),
          notificationText: _text(snapshot, now),
          notificationButtons: _buttons(snapshot),
        ),
      );
    },
    stop: () async {
      await _syncDisplay(const {});
      ForegroundTimer._check(await FlutterForegroundTask.stopService());
    },
    onAction: (action) => FlutterForegroundTask.sendDataToMain(action.toJson()),
  );

  void _observe(Future<void> value) {
    unawaited(
      value.catchError(
        (Object error) => debugPrint('Foreground lifecycle: $error'),
      ),
    );
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) {
    AndroidTimerDisplay.setControlHandler(_onDisplayControl);
    return _engine.start(timestamp);
  }

  @override
  void onReceiveData(Object value) {
    if (value is Map) {
      _observe(_engine.receiveSnapshot(Map<String, dynamic>.from(value)));
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) => _observe(_engine.tick(timestamp));
  @override
  void onNotificationButtonPressed(String id) {
    final action = ForegroundTimerAction.decode(id);
    if (action != null && _engine.accepts(action)) {
      _observe(_dispatch(action, openApp: true));
    }
  }

  Future<void> _onDisplayControl(Map<Object?, Object?> data) async {
    final action = ForegroundTimerAction.decode(data);
    if (action != null && _engine.accepts(action)) {
      await _dispatch(
        action,
        openApp: data['openApp'] == true,
        fromOverlay: true,
      );
    }
  }

  Future<void> _dispatch(
    ForegroundTimerAction action, {
    required bool openApp,
    bool fromOverlay = false,
  }) => TimerServiceGuard.run<void>(() async {
    final saved = await FlutterForegroundTask.getData<String>(
      key: foregroundTimerSnapshotKey,
    );
    if (saved == null) return;
    final snapshot = jsonDecode(saved) as Map<String, dynamic>;
    if (!_canControl(snapshot, action, DateTime.now()) ||
        (fromOverlay && !_isOverlayMode(snapshot['displayMode']))) {
      return;
    }
    if (!await FlutterForegroundTask.saveData(
      key: foregroundTimerActionKey,
      value: jsonEncode(action.toJson()),
    )) {
      throw StateError('Cannot persist the foreground timer action');
    }
    FlutterForegroundTask.sendDataToMain(action.toJson());
    if (openApp) await AndroidTimerDisplay.openFocus();
  });

  @override
  // Android already delivered the notification's PendingIntent to the existing
  // task. Select its focus branch through the same explicit entry as overlays;
  // launchApp(route) would inject a Flutter startup route on a cold Activity.
  void onNotificationPressed() => _observe(AndroidTimerDisplay.openFocus());
  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    AndroidTimerDisplay.setControlHandler(null);
  }
}

ForegroundTimerAction _action(Map<String, dynamic> value, String action) =>
    ForegroundTimerAction(
      action: action,
      sessionId: value['sessionId'] as String,
      revision: value['revision'] as int,
      sourceRevision: value['sourceRevision'] as int?,
      deadline: value['deadline'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(value['deadline'] as int),
    );

String _title(Map<String, dynamic> value) {
  final zh = value['chinese'] == true;
  final phase = switch (value['phase']) {
    'shortBreak' => zh ? '短休息' : 'Short break',
    'longBreak' => zh ? '长休息' : 'Long break',
    _ => zh ? '专注' : 'Focus',
  };
  return value['paused'] == true
      ? '$phase · ${zh ? '已暂停' : 'Paused'}'
      : '$phase · Lumen Focus';
}

String _text(Map<String, dynamic> value, DateTime now) {
  final deadline = value['endAt'] as int?;
  final ms = value['paused'] == true
      ? (value['remainingMs'] as int? ?? 0)
      : ((deadline ?? now.millisecondsSinceEpoch) - now.millisecondsSinceEpoch);
  // A single focus session can run for twelve hours, so the countdown text must
  // not saturate at an older three-hour ceiling.
  final seconds = (ms.clamp(0, maxTimerSeconds * 1000) + 999) ~/ 1000;
  final clock =
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  return '$clock ${value['chinese'] == true ? '剩余 · 点击返回计时' : 'remaining · Tap to return'}';
}

List<NotificationButton> _buttons(Map<String, dynamic> value) {
  if (value['sessionId'] is! String ||
      value['revision'] is! int ||
      value['sourceRevision'] is! int) {
    return [];
  }
  final zh = value['chinese'] == true;
  if (value['paused'] == true) {
    return [
      NotificationButton(
        id: jsonEncode(_action(value, 'resume').toJson()),
        text: zh ? '继续' : 'Resume',
      ),
    ];
  }
  if (value['allowPause'] != true) return [];
  return [
    NotificationButton(
      id: jsonEncode(_action(value, 'pause').toJson()),
      text: zh ? '暂停' : 'Pause',
    ),
  ];
}
