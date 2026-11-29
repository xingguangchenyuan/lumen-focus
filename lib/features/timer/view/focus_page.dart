import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../../../core/reminders.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../sounds/providers/sound_provider.dart';
import '../../tasks/task_utils.dart';
import '../../sounds/view/sound_sheet.dart';
import '../providers/timer_provider.dart';
import '../widgets/focus_reflection.dart';
import '../widgets/hold_to_abandon.dart';
import '../widgets/timer_dial.dart';
import 'settlement_sheet.dart';

/// Integration/widget tests can suppress audio, system chrome and wakelock.
final timerUiEffectsEnabledProvider = Provider<bool>((ref) => true);

class FocusPage extends ConsumerStatefulWidget {
  const FocusPage({super.key});

  @override
  ConsumerState<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends ConsumerState<FocusPage>
    with WidgetsBindingObserver {
  bool _showingSettlement = false;
  DateTime _lastInteraction = DateTime.now();
  int _lastShiftMinute = -1;
  Offset _clockOffset = Offset.zero;
  final GlobalKey _dialHitRegionKey = GlobalKey();
  DateTime? _lastTapAt;
  Offset? _lastTapPosition;
  Timer? _burnInTimer;
  String? _playedCompletion;
  String? _announcingCompletion;
  late final bool _uiEffectsEnabled;

  @override
  void initState() {
    super.initState();
    _uiEffectsEnabled = ref.read(timerUiEffectsEnabledProvider);
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(timerProvider, _onTimerChanged, fireImmediately: true);
    ref.listenManual(settingsProvider, (previous, next) {
      _syncImmersion(ref.read(timerProvider).immersive, next.immersiveWakelock);
    });
    _burnInTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || !ref.read(timerProvider).immersive) return;
      final now = DateTime.now();
      final idle = now.difference(_lastInteraction);
      final minute = idle.inSeconds < 30 ? -1 : (idle.inSeconds - 30) ~/ 60;
      if (minute == _lastShiftMinute) return;
      _lastShiftMinute = minute;
      const positions = [
        Offset(0, 0),
        Offset(5, -4),
        Offset(-5, 3),
        Offset(3, 5),
        Offset(-4, -3),
      ];
      setState(
        () => _clockOffset = minute < 0
            ? Offset.zero
            : positions[(minute + 1) % positions.length],
      );
    });
  }

  void _onTimerChanged(TimerState? previous, TimerState next) {
    if (ref.read(timerUiEffectsEnabledProvider) &&
        (previous?.phase != next.phase || previous?.status != next.status)) {
      unawaited(
        ref
            .read(soundProvider.notifier)
            .syncPlayback(
              next.phase != TimerPhase.focus,
              isRunning: next.status == TimerStatus.running,
            ),
      );
    }
    if (previous?.immersive != next.immersive) {
      _lastInteraction = DateTime.now();
      _lastShiftMinute = -1;
      _syncImmersion(
        next.immersive,
        ref.read(settingsProvider).immersiveWakelock,
      );
    }
    if (next.status == TimerStatus.idle &&
        previous?.status != TimerStatus.idle &&
        next.taskId != null) {
      final selected = ref
          .read(tasksProvider)
          .value
          ?.where((task) => task.id == next.taskId)
          .firstOrNull;
      if (selected != null && selected.recurrence.trim().isNotEmpty) {
        unawaited(
          ref
              .read(timerProvider.notifier)
              .refreshTaskOccurrenceForDay(ref.read(activeCivilDayProvider)),
        );
      }
    }
    _maybeAnnounce(next.lastCompletion ?? next.pendingCompletion);
    if (next.settlementPending && !_showingSettlement) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showSettlement());
    }
  }

  void _maybeAnnounce(TimerCompletion? completion) {
    if (completion == null ||
        !completion.completed ||
        _playedCompletion == completion.id ||
        _announcingCompletion == completion.id) {
      return;
    }
    unawaited(_announceCompletion(completion));
  }

  Future<void> _announceCompletion(TimerCompletion completion) async {
    if (!_uiEffectsEnabled ||
        !mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _announcingCompletion = completion.id;
    try {
      // The durable delivery authority owns the decision. Notification permission
      // says nothing about whether an overdue OS-owned alert has been delivered.
      final claimed = await ref
          .read(remindersProvider)
          .claimForegroundCompletion(
            sessionId: completion.id,
            deadline: completion.endedAt,
            phase: completion.phase,
          );
      if (!mounted) return;
      if (claimed &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        final settings = ref.read(settingsProvider);
        if (settings.vibration) context.haptics.heavyImpact();
        await ref.read(soundProvider.notifier).playAlert(settings.alertSound);
      }
      _playedCompletion = completion.id;
    } catch (_) {
      // A failed authority write is retryable on the next reconciliation.
    } finally {
      _announcingCompletion = null;
    }
  }

  Future<void> _reconcileOnResume() async {
    await ref.read(timerProvider.notifier).reconcile();
    if (!mounted) return;
    final timer = ref.read(timerProvider);
    _maybeAnnounce(timer.lastCompletion ?? timer.pendingCompletion);
  }

  Future<void> _syncImmersion(bool immersive, bool keepAwake) async {
    if (!_uiEffectsEnabled) return;
    try {
      await WakelockPlus.toggle(enable: immersive && keepAwake);
      await SystemChrome.setEnabledSystemUIMode(
        immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } catch (_) {
      // Unsupported desktop/test platforms still retain all timer behavior.
    }
  }

  void _interact() {
    _lastInteraction = DateTime.now();
    _lastShiftMinute = -1;
    if (_clockOffset != Offset.zero) setState(() => _clockOffset = Offset.zero);
  }

  Future<void> _showSettlement({bool force = false}) async {
    if (!mounted ||
        _showingSettlement ||
        (!ref.read(timerProvider).settlementPending && !force)) {
      return;
    }
    _showingSettlement = true;
    await showSettlementSheet(context);
    if (mounted) await ref.read(timerProvider.notifier).dismissSettlement();
    _showingSettlement = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_reconcileOnResume());
      final timer = ref.read(timerProvider);
      _syncImmersion(
        timer.immersive,
        ref.read(settingsProvider).immersiveWakelock,
      );
    }
  }

  @override
  void dispose() {
    _burnInTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_syncImmersion(false, false));
    super.dispose();
  }

  Future<void> _toggle() async {
    final settings = ref.read(settingsProvider);
    if (settings.vibration) context.haptics.mediumImpact();
    final accepted = await ref.read(timerProvider.notifier).toggle();
    if (!accepted && mounted) {
      final timer = ref.read(timerProvider);
      if (timer.status == TimerStatus.finished) {
        await _showSettlement(force: true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              settings.strictMode && timer.phase == TimerPhase.focus
                  ? context.l10n.copyfdb2098a12
                  : context.l10n.copye5f2ae771e,
            ),
          ),
        );
      }
    }
  }

  void _onBackgroundPointerUp(PointerUpEvent event) {
    final renderObject = _dialHitRegionKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      _lastTapAt = null;
      _lastTapPosition = null;
      return;
    }
    final origin = renderObject.localToGlobal(Offset.zero);
    final dialBounds = origin & renderObject.size;
    if (!dialBounds.contains(event.position)) {
      _lastTapAt = null;
      _lastTapPosition = null;
      return;
    }
    final now = DateTime.now();
    final previousAt = _lastTapAt;
    final previousPosition = _lastTapPosition;
    if (previousAt != null &&
        previousPosition != null &&
        now.difference(previousAt) <= const Duration(milliseconds: 320) &&
        (event.position - previousPosition).distance <= 48) {
      _lastTapAt = null;
      _lastTapPosition = null;
      _toggleImmersion();
      return;
    }
    _lastTapAt = now;
    _lastTapPosition = event.position;
  }

  void _toggleImmersion() {
    final timer = ref.read(timerProvider);
    unawaited(ref.read(timerProvider.notifier).setImmersive(!timer.immersive));
  }

  Future<void> _selectTask() => showGlassSheet<void>(
    context,
    builder: (sheetContext) {
      return Consumer(
        builder: (context, ref, _) {
          final asyncTasks = ref.watch(tasksProvider);
          final selected = ref.watch(timerProvider);
          final allTasks = asyncTasks.value ?? <FocusTask>[];
          final day = ref.watch(activeCivilDayProvider);
          final todayIds = filterTasks(
            allTasks,
            TaskBucket.today,
            day,
            now: day,
          ).map((task) => task.id).toSet();
          final tasks = allTasks
              .where(
                (task) =>
                    !task.isCompleted &&
                    task.parentId == null &&
                    (task.recurrence.trim().isEmpty ||
                        todayIds.contains(task.id)),
              )
              .toList();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .65,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                    child: Text(
                      context.l10n.copy72dc23f319,
                      style: TextStyle(
                        color: context.fg,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (selected.status != TimerStatus.idle)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                      child: Text(
                        context.l10n.copy799671ea63,
                        style: TextStyle(color: context.muted),
                      ),
                    ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        ListTile(
                          minTileHeight: 60,
                          leading: const Icon(Icons.blur_circular_rounded),
                          title: Text(context.l10n.copy7eb94f2df2),
                          subtitle: Text(context.l10n.copy6e509e2eca),
                          trailing: selected.taskId == null
                              ? Icon(Icons.check_rounded, color: context.accent)
                              : null,
                          enabled: selected.status == TimerStatus.idle,
                          onTap: () async {
                            if (await ref
                                    .read(timerProvider.notifier)
                                    .selectTask(null) &&
                                sheetContext.mounted) {
                              Navigator.pop(sheetContext);
                            }
                          },
                        ),
                        if (asyncTasks.isLoading)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        if (asyncTasks.hasError)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(context.l10n.copydf8ae214ff),
                          ),
                        for (final task in tasks)
                          ListTile(
                            minTileHeight: 64,
                            leading: Icon(
                              Icons.radio_button_unchecked_rounded,
                              color: context.muted,
                            ),
                            title: Text(
                              task.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              context.l10n.messageac699eb3(
                                (task.completedPomodoros).toString(),
                                (task.estimatedPomodoros).toString(),
                              ),
                            ),
                            trailing: selected.taskId == task.id
                                ? Icon(
                                    Icons.check_rounded,
                                    color: context.accent,
                                  )
                                : null,
                            enabled: selected.status == TimerStatus.idle,
                            onTap: () async {
                              if (await ref
                                      .read(timerProvider.notifier)
                                      .selectTask(task.id) &&
                                  sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                            },
                          ),
                        if (tasks.isEmpty && !asyncTasks.isLoading)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              context.l10n.copy37951fea78,
                              style: TextStyle(color: context.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(timerProvider);
    final settings = ref.watch(settingsProvider);
    final sessions = ref.watch(sessionsProvider).value ?? <FocusSession>[];
    final goals = ref.watch(goalsProvider).value ?? <FocusGoal>[];
    final tasks = ref.watch(tasksProvider).value ?? <FocusTask>[];
    final now = DateTime.now();
    final today = sessions
        .where(
          (item) =>
              item.completed &&
              item.phase == TimerPhase.focus &&
              item.endedAt.year == now.year &&
              item.endedAt.month == now.month &&
              item.endedAt.day == now.day,
        )
        .length;
    final target =
        goals
            .where(
              (goal) => goal.enabled && goal.kind == GoalKind.dailyPomodoros,
            )
            .firstOrNull
            ?.target ??
        8;
    final task = tasks.where((task) => task.id == timer.taskId).firstOrNull;
    final title = task?.title ?? timer.taskTitle ?? context.l10n.copy7eb94f2df2;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    Widget dial({bool immersive = false}) => TimerDial(
      state: timer,
      now: ref.read(timerClockProvider),
      onExpired: () => unawaited(ref.read(timerProvider.notifier).reconcile()),
      onMinutesChanged: (minutes) =>
          unawaited(ref.read(timerProvider.notifier).adjustMinutes(minutes)),
      onPhaseChanged: (phase) =>
          unawaited(ref.read(timerProvider.notifier).setPhase(phase)),
      onSecond: () {
        if (ref.read(timerUiEffectsEnabledProvider)) {
          unawaited(ref.read(soundProvider.notifier).tick());
        }
      },
      fontStyle: settings.fontStyle,
      ringStyle: immersive ? 'digits' : settings.ringStyle,
      showSeconds: settings.showSeconds,
      vibration: settings.vibration,
      immersive: immersive,
    );

    return Listener(
      onPointerDown: (_) => _interact(),
      onPointerUp: _onBackgroundPointerUp,
      child: SafeArea(
        bottom: false,
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: reducedMotion ? 0 : 300),
          child: timer.immersive
              ? Semantics(
                  label: context.l10n.copyc5b437fca0,
                  onTap: _toggleImmersion,
                  child: Center(
                    key: const Key('immersive-clock'),
                    child: AnimatedContainer(
                      duration: Duration(
                        milliseconds: reducedMotion ? 0 : 1500,
                      ),
                      curve: Curves.easeInOut,
                      transform: Matrix4.translationValues(
                        _clockOffset.dx,
                        _clockOffset.dy,
                        0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            key: _dialHitRegionKey,
                            dimension: math.min(
                              MediaQuery.sizeOf(context).width * .88,
                              math.min(
                                500.0,
                                MediaQuery.sizeOf(context).height - 130,
                              ),
                            ),
                            child: dial(immersive: true),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              title,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: context.muted,
                                fontSize: 16,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final wide =
                        constraints.maxWidth >= 800 &&
                        constraints.maxHeight >= 430;
                    return Column(
                      key: const Key('focus-content'),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 20, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: GlassCard(
                                    onTap: () => context.go('/stats'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons
                                                .local_fire_department_outlined,
                                            color: context.accent,
                                            size: 19,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            context.l10n.copy94f8b248f3,
                                            style: TextStyle(
                                              color: context.muted,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(width: 9),
                                          Text(
                                            '$today / $target',
                                            style: TextStyle(
                                              color: context.fg,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: context.l10n.copyf58ab13f88,
                                onPressed: () => showSoundSheet(context),
                                icon: Icon(
                                  Icons.graphic_eq_rounded,
                                  color: context.muted,
                                  size: 23,
                                ),
                              ),
                              IconButton(
                                key: const Key('immersion-button'),
                                tooltip: context.l10n.copy5d6b3bf559,
                                onPressed: _toggleImmersion,
                                icon: Icon(
                                  Icons.fullscreen_rounded,
                                  color: context.muted,
                                  size: 25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (timer.error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: GlassCard(
                              padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    size: 18,
                                    color: Color(0xffffcba8),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      context.l10n.copy71fc12ed9f,
                                      style: TextStyle(
                                        color: context.fg,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => ref
                                        .read(timerProvider.notifier)
                                        .reconcile(),
                                    child: Text(context.l10n.copy2cd6945de5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: wide
                              ? _wideLayout(
                                  context,
                                  timer,
                                  settings,
                                  title,
                                  task,
                                  dial(),
                                )
                              : _portraitLayout(
                                  context,
                                  timer,
                                  settings,
                                  title,
                                  task,
                                  dial(),
                                ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _taskPill(BuildContext context, String title, FocusTask? task) =>
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: GlassCard(
          onTap: _selectTask,
          padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.trip_origin_rounded, color: context.accent, size: 17),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.fg, fontSize: 13),
                ),
              ),
              if (task != null) ...[
                const SizedBox(width: 10),
                Text(
                  '${task.completedPomodoros}/${task.estimatedPomodoros}',
                  style: TextStyle(color: context.muted, fontSize: 11),
                ),
              ],
              const SizedBox(width: 6),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: context.muted,
                size: 18,
              ),
            ],
          ),
        ),
      );

  Widget _phases(BuildContext context, TimerState timer) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Row(
      children: [
        for (final phase in TimerPhase.values)
          Expanded(
            child: TextButton(
              key: ValueKey('phase-${phase.name}'),
              onPressed: timer.status == TimerStatus.idle
                  ? () => ref.read(timerProvider.notifier).setPhase(phase)
                  : null,
              style: TextButton.styleFrom(
                foregroundColor: timer.phase == phase
                    ? context.fg
                    : context.muted,
                disabledForegroundColor: timer.phase == phase
                    ? context.fg
                    : context.muted.withValues(alpha: .5),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 5),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 140,
                    ),
                    curve: Curves.easeOutCubic,
                    style: TextStyle(
                      color: timer.phase == phase ? context.fg : context.muted,
                      fontSize: 12,
                      fontWeight: timer.phase == phase
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(switch (phase) {
                        TimerPhase.focus => context.l10n.tabFocus,
                        TimerPhase.shortBreak => context.l10n.copya2de87bb3b,
                        TimerPhase.longBreak => context.l10n.copyc8fd541c14,
                      }, maxLines: 1),
                    ),
                  ),
                  const SizedBox(height: 5),
                  AnimatedContainer(
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 150,
                    ),
                    curve: Curves.easeOutCubic,
                    width: timer.phase == phase ? 14 : 0,
                    height: 2,
                    decoration: BoxDecoration(
                      color: context.accent,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _rounds(BuildContext context, TimerState timer, AppSettings settings) {
    final interval = settings.longBreakEvery.clamp(1, 12);
    final rounds = timer.completedRounds % interval;
    final completed = rounds == 0 && timer.completedRounds > 0
        ? interval
        : rounds;
    return Semantics(
      label: context.l10n.message660c076a(
        (completed).toString(),
        (interval).toString(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < interval; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < completed
                    ? context.accent
                    : context.fg.withValues(alpha: .16),
              ),
            ),
        ],
      ),
    );
  }

  Widget _controls(
    BuildContext context,
    TimerState timer,
    AppSettings settings,
  ) {
    final running = timer.status == TimerStatus.running;
    final finished = timer.status == TimerStatus.finished;
    final label = finished
        ? context.l10n.copy95d83892f4
        : running
        ? context.l10n.copyf55ca3af76
        : timer.status == TimerStatus.paused
        ? context.l10n.copyf176dbf414
        : timer.phase == TimerPhase.focus
        ? context.l10n.copy2a9831884b
        : context.l10n.copy22472c965a;
    final strict =
        running && timer.phase == TimerPhase.focus && settings.strictMode;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 350),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          HoldToAbandon(
            enabled: timer.isActive,
            vibration: settings.vibration,
            onConfirmed: () => ref.read(timerProvider.notifier).abandon(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: SizedBox(
              height: 58,
              child: FilledButton(
                key: const Key('timer-main-button'),
                onPressed: finished
                    ? () => _showSettlement(force: true)
                    : _toggle,
                style: FilledButton.styleFrom(
                  backgroundColor: context.accent,
                  foregroundColor: const Color(0xff1b2445),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Icon(
                        finished
                            ? Icons.check_rounded
                            : strict
                            ? Icons.lock_outline_rounded
                            : running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        key: ValueKey('$running-$finished-$strict'),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 64,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('timer-skip-button'),
                  tooltip: context.l10n.copy6273bc500f,
                  onPressed: finished
                      ? null
                      : () {
                          if (settings.vibration) {
                            context.haptics.selectionClick();
                          }
                          ref.read(timerProvider.notifier).skip();
                        },
                  icon: Icon(
                    Icons.skip_next_rounded,
                    color: finished
                        ? context.muted.withValues(alpha: .35)
                        : context.muted,
                  ),
                ),
                Text(
                  context.l10n.copy114a0e5d88,
                  style: TextStyle(color: context.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _portraitLayout(
    BuildContext context,
    TimerState timer,
    AppSettings settings,
    String title,
    FocusTask? task,
    Widget dial,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final size = math.min(
        constraints.maxWidth * .84,
        (constraints.maxHeight - 280).clamp(240.0, 430.0),
      );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - 34),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _taskPill(context, title, task),
              const SizedBox(height: 12),
              _phases(context, timer),
              const SizedBox(height: 6),
              SizedBox.square(
                key: _dialHitRegionKey,
                dimension: size,
                child: dial,
              ),
              const SizedBox(height: 18),
              _rounds(context, timer, settings),
              const SizedBox(height: 28),
              _controls(context, timer, settings),
              const SizedBox(height: 12),
              Text(
                timer.status == TimerStatus.idle
                    ? context.l10n.copy6fb15c0897
                    : context.l10n.copyfe1b91e1b6,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.muted.withValues(alpha: .65),
                  fontSize: 10,
                  letterSpacing: .4,
                ),
              ),
              const SizedBox(height: 24),
              const FocusReflection(),
            ],
          ),
        ),
      );
    },
  );

  Widget _wideLayout(
    BuildContext context,
    TimerState timer,
    AppSettings settings,
    String title,
    FocusTask? task,
    Widget dial,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(56, 0, 56, 24),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.copy9b93121dbf,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.fg,
                    fontSize: 28,
                    height: 1.25,
                    fontWeight: FontWeight.w300,
                  ),
                ),
                const SizedBox(height: 28),
                _taskPill(context, title, task),
                const SizedBox(height: 24),
                _phases(context, timer),
                const SizedBox(height: 20),
                _controls(context, timer, settings),
              ],
            ),
          ),
        ),
        const SizedBox(width: 42),
        Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: AspectRatio(
                  key: _dialHitRegionKey,
                  aspectRatio: 1,
                  child: dial,
                ),
              ),
              const SizedBox(height: 16),
              _rounds(context, timer, settings),
              const SizedBox(height: 24),
              const FocusReflection(),
            ],
          ),
        ),
      ],
    ),
  );
}
