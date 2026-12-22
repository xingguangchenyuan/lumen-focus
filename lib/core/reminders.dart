import 'dart:async';
import 'dart:convert';

import 'package:app_settings/app_settings.dart' as platform_settings;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show Locale, WidgetsBinding, basicLocaleListResolution;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../app/settings.dart';
import '../data/models.dart';
import '../data/recurrence.dart' show TaskRecurrence;
import '../l10n/generated/app_localizations.dart';
import 'foreground_timer.dart';
import 'recurring_reminders.dart';

/// Matches MaterialApp's locale resolution for notifications and native views.
String resolveReminderLocale({
  required String? savedLocale,
  required List<Locale> systemLocales,
}) => basicLocaleListResolution(
  savedLocale == null ? systemLocales : [Locale(savedLocale)],
  AppLocalizations.supportedLocales,
).languageCode;

@immutable
class ReminderPermissions {
  const ReminderPermissions({this.notifications, this.exactAlarms});
  final bool? notifications;
  final bool? exactAlarms;
}

enum ReminderIntentKind { showFocus, pause, resume, expired }

enum ReminderIntentOrigin { unknown, notificationResponse, foregroundService }

enum TimerReminderReason {
  reconcile,
  start,
  pause,
  resume,
  complete,
  abandon,
  reset,
}

@immutable
class TimerReminderCompletion {
  const TimerReminderCompletion({
    required this.sessionId,
    required this.deadline,
    required this.phase,
  });
  final String sessionId;
  final DateTime deadline;
  final TimerPhase phase;
}

@immutable
class ReminderIntent {
  const ReminderIntent({
    required this.kind,
    this.taskId,
    this.seriesId,
    this.occurrenceKey,
    this.sessionId,
    this.revision,
    this.sourceRevision,
    this.deadline,
    this.notificationId,
    this.origin = ReminderIntentOrigin.unknown,
  });
  final ReminderIntentKind kind;
  final String? taskId, seriesId, occurrenceKey, sessionId;
  final int? revision, sourceRevision, notificationId;
  final DateTime? deadline;
  final ReminderIntentOrigin origin;
}

/// Pre-v2 notifications had no reliable session association. Never cancel this
/// ID merely because a legacy caller reconciles with endAt: null.
const legacyTimerNotificationId = 0x4c554d01;
const timerReminderLedgerKey = 'lumen.reminders.timer_ledger.v2';
const androidNotificationIconResource = 'ic_stat_lumen';
const _firstSessionNotificationId = 0x4c580000;
const _firstPlanNotificationId = 0x4c400000;
const _planNotificationIdLimit = 0x4c550000;
const _planIdsPrefsKey = 'lumen.reminders.plan_ids.v1';
const _maxPlanNotifications = 60;

@immutable
class TimerNotificationRequest {
  const TimerNotificationRequest({
    required this.id,
    required this.sessionId,
    required this.revision,
    required this.deadline,
    required this.phase,
    required this.exact,
    required this.sound,
    required this.vibration,
    required this.chinese,
    this.sourceRevision,
  });
  final int id, revision;
  final int? sourceRevision;
  final String sessionId, sound;
  final DateTime deadline;
  final TimerPhase phase;
  final bool exact, vibration, chinese;
}

/// A successful scheduling API call establishes OS ownership, not delivery.
/// Returning false must mean the port did not schedule anything. Exceptions are
/// deliberately treated as ambiguous, since a platform may accept before failing
/// to return to Dart. Fakes can model each boundary without a method channel.
abstract interface class TimerNotificationPlatform {
  bool get supported;
  Future<ReminderIntent?> initialize(void Function(ReminderIntent) onIntent);
  Future<ReminderPermissions> permissions();
  Future<ReminderPermissions> requestPermissions();
  Future<ReminderPermissions> requestExactAlarms();
  Future<void> openSettings();
  Future<bool> scheduleTimer(TimerNotificationRequest request);
  Future<void> cancelTimer(int id);
}

/// Transactions serialize ID allocation and foreground cue consumption. The
/// callback must be synchronous; the returned result is exposed only after a
/// durable commit. A failed commit must leave the previous journal intact.
abstract interface class ReminderStateStore {
  Future<T> transaction<T>(T Function(Map<String, dynamic> journal) change);
}

class PreferencesReminderStateStore implements ReminderStateStore {
  PreferencesReminderStateStore({this.key = timerReminderLedgerKey});
  final String key;
  static final Map<String, Future<void>> _queues = {};

  @override
  Future<T> transaction<T>(T Function(Map<String, dynamic>) change) {
    final completer = Completer<T>();
    final previous = _queues[key] ?? Future<void>.value();
    final next = previous.then((_) async {
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.reload();
        final saved = preferences.getString(key);
        final Map<String, dynamic> journal;
        if (saved == null) {
          journal = <String, dynamic>{};
        } else {
          // Never erase a corrupt ownership journal and then play a fallback:
          // that would turn an unknown accepted OS schedule into a double cue.
          journal = jsonDecode(saved) as Map<String, dynamic>;
        }
        final before = jsonEncode(journal);
        final result = change(journal);
        final encoded = jsonEncode(journal);
        if (encoded != before && !await preferences.setString(key, encoded)) {
          throw StateError('Cannot persist notification ownership');
        }
        completer.complete(result);
      } on Object catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    _queues[key] = next;
    return completer.future;
  }
}

class _PluginTimerNotificationPlatform implements TimerNotificationPlatform {
  _PluginTimerNotificationPlatform(this.plugin);
  final FlutterLocalNotificationsPlugin plugin;

