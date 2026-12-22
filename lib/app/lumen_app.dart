import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/liquid_glass.dart';

import '../core/reminders.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../features/timer/providers/timer_provider.dart';
import '../features/settings/providers/backup_service.dart';
import '../features/settings/providers/update_provider.dart';
import '../features/wallpaper/view/wallpaper_layer.dart';
import '../l10n/generated/app_localizations.dart';
import 'router.dart';
import 'settings.dart';
import 'theme.dart';
import 'recovery_guard.dart';

class LumenApp extends ConsumerStatefulWidget {
  const LumenApp({super.key});

  @override
  ConsumerState<LumenApp> createState() => _LumenAppState();
}

class _LumenAppState extends ConsumerState<LumenApp>
    with WidgetsBindingObserver {
  StreamSubscription<ReminderIntent>? _reminderSubscription;
  bool _syncQueued = false;
  Future<void> _resumeQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(
      tasksProvider,
      (_, _) => _queuePlans(),
      fireImmediately: true,
    );
    ref.listenManual(
      recurringSeriesProvider,
      (_, _) => _queuePlans(),
      fireImmediately: true,
    );
    ref.listenManual(
      recurrenceExceptionsProvider,
      (_, _) => _queuePlans(),
      fireImmediately: true,
    );
    ref.listenManual(
      schedulesProvider,
      (_, _) => _queuePlans(),
      fireImmediately: true,
    );
    ref.listenManual(
      settingsProvider.select(
        (value) => (value.locale, value.alertSound, value.vibration),
      ),
      (_, _) {
        _queuePlans();
        unawaited(_resumeReminders());
      },
    );
    ref.listenManual(
      settingsProvider.select((value) => value.androidTimerDisplay),
      (_, _) => unawaited(_resumeReminders()),
    );
    ref.listenManual(backupMutationInProgressProvider, (previous, next) {
      if (!next) {
        _queuePlans();
        unawaited(_resumeReminders());
      }
    });
    ref
        .read(dailyRecurrenceCoordinatorProvider)
        .start(rollover: _rolloverDailyTasks);
    WidgetsBinding.instance.addPostFrameCallback((_) => _connectReminders());
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdates());
  }

  /// Silent, throttled update check. Never blocks startup and never surfaces
  /// errors: the user can always check manually from About.
  void _checkForUpdates() {
    if (!mounted) return;
    unawaited(ref.read(updateProvider.notifier).checkSilently());
  }

  Future<void> _connectReminders() async {
    if (!mounted) return;
    try {
      final reminders = ref.read(remindersProvider);
      _reminderSubscription = reminders.intents.listen(
        (intent) => unawaited(_onReminder(intent)),
      );
      await reminders.initialize();
      if (!mounted) return;
      final launch = reminders.launchIntent;
      reminders.takeLaunchIntent();
      if (launch != null) await _onReminder(launch);
    } on Object catch (error) {
      debugPrint('Reminder bootstrap: $error');
    } finally {
      if (mounted) await _resumeReminders();
    }
  }

  void _queuePlans() {
    if (_syncQueued || !mounted || ref.read(backupMutationInProgressProvider)) {
      return;
    }
    _syncQueued = true;
    Future.microtask(() async {
      _syncQueued = false;
      if (!mounted || ref.read(backupMutationInProgressProvider)) return;
      try {
        await ref.read(backupServiceProvider).withStableData(() async {
          if (!mounted || ref.read(backupMutationInProgressProvider)) return;
          // Streams trigger this work but are not authoritative snapshots:
          // their old AsyncData can arrive after an import gate reopens.
          final fresh = await ref.read(repositoryProvider).readPlanState();
          if (!mounted || ref.read(backupMutationInProgressProvider)) return;
          await ref
              .read(remindersProvider)
              .syncPlans(
                tasks: fresh.tasks,
                schedules: fresh.schedules,
                recurringTemplates: [
                  for (final series in fresh.recurringSeries) series.template,
                ],
                excludedOccurrences: {
                  for (final series in fresh.recurringSeries)
                    series.seriesId: series.excludedDates.toSet(),
                },
                disabledSeries: {
                  for (final series in fresh.recurringSeries)
                    if (!series.enabled) series.seriesId,
                },
              );
        });
      } on Object catch (error) {
        debugPrint('Reminder synchronization: $error');
      }
    });
  }

  Future<void> _onReminder(ReminderIntent intent) async {
    if (!mounted || ref.read(backupMutationInProgressProvider)) return;
    final timer = ref.read(timerProvider.notifier);
    final reminders = ref.read(remindersProvider);
    try {
      switch (intent.kind) {
        case ReminderIntentKind.pause:
        case ReminderIntentKind.resume:
          final sessionId = intent.sessionId;
          if (sessionId == null ||
              intent.sourceRevision == null ||
              intent.deadline == null ||
              ref.read(timerProvider).sessionId != sessionId) {
            return;
          }
          // The guard executes inside the timer queue. A check followed by a
          // generic toggle would leave a race with an auto-started next phase.
          await timer.toggleForSession(
            sessionId,
            pause: intent.kind == ReminderIntentKind.pause,
            expectedControlGeneration: intent.sourceRevision,
            expectedDeadline: intent.deadline,
            guard: () => reminders.canHandleTimerIntent(
              intent,
              currentSessionId: sessionId,
            ),
          );
        case ReminderIntentKind.expired:
          final current = ref.read(timerProvider);
          if (intent.sessionId != null &&
              current.sessionId == intent.sessionId &&
              intent.sourceRevision == current.controlGeneration &&
              intent.deadline?.millisecondsSinceEpoch ==
                  (current.endAt ?? current.originalDeadline)
                      ?.millisecondsSinceEpoch) {
            await timer.reconcile();
          }
          // A response can open the current focus view, but an old countdown
          // event never reconciles or toggles a different session.
          if (mounted &&
              intent.origin == ReminderIntentOrigin.notificationResponse) {
            ref.read(routerProvider).go('/focus');
          }
        case ReminderIntentKind.showFocus:
          await timer.reconcile();
          if (!mounted || ref.read(backupMutationInProgressProvider)) return;
          var taskId = intent.taskId;
          if (intent.seriesId != null &&
              intent.occurrenceKey != null &&
              ref.read(timerProvider).status == TimerStatus.idle) {
            final day = DateTime.tryParse(intent.occurrenceKey!);
            if (day != null &&
                RegExp(r'^\d{4}-\d{2}-\d{2}$')
                    .hasMatch(intent.occurrenceKey!) &&
                day.toIso8601String().startsWith(intent.occurrenceKey!)) {
              final occurrence = await ref
                  .read(backupServiceProvider)
                  .withStableData(
                    () => ref
                        .read(repositoryProvider)
                        .ensureSeriesOccurrenceForDay(intent.seriesId!, day),
                  );
              taskId = occurrence?.id;
              if (occurrence != null && mounted) ref.invalidate(tasksProvider);
            }
          }
          if (taskId != null &&
              ref.read(timerProvider).status == TimerStatus.idle) {
            await ref.read(tasksProvider.future);
            if (!mounted || ref.read(backupMutationInProgressProvider)) return;
            await timer.selectTask(taskId);
          }
          if (mounted) ref.read(routerProvider).go('/focus');
      }
    } on Object catch (error) {
      debugPrint('Reminder action: $error');
    }
  }

  Future<void> _rolloverDailyTasks(DateTime _) =>
      ref.read(backupServiceProvider).withStableData(() async {
        if (!mounted || ref.read(backupMutationInProgressProvider)) return;
        try {
          await ref.read(timerProvider.notifier).reconcile();
        } on Object catch (error) {
          debugPrint('Daily task timer recovery: $error');
        }
        if (!mounted || ref.read(backupMutationInProgressProvider)) return;
        final now = ref.read(calendarClockProvider)();
        await ref.read(repositoryProvider).rolloverRecurringTasks(now: now);
        if (mounted) {
          await ref
              .read(timerProvider.notifier)
              .refreshTaskOccurrenceForDay(now);
        }
      });

  Future<void> _refreshDailyTaskRollover() async {
    if (!mounted) return;
    try {
      await ref
          .read(dailyRecurrenceCoordinatorProvider)
          .refresh(rollover: _rolloverDailyTasks);
    } on Object catch (error) {
      debugPrint('Daily task rollover: $error');
    }
  }

  Future<void> _resumeReminders() {
    final next = _resumeQueue.then((_) async {
      if (!mounted || ref.read(backupMutationInProgressProvider)) return;
      // An external permission IPC failure cannot skip local time recovery.
      try {
        await ref.read(remindersProvider).refreshPermissions();
      } on Object catch (error) {
        debugPrint('Reminder permission refresh: $error');
      } finally {
        if (mounted && !ref.read(backupMutationInProgressProvider)) {
          await _refreshDailyTaskRollover();
          _queuePlans();
        }
      }
    });
    _resumeQueue = next.catchError((Object error) {
      debugPrint('Reminder lifecycle refresh: $error');
    });
    return _resumeQueue;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_resumeReminders());
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (ref.read(settingsProvider).locale == null) {
      _queuePlans();
      unawaited(_resumeReminders());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reminderSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(
      settingsProvider.select(
        (value) => (
          mode: value.themeMode,
          locale: value.locale,
          onboarded: value.onboarded,
        ),
      ),
    );
    final isBreak = ref.watch(
      timerProvider.select((value) => value.phase != TimerPhase.focus),
    );
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(routerProvider),
      locale: settings.locale == null ? null : Locale(settings.locale!),
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: lumenTheme(null, isBreak, ThemeMode.light),
      darkTheme: lumenTheme(null, isBreak, ThemeMode.dark),
      themeMode: settings.mode,
      builder: (context, child) => AppHapticsScope(
        haptics: AppHaptics(() => ref.read(settingsProvider).vibration),
        child: _GlassHost(
          child: RecoveryGuard(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!settings.onboarded)
                  Positioned.fill(
                    key: const ValueKey('welcome-wallpaper'),
                    child: const WallpaperLayer(
                      isBreak: false,
                      monetOnly: true,
                    ),
                  ),
                Material(
                  key: const ValueKey('router-layer'),
                  type: MaterialType.transparency,
                  child: child!,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassHost extends ConsumerWidget {
  const _GlassHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (quality, strength) = ref.watch(
      settingsProvider.select((s) => (s.glassQuality, s.glassStrength)),
    );
    final enabled = quality != GlassQuality.off;
    return LiquidGlassScope(
      enabled: enabled,
      quality: quality == GlassQuality.ultra
          ? LiquidGlassQuality.ultra
          : LiquidGlassQuality.standard,
      strength: strength,
      child: LiquidGlassHost(enabled: enabled, child: child),
    );
  }
}

class LumenStartupFailure extends StatelessWidget {
  const LumenStartupFailure({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    theme: lumenTheme(null, false, ThemeMode.dark),
    home: Builder(
      builder: (context) {
        final copy = AppLocalizations.of(context);
        return ColoredBox(
          color: nightInk,
          child: Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.timer_off_outlined, size: 40),
                    const SizedBox(height: 15),
                    Text(
                      copy.startupTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(copy.startupDescription, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