  @override
  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<ReminderIntent?> initialize(
    void Function(ReminderIntent) onIntent,
  ) async {
    if (!supported) return null;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on Object catch (error) {
      debugPrint('Could not read reminder timezone: $error');
    }
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(androidNotificationIconResource),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final intent = _decodeNotificationIntent(response);
        if (intent != null) onIntent(intent);
      },
    );
    final launch = await plugin.getNotificationAppLaunchDetails();
    return launch?.didNotificationLaunchApp == true &&
            launch?.notificationResponse != null
        ? _decodeNotificationIntent(launch!.notificationResponse!)
        : null;
  }

  @override
  Future<ReminderPermissions> permissions() async {
    if (!supported) return const ReminderPermissions(notifications: false);
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return ReminderPermissions(
        notifications: await android.areNotificationsEnabled(),
        exactAlarms: await android.canScheduleExactNotifications(),
      );
    }
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final enabled = await ios?.checkPermissions();
    return ReminderPermissions(notifications: enabled?.isEnabled ?? false);
  }

  @override
  Future<ReminderPermissions> requestPermissions() async {
    if (!supported) return const ReminderPermissions(notifications: false);
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      await android.requestNotificationsPermission();
    } else if (ios != null) {
      await ios.requestPermissions(alert: true, badge: true, sound: true);
    }
    return permissions();
  }

  @override
  Future<ReminderPermissions> requestExactAlarms() async {
    if (supported) {
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestExactAlarmsPermission();
    }
    return permissions();
  }

  @override
  Future<void> openSettings() async {
    if (!supported) return;
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final opened = await android?.openAppNotificationSettings();
    if (opened != true) await platform_settings.AppSettings.openAppSettings();
  }

  @override
  Future<bool> scheduleTimer(TimerNotificationRequest request) async {
    if (!supported) return false;
    final zh = request.chinese;
    await plugin.zonedSchedule(
      id: request.id,
      title: zh ? '计时结束' : 'Timer is up',
      body: request.phase == TimerPhase.focus
          ? (zh ? '本轮专注已完成。' : 'Your focus session is complete.')
          : (zh ? '休息结束，可以开始下一轮专注。' : 'Your break is over. Ready to focus?'),
      scheduledDate: tz.TZDateTime.from(request.deadline, tz.local),
      payload: jsonEncode({
        'kind': ReminderIntentKind.expired.name,
        'sessionId': request.sessionId,
        'revision': request.revision,
        'sourceRevision': request.sourceRevision,
        'deadline': request.deadline.millisecondsSinceEpoch,
        'notificationId': request.id,
      }),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'lumen_timer_${request.sound}_${request.vibration ? 'v1' : 'quiet_v1'}',
          zh ? '专注计时' : 'Focus timer',
          channelDescription: zh ? '计时结束提醒' : 'Timer deadline alerts',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(request.sound),
          enableVibration: request.vibration,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          sound: '${request.sound}.wav',
        ),
      ),
      androidScheduleMode: request.exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
    return true;
  }

  @override
  Future<void> cancelTimer(int id) => plugin.cancel(id: id);
}

ReminderIntent? _decodeNotificationIntent(NotificationResponse response) {
  try {
    final data = response.payload == null || response.payload!.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.payload!) as Map<String, dynamic>;
    final action = const ['pause', 'resume'].contains(response.actionId)
        ? response.actionId!
        : data['kind'] as String?;
    if (action == null) return null;
    return ReminderIntent(
      kind: ReminderIntentKind.values.byName(action),
      taskId: data['taskId'] as String?,
      seriesId: data['seriesId'] as String?,
      occurrenceKey: data['occurrenceKey'] as String?,
      sessionId: data['sessionId'] as String?,
      revision: data['revision'] as int?,
      sourceRevision: data['sourceRevision'] as int?,
      deadline: data['deadline'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(data['deadline'] as int),
      notificationId: data['notificationId'] as int? ?? response.id,
      origin: ReminderIntentOrigin.notificationResponse,
    );
  } on Object {
    return null;
  }
}

@immutable
class ReminderSyncFailure {
  const ReminderSyncFailure({
    required this.operation,
    required this.error,
    required this.at,
    this.sessionId,
  });
  final String operation;
  final Object error;
  final DateTime at;
  final String? sessionId;
}

class ReminderService {
  ReminderService({
    FlutterLocalNotificationsPlugin? plugin,
    String Function()? locale,
    String Function()? alertSound,
    bool Function()? vibration,
    DateTime Function()? clock,
    TimerNotificationPlatform? platform,
    ForegroundTimerPort? foreground,
    this._displayMode,
    ReminderStateStore? store,
    RecurringReminderPlatform? recurringPlatform,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _locale = locale ?? (() => 'en'),
       _alertSound = alertSound ?? (() => 'bell'),
       _vibration = vibration ?? (() => true),
       _now = clock ?? DateTime.now,
       _platformOverride = platform,
       _foregroundOverride = foreground,
       _recurring =
           recurringPlatform ?? const AndroidRecurringReminderPlatform(),
       _store = store ?? PreferencesReminderStateStore();

  final FlutterLocalNotificationsPlugin _plugin;
  final String Function() _locale, _alertSound;
  final bool Function() _vibration;
  final DateTime Function() _now;
  final TimerNotificationPlatform? _platformOverride;
  final ForegroundTimerPort? _foregroundOverride;
  final String Function()? _displayMode;
  final ReminderStateStore _store;
  final RecurringReminderPlatform _recurring;
  TimerNotificationPlatform? _platformCache;
  ForegroundTimerPort? _foregroundCache;
  TimerNotificationPlatform get _platform => _platformCache ??=
      _platformOverride ?? _PluginTimerNotificationPlatform(_plugin);
  ForegroundTimerPort get _foreground {
    final cached = _foregroundCache;
    if (cached != null) return cached;
    final port =
        _foregroundOverride ??
        ForegroundTimer(
          onAction: _onForegroundAction,
          displayMode: _displayMode,
        );
    port.setActionHandler(_onForegroundAction);
    return _foregroundCache = port;
  }

  final StreamController<ReminderIntent> _intentController =
      StreamController<ReminderIntent>.broadcast();
  Future<void> _queue = Future<void>.value();
  Future<void>? _initializing;
  bool _initialized = false;
  bool _notificationPlatformReady = false;
  final Set<String> _reassertedFutureSessions = {};
  final List<ReminderSyncFailure> _syncFailures = [];
  List<ReminderSyncFailure> get syncFailures =>
      List.unmodifiable(_syncFailures);
  ReminderIntent? _launchIntent;
  ReminderPermissions _permissions = const ReminderPermissions();
  int _permissionRevision = 0;
  Set<int> _planIds = <int>{};

  bool get notificationsAvailable => _permissions.notifications ?? false;
  bool get _isSupportedPlatform => _platform.supported;
  bool get notificationsSupported => _isSupportedPlatform;
  bool get exactAlarmsSupported =>
      _isSupportedPlatform && defaultTargetPlatform == TargetPlatform.android;
  Stream<ReminderIntent> get intents => _intentController.stream;
  ReminderIntent? get launchIntent => _launchIntent;

  ReminderIntent? takeLaunchIntent() {
    final value = _launchIntent;
    _launchIntent = null;
    return value;
  }

  Future<void> initialize() {
    return _initializing ??= _initializeInternal().onError<Object>((
      error,
      stack,
    ) {
      _initializing = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<void> _initializeInternal() async {
    if (_initialized) return;
    await _store.transaction<void>(_ensureJournal);
    _launchIntent = await _platform.initialize(_onPlatformIntent);
    _notificationPlatformReady = true;
    if (_launchIntent != null) await _acknowledgeResponse(_launchIntent!);
    if (_isSupportedPlatform) {
      try {
        await _restorePlanIds();
      } on Object catch (error) {
        _reportFailure('restore-plans', error);
      }
      try {
        final pending = await _foreground.initialize();
        if (pending != null) _launchIntent = _foregroundIntent(pending);
      } on Object catch (error) {
        _reportFailure('foreground-initialize', error);
      }
    }
    _initialized = true;
  }

  /// A permission bit says nothing about an already scheduled cue's delivery.
  /// Only future schedules are reconsidered when permissions change.
  Future<ReminderPermissions> refreshPermissions() async {
    await _serialize(() async {
      _syncFailures.clear();
      Object? globalError;
      StackTrace? globalStack;
      var fresh = false;
      try {
        await initialize();
        _setPermissions(await _platform.permissions());
        fresh = true;
      } on Object catch (error, stack) {
        globalError = error;
        globalStack = stack;
        _reportFailure('permission-refresh', error);
      }
      try {
        await _resyncKnownRecords(permissionsFresh: fresh);
      } finally {
        await _syncForeground();
      }
      if (globalError != null) {
        Error.throwWithStackTrace(globalError, globalStack!);
      }
    });
    return _permissions;
  }

  /// Read current OS permissions without initializing notification scheduling.
  /// Permission inspection and the route to system settings must remain usable
  /// even when a stale notification record or default icon blocks scheduling.
  Future<ReminderPermissions> permissions() async {
    late ReminderPermissions result;
    await _serialize(() async {
      _setPermissions(await _platform.permissions());
      result = _permissions;
      if (_initialized) {
        try {
          await _resyncKnownRecords(permissionsFresh: true);
        } on Object catch (error) {
          _reportFailure('permission-resync', error);
        }
        try {
          await _syncForeground();
        } on Object catch (error) {
          _reportFailure('permission-foreground-refresh', error);
        }
      }
    });
    return result;
  }

  Future<ReminderPermissions> requestPermissions() async {
    await _platform.requestPermissions();
    try {
      return await refreshPermissions();
    } on Object {
      // Permission may have been granted even if a separate schedule retry
      // failed. Return the actual OS permission state to the settings UI.
      return permissions();
    }
  }

  Future<ReminderPermissions> requestExactAlarms() async {
    await _platform.requestExactAlarms();
    try {
      return await refreshPermissions();
    } on Object {
      return permissions();
    }
  }

  Future<void> openSettings() => _platform.openSettings();

  void _setPermissions(ReminderPermissions next) {
    if (next.notifications != _permissions.notifications ||
        next.exactAlarms != _permissions.exactAlarms) {
      _permissionRevision++;
    }
    _permissions = next;
  }

  void _onForegroundAction(ForegroundTimerAction action) {
    if (!_intentController.isClosed) {
      _intentController.add(_foregroundIntent(action));
    }
  }

  ReminderIntent _foregroundIntent(ForegroundTimerAction action) =>
      ReminderIntent(
        kind: ReminderIntentKind.values.byName(action.action),
        sessionId: action.sessionId,
        revision: action.revision,
        sourceRevision: action.sourceRevision,
        deadline: action.deadline,
        origin: ReminderIntentOrigin.foregroundService,
      );

  void _onPlatformIntent(ReminderIntent intent) {
    unawaited(
      _serialize(() async {
        await _acknowledgeResponse(intent);
        if (!_intentController.isClosed) _intentController.add(intent);
      }),
    );
  }

  Future<void> _acknowledgeResponse(ReminderIntent intent) async {
    if (intent.origin != ReminderIntentOrigin.notificationResponse ||
        intent.sessionId == null ||
        intent.notificationId == null) {
      return;
    }
    await _store.transaction<void>((journal) {
      _ensureJournal(journal);
      final record = _record(journal, intent.sessionId!);
      // Finishing changes control generation, but the scheduled OS cue keeps
      // its own generation until a genuine response acknowledges it.
      if (record != null &&
          record['notificationId'] == intent.notificationId &&
          record['scheduledRevision'] == intent.revision) {
        record['osState'] = 'responded';
        record['responseAt'] = _now().millisecondsSinceEpoch;
      }
    });
  }

  /// Validate a command before the timer's own serialized session/status guard.
  /// Unguarded legacy pause/resume commands are intentionally rejected.
  Future<bool> canHandleTimerIntent(
    ReminderIntent intent, {
    required String? currentSessionId,
  }) async {
    if (intent.sessionId == null ||
        intent.revision == null ||
        intent.sessionId != currentSessionId ||
        !const [
          ReminderIntentKind.pause,
          ReminderIntentKind.resume,
        ].contains(intent.kind)) {
      return false;
    }
    return _store.transaction<bool>((journal) {
      _ensureJournal(journal);
      final record = _record(journal, intent.sessionId!);
      final expected = intent.kind == ReminderIntentKind.pause
          ? 'running'
          : 'paused';
      return record != null &&
          journal['activeSessionId'] == currentSessionId &&
          record['status'] == expected &&
          record['controlRevision'] == intent.revision &&
          record['sourceRevision'] == intent.sourceRevision &&
          (intent.deadline == null ||
              record['deadline'] == intent.deadline!.millisecondsSinceEpoch) &&
          (intent.kind != ReminderIntentKind.pause ||
              record['allowPause'] == true);
    });
  }

  /// Commits a single foreground-consumption event before the caller plays audio.
  /// Existing/uncertain OS ownership always wins, including after permission is
  /// revoked. There is no claim that the OS delivered, or that a speaker call
  /// can be atomically committed with disk; process death after a claim is an
  /// unavoidable device-level at-most-once boundary.
  Future<bool> claimForegroundCompletion({
    required String sessionId,
    required DateTime deadline,
    required TimerPhase phase,
  }) async {
    // A foreground claim needs only the ownership journal. A notification
    // plugin initialization failure must not block a proven no-OS fallback.
    var claimed = false;
    await _serialize(() async {
      claimed = await _store.transaction<bool>((journal) {
        _ensureJournal(journal);
        final record = _record(journal, sessionId);
        if (record == null) {
          // A restored pre-journal completion may still own an old OS alarm.
          // Missing evidence is not evidence of no schedule.
          _createRecord(
            journal,
            sessionId,
            deadline,
            phase,
            osState: 'unknown',
          );
          return false;
        }
        final expected = record['completionDeadline'] ?? record['deadline'];
        if (expected != deadline.millisecondsSinceEpoch ||
            deadline.isAfter(_now()) ||
            const ['paused', 'abandoned', 'reset'].contains(record['status']) ||
            _ownsOsCue(record) ||
            record['foregroundClaimed'] == true) {
          return false;
        }
        record['foregroundClaimed'] = true;
        record['foregroundClaimedAt'] = _now().millisecondsSinceEpoch;
        record['status'] = 'completed';
        return true;
      });
    });
    return claimed;
  }

  /// Existing callers remain source-compatible. Ambiguous legacy cold inactive
  /// calls cannot identify a future alarm to cancel and perform no cancellation.
  Future<void> syncTimer({
    required DateTime? endAt,
    required TimerPhase phase,
    required Duration remaining,
    required bool active,
    required bool paused,
    bool allowPause = true,
    String? sessionId,
    String? taskTitle,
    int? revision,
    int? controlGeneration,
    DateTime? transitionAt,
    DateTime? originalDeadline,
    TimerReminderReason reason = TimerReminderReason.reconcile,
    TimerReminderCompletion? completion,
  }) {
    // Capture an explicit caller timestamp before the reminder queue or any IPC.
    // Production passes the timestamp persisted with the timer control change.
    final issuedAt = transitionAt ?? _now();
    return _serialize(() async {
      if (sessionId == null &&
          endAt == null &&
          !active &&
          !paused &&
          completion == null &&
          reason == TimerReminderReason.reconcile) {
        return;
      }
      _syncFailures.clear();
      final effectiveId =
          sessionId ??
          (active && endAt != null
              ? 'legacy:${phase.name}:${endAt.millisecondsSinceEpoch}'
              : null);
      if (effectiveId != null &&
          (effectiveId.isEmpty || effectiveId.length > 240)) {
        throw const FormatException('Invalid timer session identity');
      }
      if (active && completion?.sessionId == effectiveId) {
        throw StateError(
          'A completed session cannot also be the next active phase',
        );
      }
      // Desired control is durable BEFORE notification initialize/permissions.
      // Its sourceRevision is the timer's controlGeneration, not UI revision.
      await _store.transaction<void>((journal) {
        _ensureJournal(journal);
        if (completion != null) _markCompletion(journal, completion);
        final previousId = journal['activeSessionId'] as String?;
        if (reason == TimerReminderReason.reset) {
          for (final value in _records(journal).values) {
            final record = value as Map<String, dynamic>;
            if (_deadlineMicros(record) > issuedAt.microsecondsSinceEpoch) {
              _setStatus(record, 'reset');
              record['stoppedAt'] = issuedAt.millisecondsSinceEpoch;
              record['stoppedAtMicros'] = issuedAt.microsecondsSinceEpoch;
              record['stopReason'] = reason.name;
            }
          }
          journal['activeSessionId'] = null;
          return;
        }
        final affectedId = effectiveId ?? (paused ? previousId : null);
        if (active && affectedId != null) {
          final existing = _record(journal, affectedId);
          final exactDeadlineMicros =
              endAt?.microsecondsSinceEpoch ??
              originalDeadline?.microsecondsSinceEpoch ??
              (existing == null ? null : _deadlineMicros(existing));
          final deadline = exactDeadlineMicros == null
              ? null
              : DateTime.fromMicrosecondsSinceEpoch(exactDeadlineMicros);
          if (deadline == null || exactDeadlineMicros == null) {
            throw StateError('An active session needs its original deadline');
          }
          if (existing != null &&
              (existing['status'] == 'completed' ||
                  existing['foregroundClaimed'] == true ||
                  existing['osState'] == 'responded') &&
              deadline.isAfter(_now())) {
            throw StateError(
              'A completed timer session identity cannot be reused',
            );
          }
          if (previousId != null && previousId != affectedId) {
            final previous = _record(journal, previousId);
            if (previous != null) {
              final superseded =
                  _deadlineMicros(previous) > issuedAt.microsecondsSinceEpoch;
              _setStatus(previous, superseded ? 'abandoned' : 'completed');
              if (superseded) {
                previous['stoppedAt'] = issuedAt.millisecondsSinceEpoch;
                previous['stoppedAtMicros'] = issuedAt.microsecondsSinceEpoch;
                previous['stopReason'] = TimerReminderReason.abandon.name;
              }
            }
          }
          // v1 journals have controlGeneration zero and used the fixed OS ID.
          // Reassert its known FUTURE active alarm under the same ID instead
          // of creating a second cue. Never adopt an overdue/ambiguous alarm.
          final adoptLegacy =
              existing == null &&
              controlGeneration == 0 &&
              !paused &&
              deadline.isAfter(_now()) &&
              !_records(journal).values.any(
                (value) =>
                    (value as Map)['notificationId'] ==
                    legacyTimerNotificationId,
              );
          final record =
              existing ??
              _createRecord(
                journal,
                affectedId,
                deadline,
                phase,
                adoptedNotificationId: adoptLegacy
                    ? legacyTimerNotificationId
                    : null,
                osState: adoptLegacy
                    ? 'unknown'
                    : deadline.isAfter(_now())
                    ? 'none'
                    : 'unknown',
              );
          final before = _controlKey(record);
          record.addAll({
            'deadline': deadline.millisecondsSinceEpoch,
            'deadlineMicros': exactDeadlineMicros,
            'phase': phase.name,
            'taskTitle': taskTitle,
            'allowPause': allowPause,
            'status': paused ? 'paused' : 'running',
            'sourceRevision': controlGeneration,
            'timerRevision': revision,
            'reason': reason.name,
            'remainingMs': remaining.inMilliseconds,
            'transitionAt': issuedAt.millisecondsSinceEpoch,
          });
          if (paused) {
            record['stoppedAt'] = issuedAt.millisecondsSinceEpoch;
            record['stoppedAtMicros'] = issuedAt.microsecondsSinceEpoch;
            record['stopReason'] = TimerReminderReason.pause.name;
          } else {
            record.remove('stoppedAt');
            record.remove('stoppedAtMicros');
            record.remove('stopReason');
          }
          if (_controlKey(record) != before) {
            record['controlRevision'] = (record['controlRevision'] as int) + 1;
          }
          journal['activeSessionId'] = affectedId;
        } else if (affectedId != null) {
          final deadline = originalDeadline ?? endAt;
          final record =
              _record(journal, affectedId) ??
              (deadline == null
                  ? null
                  : _createRecord(
                      journal,
                      affectedId,
                      deadline,
                      phase,
                      osState: deadline.isAfter(_now()) ? 'none' : 'unknown',
                    ));
          if (record != null) {
            final status = switch (reason) {
              TimerReminderReason.pause => 'paused',
              TimerReminderReason.abandon => 'abandoned',
              TimerReminderReason.complete => 'completed',
              _ =>
                completion?.sessionId == affectedId ||
                        !_deadline(record).isAfter(_now())
                    ? 'completed'
                    : 'inactive',
            };
            _setStatus(record, status);
            record['sourceRevision'] = controlGeneration;
            record['timerRevision'] = revision;
            record['reason'] = reason.name;
            record['transitionAt'] = issuedAt.millisecondsSinceEpoch;
            if (reason == TimerReminderReason.pause ||
                reason == TimerReminderReason.abandon) {
              record['stoppedAt'] = issuedAt.millisecondsSinceEpoch;
              record['stoppedAtMicros'] = issuedAt.microsecondsSinceEpoch;
              record['stopReason'] = reason.name;
            }
          }
          if (previousId == affectedId) journal['activeSessionId'] = null;
        }
      });
      Object? globalError;
      StackTrace? globalStack;
      var fresh = false;
      try {
        await initialize();
        _setPermissions(await _platform.permissions());
        fresh = true;
      } on Object catch (error, stack) {
        globalError = error;
        globalStack = stack;
        _reportFailure('timer-platform-refresh', error, sessionId: effectiveId);
      }
      List<ReminderSyncFailure> failures;
      try {
        failures = await _resyncKnownRecords(permissionsFresh: fresh);
      } finally {
        // Permission IPC or any historical record can fail without leaving the
        // currently desired countdown on an older control generation.
        await _syncForeground(remaining: remaining);
      }
      if (globalError != null) {
        Error.throwWithStackTrace(globalError, globalStack!);
      }
      // Historical failures remain visible/retryable, but never abort B because
      // an old A cannot be cancelled. Current operation failure still surfaces.
      for (final failure in failures) {
        if (effectiveId != null && failure.sessionId == effectiveId) {
          Error.throwWithStackTrace(failure.error, StackTrace.current);
        }
      }
    });
  }

  void _markCompletion(
    Map<String, dynamic> journal,
    TimerReminderCompletion completion,
  ) {
    final record =
        _record(journal, completion.sessionId) ??
        _createRecord(
          journal,
          completion.sessionId,
          completion.deadline,
          completion.phase,
          osState: completion.deadline.isAfter(_now()) ? 'none' : 'unknown',
        );
    _setStatus(record, 'completed');
    record['completionDeadline'] = completion.deadline.millisecondsSinceEpoch;
    if (journal['activeSessionId'] == completion.sessionId) {
      journal['activeSessionId'] = null;
    }
    // Never replace an owned scheduler deadline with a new phase's deadline.
  }

  Future<List<ReminderSyncFailure>> _resyncKnownRecords({
    required bool permissionsFresh,
  }) async {
    final snapshot = await _store.transaction<(String?, List<String>)>((
      journal,
    ) {
      _ensureJournal(journal);
      final activeId = journal['activeSessionId'] as String?;
      final nowMicros = _now().microsecondsSinceEpoch;
      final actionable = <String>[];
      for (final entry in _records(journal).entries) {
        final value = entry.value as Map<String, dynamic>;
        final retryStop =
            _isExplicitPreDeadlineStop(value) && _ownsOsCue(value);
        final activeFuture =
            entry.key == activeId &&
            value['status'] == 'running' &&
            _deadlineMicros(value) > nowMicros;
        if (retryStop || activeFuture) actionable.add(entry.key);
      }
      // Ordinary overdue/unknown completion records remain durable but are not
      // reloaded one by one. Normal reconciliation does one linear decode.
      return (activeId, actionable);
    });
    _reassertedFutureSessions.removeWhere((id) => id != snapshot.$1);
    final ids = snapshot.$2;
    if (snapshot.$1 != null && ids.remove(snapshot.$1)) {
      ids.insert(0, snapshot.$1!);
    }
    final failures = <ReminderSyncFailure>[];
    for (final id in ids) {
      try {
        await _syncRecord(id, permissionsFresh: permissionsFresh);
      } on Object catch (error) {
        final failure = _reportFailure('record-retry', error, sessionId: id);
        failures.add(failure);
        try {
          await _updateRecord(
            id,
            (value) => value['lastFailure'] = {
              'operation': failure.operation,
              'message': error.toString(),
              'at': failure.at.millisecondsSinceEpoch,
            },
          );
        } on Object {
          // If persistence itself is unavailable the in-memory diagnostic still
          // reports it; never make another session wait for this old retry.
        }
      }
    }
    return failures;
  }

  ReminderSyncFailure _reportFailure(
    String operation,
    Object error, {
    String? sessionId,
  }) {
    final value = ReminderSyncFailure(
      operation: operation,
      error: error,
      at: _now(),
      sessionId: sessionId,
    );
    _syncFailures.add(value);
    debugPrint(
      'Reminder $operation${sessionId == null ? '' : ' [$sessionId]'}: $error',
    );
    return value;
  }

  Future<void> _syncRecord(
    String sessionId, {
    required bool permissionsFresh,
  }) async {
    var record = await _readRecord(sessionId);
    if (record == null) return;
    final deadline = _deadline(record);
    final explicitStop = _isExplicitPreDeadlineStop(record);
    // A pre-deadline committed stop remains authoritative even if IPC/retry
    // resumes after endAt. Normal completion/reconcile does not enter this path.
    if (!deadline.isAfter(_now()) && !explicitStop) return;
    final cancel =
        explicitStop ||
        (deadline.isAfter(_now()) &&
            record['status'] == 'running' &&
            permissionsFresh &&
            (!_platform.supported || _permissions.notifications != true));
    if (cancel) {
      if (!_ownsOsCue(record)) return;
      await _updateRecord(
        sessionId,
        (value) => value['osState'] = 'cancelling',
      );
      await _platform.cancelTimer(record['notificationId'] as int);
      await _updateRecord(sessionId, (value) {
        value['osState'] = 'cancelled';
        value['scheduleKey'] = null;
        value.remove('lastFailure');
      });
      return;
    }
    if (record['status'] != 'running' ||
        record['osState'] == 'responded' ||
        !_notificationPlatformReady ||
        !permissionsFresh ||
        !_platform.supported ||
        _permissions.notifications != true) {
      return;
    }
    final sound = const {'bell', 'chime', 'bowl'}.contains(_alertSound())
        ? _alertSound()
        : 'bell';
    final key =
        '${deadline.millisecondsSinceEpoch}|${_permissions.exactAlarms == true}|$_permissionRevision|$sound|${_vibration()}|${_text('en', 'zh')}|${record['controlRevision']}|${record['sourceRevision']}';
    final forceColdReassert = !_reassertedFutureSessions.contains(sessionId);
    if (!forceColdReassert &&
        record['osState'] == 'scheduled' &&
        record['scheduleKey'] == key) {
      return;
    }
    final previousState = record['osState'];
    final previousKey = record['scheduleKey'];
    final previousScheduledRevision = record['scheduledRevision'];
    final previousScheduledSource = record['scheduledSourceRevision'];
    final previousOwner = _ownsOsCue(record);
    await _updateRecord(sessionId, (value) {
      value['osState'] = 'scheduling';
      value['scheduleKey'] = key;
      value['scheduledRevision'] = value['controlRevision'];
      value['scheduledSourceRevision'] = value['sourceRevision'];
    });
    record = (await _readRecord(sessionId))!;
    try {
      final accepted = await _platform.scheduleTimer(
        TimerNotificationRequest(
          id: record['notificationId'] as int,
          sessionId: sessionId,
          revision: record['controlRevision'] as int,
          sourceRevision: record['sourceRevision'] as int?,
          deadline: deadline,
          phase: TimerPhase.values.byName(record['phase'] as String),
          exact: _permissions.exactAlarms == true,
          sound: sound,
          vibration: _vibration(),
          chinese: _text('en', 'zh') == 'zh',
        ),
      );
      await _updateRecord(sessionId, (value) {
        if (accepted) {
          value['osState'] = 'scheduled';
          value.remove('lastFailure');
        } else if (previousOwner) {
          // False means THIS call scheduled nothing. It is not proof that the
          // predecessor same-ID OS alarm disappeared or was cancelled.
          value['osState'] = previousState;
          value['scheduleKey'] = previousKey;
          value['scheduledRevision'] = previousScheduledRevision;
          value['scheduledSourceRevision'] = previousScheduledSource;
        } else {
          value['osState'] = 'none';
          value['scheduleKey'] = null;
        }
      });
      if (accepted) _reassertedFutureSessions.add(sessionId);
    } on Object {
      await _updateRecord(sessionId, (value) => value['osState'] = 'uncertain');
      rethrow;
    }
  }

  Future<void> _syncForeground({Duration? remaining}) async {
    final snapshot = await _store.transaction<Map<String, dynamic>?>((journal) {
      _ensureJournal(journal);
      final id = journal['activeSessionId'] as String?;
      final record = id == null ? null : _record(journal, id);
      return record == null ? null : Map<String, dynamic>.of(record);
    });
    try {
      await _foreground.sync(
        endAt: snapshot?['status'] == 'running' ? _deadline(snapshot!) : null,
        actionDeadline: snapshot == null ? null : _deadline(snapshot),
        remaining:
            remaining ??
            (snapshot == null
                ? Duration.zero
                : snapshot['status'] == 'paused'
                ? Duration(milliseconds: snapshot['remainingMs'] as int? ?? 0)
                : _deadline(snapshot).difference(_now())),
        active:
            snapshot != null &&
            const ['running', 'paused'].contains(snapshot['status']),
        paused: snapshot?['status'] == 'paused',
        allowPause: snapshot?['allowPause'] as bool? ?? false,
        phase: snapshot?['phase'] as String? ?? TimerPhase.focus.name,
        taskTitle: snapshot?['taskTitle'] as String?,
        chinese: _text('en', 'zh') == 'zh',
        sessionId: snapshot?['sessionId'] as String?,
        revision: snapshot?['controlRevision'] as int? ?? 0,
        sourceRevision: snapshot?['sourceRevision'] as int?,
      );
    } on Object catch (error) {
      _reportFailure('foreground-sync', error);
    }
  }

  Future<Map<String, dynamic>?> _readRecord(String id) =>
      _store.transaction((journal) {
        _ensureJournal(journal);
        final value = _record(journal, id);
        return value == null ? null : Map<String, dynamic>.of(value);
      });

  Future<void> _updateRecord(
    String id,
    void Function(Map<String, dynamic>) change,
  ) => _store.transaction<void>((journal) {
    _ensureJournal(journal);
    final record = _record(journal, id);
    if (record == null) throw StateError('Notification identity disappeared');
    change(record);
  });

  static void _ensureJournal(Map<String, dynamic> journal) {
    if (journal.isEmpty) {
      journal.addAll({
        'version': 2,
        'nextNotificationId': _firstSessionNotificationId,
        'activeSessionId': null,
        'sessions': <String, dynamic>{},
      });
    }
    if (journal['version'] != 2 ||
        journal['nextNotificationId'] is! int ||
        journal['sessions'] is! Map) {
      throw const FormatException('Invalid notification ownership journal');
    }
    // Small v2 additive migration: old hashed plan IDs remain in the old
    // cancellation list, while every stable rule now gets a collision-free ID.
    journal.putIfAbsent('planIdentities', () => <String, dynamic>{});
    journal.putIfAbsent('planOwned', () => <String, dynamic>{});
    journal.putIfAbsent(
      'nextPlanNotificationId',
      () => _firstPlanNotificationId,
    );
    if (journal['planOwned'] is! Map ||
        journal['planIdentities'] is! Map ||
        journal['nextPlanNotificationId'] is! int) {
      throw const FormatException('Invalid plan notification identities');
    }
  }

  static Map<String, dynamic> _records(Map<String, dynamic> journal) =>
      journal['sessions'] as Map<String, dynamic>;
  static Map<String, dynamic>? _record(
    Map<String, dynamic> journal,
    String id,
  ) => _records(journal)[id] as Map<String, dynamic>?;
  static int _deadlineMicros(Map<String, dynamic> record) =>
      record['deadlineMicros'] as int? ?? (record['deadline'] as int) * 1000;

  static int _stoppedAtMicros(Map<String, dynamic> record) =>
      record['stoppedAtMicros'] as int? ??
      ((record['stoppedAt'] as int?) ?? (record['deadline'] as int)) * 1000;

  static bool _isExplicitPreDeadlineStop(Map<String, dynamic> record) =>
      const ['pause', 'abandon', 'reset'].contains(record['stopReason']) &&
      _stoppedAtMicros(record) < _deadlineMicros(record);
  static DateTime _deadline(Map<String, dynamic> record) =>
      DateTime.fromMicrosecondsSinceEpoch(_deadlineMicros(record));
  static bool _ownsOsCue(Map<String, dynamic> record) => const [
    'scheduling',
    'scheduled',
    'uncertain',
    'unknown',
    'cancelling',
    'responded',
  ].contains(record['osState']);
  static String _controlKey(Map<String, dynamic> record) =>
      '${record['status']}|${record['deadline']}|${record['phase']}|${record['allowPause']}|${record['sourceRevision']}';

  static void _setStatus(Map<String, dynamic> record, String status) {
    if (record['status'] == status) return;
    record['status'] = status;
    record['controlRevision'] = (record['controlRevision'] as int) + 1;
  }

  static Map<String, dynamic> _createRecord(
    Map<String, dynamic> journal,
    String id,
    DateTime deadline,
    TimerPhase phase, {
    required String osState,
    int? adoptedNotificationId,
  }) {
    final next = journal['nextNotificationId'] as int;
    final notificationId = adoptedNotificationId ?? next;
    if ((adoptedNotificationId != null &&
            adoptedNotificationId != legacyTimerNotificationId) ||
        next < _firstSessionNotificationId ||
        next >= 0x7ffffffe) {
      throw StateError('Notification identity space exhausted');
    }
    if (adoptedNotificationId == null) journal['nextNotificationId'] = next + 1;
    final record = <String, dynamic>{
      'sessionId': id,
      'notificationId': notificationId,
      'legacyAdopted': adoptedNotificationId != null,
      'controlRevision': 1,
      'phase': phase.name,
      'deadline': deadline.millisecondsSinceEpoch,
      'deadlineMicros': deadline.microsecondsSinceEpoch,
      'status': 'running',
      'allowPause': true,
      'osState': osState,
      'foregroundClaimed': false,
    };
    _records(journal)[id] = record;
    return record;
  }

  Future<void> syncPlans({
    required List<FocusTask> tasks,
    required List<FocusSchedule> schedules,
    List<FocusTask> recurringTemplates = const [],
    Map<String, Set<String>> excludedOccurrences = const {},
    Set<String> disabledSeries = const {},
  }) => _serialize(() async {
    await initialize();
    if (!_isSupportedPlatform) return;
    _setPermissions(await _platform.permissions());
    var nativeRecurring = _recurring.supported;
    if (nativeRecurring) {
      try {
        await _recurring.sync(
          rules: buildRecurringReminderRules(
            tasks: tasks,
            recurringTemplates: recurringTemplates,
            excludedOccurrences: excludedOccurrences,
            disabledSeries: disabledSeries,
            body: _text('Task reminder', '任务提醒'),
          ),
          enabled: _permissions.notifications == true,
        );
      } on Object catch (error) {
        // A missing/broken native bridge must not silently remove every
        // recurring reminder. Fall back to the plugin's dated one-shot path.
        nativeRecurring = false;
        _reportFailure('recurring-rules-sync', error);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    final owned = await _store.transaction<Map<String, dynamic>>((journal) {
      _ensureJournal(journal);
      return jsonDecode(jsonEncode(journal['planOwned']))
          as Map<String, dynamic>;
    });
    final previousIds = <int>{..._planIds, ...owned.keys.map(int.parse)};
    for (final text
        in prefs.getStringList(_planIdsPrefsKey) ?? const <String>[]) {
      final id = int.tryParse(text);
      if (id != null) previousIds.add(id);
    }
    final now = _now();
    final candidates = <_PlanNotice>[];
    final validOneShots = <String, DateTime>{};
    for (final task in tasks) {
      if (task.isCompleted || task.reminderAt == null) continue;
      // Android owns the series, including future and skipped civil dates.
      // Do not also schedule materialized rows through the one-shot plugin.
      if (nativeRecurring && task.recurrence.trim().isNotEmpty) continue;
      final first = task.reminderAt!;
      final recurrence = task.recurrence.trim().toLowerCase();
      // R2 creates independent dated instances. A native repeat would compute
      // its first trigger from now and can fire before this occurrence exists.
      final datedInstance = task.dueAt != null || task.occurrenceKey != null;
      final firstCalendarDay = DateTime(first.year, first.month, first.day);
      final today = DateTime(now.year, now.month, now.day);
      final undatedFutureTemplate =
          !datedInstance && firstCalendarDay.isAfter(today);
      if (undatedFutureTemplate && recurrence.isNotEmpty) {
        // Notification repeat components derive their first fire from the
        // current wall-clock day, not the template activation day. Project a
        // bounded 14-day horizon as individual one-shots so the first reminder
        // cannot fire before the user's future start date.
        for (var offset = 0; offset < 14; offset++) {
          final day = DateTime(first.year, first.month, first.day + offset);
          if (!TaskRecurrence.occursOn(recurrence, day)) continue;
          final occurrence = DateTime(
            day.year,
            day.month,
            day.day,
            first.hour,
            first.minute,
          );
          if (!occurrence.isAfter(now)) continue;
          final occurrenceKey =
              '${day.year.toString().padLeft(4, '0')}'
              '${day.month.toString().padLeft(2, '0')}'
              '${day.day.toString().padLeft(2, '0')}';
          final key = jsonEncode([
            'task',
            task.id,
            'future-template',
            occurrenceKey,
          ]);
          validOneShots[key] = occurrence;
          candidates.add(
            _PlanNotice(
              id: 0,
              stableKey: key,
              date: occurrence,
              taskId: task.id,
              title: task.title,
              body: _text('Task reminder', '任务提醒'),
            ),
          );
        }
        continue;
      }
      if (recurrence.isEmpty || datedInstance) {
        final key = jsonEncode(['task', task.id, 'once']);
        validOneShots[key] = first;
        if (first.isAfter(now)) {
          candidates.add(
            _PlanNotice(
              id: 0,
              stableKey: key,
              date: first,
              taskId: task.id,
              title: task.title,
              body: _text('Task reminder', '任务提醒'),
            ),
          );
        }
        continue;
      }
      final daily = recurrence == TaskRecurrence.daily;
      for (final day in _recurrenceDays(recurrence)) {
        final date = _nextOccurrence(
          start: first.isAfter(now)
              ? first.subtract(const Duration(milliseconds: 1))
              : now,
          hour: first.hour,
          minute: first.minute,
          matches: (value) =>
              daily ||
              (day != null
                  ? recurrence.startsWith(TaskRecurrence.monthlyPrefix)
                        ? value.day == day
                        : value.weekday == day
                  : TaskRecurrence.occursOn(recurrence, value)),
        );
        if (date == null) continue;
        candidates.add(
          _PlanNotice(
            id: 0,
            stableKey: jsonEncode(['task', task.id, 'repeat', day ?? 'daily']),
            date: date,
            taskId: task.id,
            title: task.title,
            body: _text('Task reminder', '任务提醒'),
            repeat: daily
                ? DateTimeComponents.time
                : recurrence.startsWith(TaskRecurrence.monthlyPrefix)
                ? DateTimeComponents.dayOfMonthAndTime
                : DateTimeComponents.dayOfWeekAndTime,
          ),
        );
      }
    }
    for (final schedule in schedules) {
      if (!schedule.enabled) continue;
      for (final weekday in schedule.weekdays.toSet()) {
        if (weekday < 1 || weekday > 7) continue;
        final date = _nextOccurrence(
          start: now,
          hour: schedule.hour,
          minute: schedule.minute,
          matches: (day) => day.weekday == weekday,
        );
        if (date == null) continue;
        final task = schedule.taskId == null
            ? null
            : _findTask(tasks, schedule.taskId!);
        candidates.add(
          _PlanNotice(
            id: 0,
            stableKey: jsonEncode(['schedule', schedule.id, weekday]),
            date: date,
            taskId: schedule.taskId,
            title: task?.title ?? _text('Time to focus', '开始专注'),
            body: _text('Your planned focus time is here.', '到达计划专注时间。'),
            repeat: DateTimeComponents.dayOfWeekAndTime,
          ),
        );
      }
    }
    candidates.sort((a, b) => a.date.compareTo(b.date));
    final selected = candidates.take(_maxPlanNotifications).toList();
    final validKeys = <String>{
      ...validOneShots.keys,
      ...candidates.map((value) => value.stableKey!),
    };
    final identities = await _allocatePlanIds(selected, validKeys);
    final notices = selected
        .map((value) => value.withId(identities[value.stableKey]!))
        .toList();
    final selectedIds = notices.map((value) => value.id).toSet();
    final retainedDueIds = <int>{};
    for (final entry in owned.entries) {
      final value = entry.value as Map<String, dynamic>;
      final requested = validOneShots[value['key']];
      if (requested != null &&
          !requested.isAfter(now) &&
          value['repeat'] == null &&
          requested.millisecondsSinceEpoch == value['deadline']) {
        retainedDueIds.add(int.parse(entry.key));
      }
    }
    final cancelIds = previousIds.difference(retainedDueIds);
    // Prewrite ALL possible ownership before the first platform effect. A
    // crash after acceptance but before acknowledgement remains recoverable.
    await _store.transaction<void>((journal) {
      _ensureJournal(journal);
      final entries = journal['planOwned'] as Map<String, dynamic>;
      for (final id in cancelIds) {
        final value = entries.putIfAbsent(
          '$id',
          () => <String, dynamic>{},
        ) as Map<String, dynamic>;
        value['state'] = 'cancelling';
      }
      for (final notice in notices) {
        entries['${notice.id}'] = <String, dynamic>{
          'state': 'scheduling',
          'key': notice.stableKey,
          'deadline': notice.date.millisecondsSinceEpoch,
          'repeat': notice.repeat?.name,
        };
      }
    });
    for (final id in cancelIds) {
      try {
        await _plugin.cancel(id: id);
        if (!selectedIds.contains(id)) {
          await _store.transaction<void>((journal) {
            _ensureJournal(journal);
            (journal['planOwned'] as Map<String, dynamic>).remove('$id');
          });
        }
      } on Object catch (error) {
        _reportFailure('plan-cancel:$id', error);
        // The prewritten ownership is intentionally retained for next sync.
      }
    }
    for (final notice in notices) {
      try {
        await _schedulePlanReminder(notice);
        await _setPlanOwnerState(notice.id, 'scheduled');
      } on Object catch (error) {
        _reportFailure('plan-schedule:${notice.id}', error);
        try {
          await _setPlanOwnerState(notice.id, 'uncertain');
        } on Object {
          /* Prewrite still owns it. */
        }
      }
    }
    _planIds = await _store.transaction<Set<int>>((journal) {
      _ensureJournal(journal);
      return (journal['planOwned'] as Map<String, dynamic>).keys
          .map(int.parse)
          .toSet();
    });
    if (!await prefs.setStringList(
      _planIdsPrefsKey,
      _planIds.map((id) => '$id').toList(),
    )) {
      throw StateError(
        'Cannot persist legacy plan index; canonical ownership remains in the journal',
      );
    }
  });

  Future<void> _setPlanOwnerState(int id, String state) =>
      _store.transaction<void>((journal) {
        _ensureJournal(journal);
        final value =
            (journal['planOwned'] as Map<String, dynamic>)['$id']
                as Map<String, dynamic>?;
        if (value != null) value['state'] = state;
      });

  List<int?> _recurrenceDays(String recurrence) {
    if (recurrence == TaskRecurrence.daily) return const <int?>[null];
    if (recurrence == TaskRecurrence.weekdays) {
      return const <int?>[1, 2, 3, 4, 5];
    }
    final monthly = recurrence.startsWith(TaskRecurrence.monthlyPrefix);
    final input = monthly
        ? recurrence.substring(TaskRecurrence.monthlyPrefix.length)
        : recurrence.startsWith(TaskRecurrence.weeklyPrefix)
        ? recurrence.substring(TaskRecurrence.weeklyPrefix.length)
        : recurrence;
    return input
        .split(',')
        .map(int.tryParse)
        .whereType<int>()
        .where((day) => day >= 1 && day <= (monthly ? 31 : 7))
        .toSet()
        .toList();
  }

  DateTime? _nextOccurrence({
    required DateTime start,
    required int hour,
    required int minute,
    required bool Function(DateTime) matches,
  }) {
    for (var offset = 0; offset < 370; offset++) {
      final day = DateTime(start.year, start.month, start.day + offset);
      if (!matches(day)) continue;
      final candidate = DateTime(day.year, day.month, day.day, hour, minute);
      if (candidate.isAfter(start)) return candidate;
    }
    return null;
  }

  Future<void> _schedulePlanReminder(_PlanNotice notice) =>
      _plugin.zonedSchedule(
        id: notice.id,
        title: notice.title,
        body: notice.body,
        scheduledDate: tz.TZDateTime.from(notice.date, tz.local),
        payload: jsonEncode({
          'kind': ReminderIntentKind.showFocus.name,
          if (notice.taskId != null) 'taskId': notice.taskId,
        }),
        matchDateTimeComponents: notice.repeat,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'lumen_plans',
            _text('Focus plans', '专注计划'),
            channelDescription: _text('Scheduled focus reminders', '定时专注提醒'),
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        androidScheduleMode: _permissions.exactAlarms == true
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );

  Future<void> _restorePlanIds() async {
    final prefs = await SharedPreferences.getInstance();
    _planIds = (prefs.getStringList(_planIdsPrefsKey) ?? const <String>[])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
  }

  FocusTask? _findTask(List<FocusTask> tasks, String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  String _text(String english, String chinese) {
    try {
      return _locale().toLowerCase().startsWith('zh') ? chinese : english;
    } on Object {
      return english;
    }
  }

  Future<void> _serialize(Future<void> Function() operation) {
    final result = Completer<void>();
    _queue = _queue.then((_) async {
      try {
        await operation();
        result.complete();
      } on Object catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  void dispose() {
    _foregroundCache?.dispose();
    unawaited(_intentController.close());
  }

  Future<Map<String, int>> _allocatePlanIds(
    List<_PlanNotice> selected,
    Set<String> validKeys,
  ) => _store.transaction<Map<String, int>>((journal) {
    _ensureJournal(journal);
    final identities = journal['planIdentities'] as Map<String, dynamic>;
    // Rules absent from source were cancelled above. Forget only their lookup,
    // never recycle the numeric sequence, so a late old intent cannot collide.
    identities.removeWhere((key, value) => !validKeys.contains(key));
    var next = journal['nextPlanNotificationId'] as int;
    final result = <String, int>{};
    for (final notice in selected) {
      final key = notice.stableKey!;
      final existing = identities[key];
      if (existing != null) {
        result[key] = existing as int;
        continue;
      }
      if (next < _firstPlanNotificationId || next >= _planNotificationIdLimit) {
        throw StateError('Plan notification identity space exhausted');
      }
      identities[key] = next;
      result[key] = next++;
    }
    journal['nextPlanNotificationId'] = next;
    return result;
  });
}

class _PlanNotice {
  const _PlanNotice({
    required this.id,
    required this.date,
    required this.title,
    required this.body,
    this.taskId,
    this.repeat,
    this.stableKey,
  });
  final int id;
  final DateTime date;
  final String title, body;
  final String? taskId, stableKey;
  final DateTimeComponents? repeat;
  _PlanNotice withId(int value) => _PlanNotice(
    id: value,
    date: date,
    title: title,
    body: body,
    taskId: taskId,
    repeat: repeat,
    stableKey: stableKey,
  );
}

final remindersProvider = Provider<ReminderService>((ref) {
  final service = ReminderService(
    locale: () => resolveReminderLocale(
      savedLocale: ref.read(settingsProvider).locale,
      systemLocales: WidgetsBinding.instance.platformDispatcher.locales,
    ),
    alertSound: () => ref.read(settingsProvider).alertSound,
    vibration: () => ref.read(settingsProvider).vibration,
    displayMode: () => ref.read(settingsProvider).androidTimerDisplay.name,
  );
  ref.onDispose(service.dispose);
  return service;
});
