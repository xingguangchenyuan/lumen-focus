import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../app/lumen_tokens.dart';
import '../../../app/settings.dart';
import '../../../core/lumen_icons.dart';
import '../../../core/ui.dart';
import '../../../core/reminders.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../sounds/providers/sound_provider.dart';
import '../../stats/providers/stats_calculations.dart'
    show StatsPeriod, periodRange;
import '../../tasks/task_utils.dart';
import '../../sounds/view/sound_sheet.dart';
import '../providers/timer_provider.dart';
import '../timer_labels.dart';
import '../widgets/focus_reflection.dart';
import '../widgets/timer_dial.dart';
import 'settlement_sheet.dart';

/// Integration/widget tests can suppress audio, system chrome and wakelock.
final timerUiEffectsEnabledProvider = Provider<bool>((ref) => true);

class _QuickFocusNoteSheet extends StatefulWidget {
  const _QuickFocusNoteSheet();

  @override
  State<_QuickFocusNoteSheet> createState() => _QuickFocusNoteSheetState();
}

class _QuickFocusNoteSheetState extends State<_QuickFocusNoteSheet> {
  final _draft = TextEditingController();

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _save() {
    if (_draft.text.trim().isNotEmpty) {
      Navigator.of(context).pop(_draft.text);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      8,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumenSheetHeader(title: context.t('记下想法', 'Quick note')),
          const SizedBox(height: 8),
          Text(
            context.t(
              '新内容会追加到本次专注记录，计时会继续。',
              'This will be added to the current focus record. Your timer keeps running.',
            ),
            style: TextStyle(color: context.muted, height: 1.45),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('focus-quick-note-field'),
            controller: _draft,
            autofocus: true,
            minLines: 3,
            maxLines: 5,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
            style: TextStyle(color: context.fg),
            decoration: InputDecoration(
              hintText: context.t(
                '想到什么，先简单记下来…',
                'Capture a thought for later…',
              ),
              counterText: '',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            key: const Key('focus-quick-note-save'),
            onPressed: _draft.text.trim().isEmpty ? null : _save,
            child: Text(context.t('保存到本次专注', 'Save to this focus')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.t('取消', 'Cancel')),
          ),
        ],
      ),
    ),
  );
}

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
    if (!mounted || _showingSettlement) return;
    final timer = ref.read(timerProvider);
    if (timer.settlement == null || (!timer.settlementPending && !force)) {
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
      if (timer.status == TimerStatus.finished && timer.settlement != null) {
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

  Future<void> _confirmAbandon() async {
    final session = ref.read(timerProvider);
    if (!session.isActive || session.phase != TimerPhase.focus) return;
    final abandon = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LumenSheetHeader(
              title: context.t('结束本次专注？', 'End this focus session?'),
            ),
            const SizedBox(height: 10),
            Text(
              context.t(
                '已专注的时长会保留，本次不计入完成番茄。',
                'Your focus time will be saved. This session won’t count as a completed pomodoro.',
              ),
              style: TextStyle(color: context.muted, height: 1.5),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.danger,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(sheetContext, true),
              child: Text(context.t('结束专注', 'End focus')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheetContext, false),
              child: Text(context.t('取消', 'Cancel')),
            ),
          ],
        ),
      ),
    );
    if (abandon == true &&
        mounted &&
        ref.read(timerProvider).sessionId == session.sessionId) {
      if (ref.read(settingsProvider).vibration) {
        context.haptics.selectionClick();
      }
      await ref.read(timerProvider.notifier).abandon();
    }
  }

  Future<void> _captureFocusNote() async {
    final timer = ref.read(timerProvider);
    if (!timer.isActive || timer.phase != TimerPhase.focus) return;
    final captured = await showGlassSheet<String>(
      context,
      builder: (_) => const _QuickFocusNoteSheet(),
    );
    if (captured == null || !mounted) return;
    final saved = await ref.read(timerProvider.notifier).addFocusNote(captured);
    if (!mounted) return;
    if (saved) {
      context.haptics.selectionClick();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(context.t('已记下，继续专注吧。', 'Note saved. Keep going.')),
            duration: const Duration(seconds: 2),
          ),
        );
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              context.t(
                '本次专注已结束，想法没有保存。',
                'This focus session ended before the note could be saved.',
              ),
            ),
          ),
        );
    }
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
                    child: LumenSheetHeader(title: context.l10n.copy72dc23f319),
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
                          selected: selected.taskId == null,
                          leading: const Icon(Icons.blur_circular_rounded),
                          title: Text(context.l10n.copy7eb94f2df2),
                          subtitle: Text(context.l10n.copy6e509e2eca),
                          trailing: selected.taskId == null
                              ? Icon(
                                  Icons.check_rounded,
                                  color: context.accentText,
                                )
                              : null,
                          enabled: selected.status == TimerStatus.idle,
                          onTap: () async {
                            if (await ref
                                    .read(timerProvider.notifier)
                                    .selectTask(null) &&
                                sheetContext.mounted) {
                              closeLumenSheet(sheetContext);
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
                            selected: selected.taskId == task.id,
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
                                    color: context.accentText,
                                  )
                                : null,
                            enabled: selected.status == TimerStatus.idle,
                            onTap: () async {
                              if (await ref
                                      .read(timerProvider.notifier)
                                      .selectTask(task.id) &&
                                  sheetContext.mounted) {
                                closeLumenSheet(sheetContext);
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
    final configuration = ref.watch(timerConfigurationProvider);
    final sessions = ref.watch(sessionsProvider).value ?? <FocusSession>[];
    final goals = ref.watch(goalsProvider).value ?? <FocusGoal>[];
    final tasks = ref.watch(tasksProvider).value ?? <FocusTask>[];
    final day = periodRange(StatsPeriod.day, ref.watch(activeCivilDayProvider));
    final today = sessions
        .where(
          (item) =>
              item.completed &&
              item.phase == TimerPhase.focus &&
              item.actualSeconds > 0 &&
              day.contains(item.endedAt),
        )
        .length;
    final target = goals
        .where((goal) => goal.enabled && goal.kind == GoalKind.dailyPomodoros)
        .firstOrNull
        ?.target;
    final task = tasks.where((task) => task.id == timer.taskId).firstOrNull;
    final title = task?.title ?? timer.taskTitle ?? context.l10n.copy7eb94f2df2;
    final overPhoto = settings.showsPhoto(
      isBreak: timer.phase != TimerPhase.focus,
    );
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    TimerDial dial({bool immersive = false}) => TimerDial(
      state: timer,
      onDoubleTap: _toggleImmersion,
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
      fontStyle: settings.fontStyle == 'serif'
          ? (context.chinese ? 'serif' : 'newsreader')
          : settings.fontStyle,
      focusTitle: settings.titleFocus == defaultFocusTitle && !context.chinese
          ? 'One thing, fully here.'
          : settings.titleFocus,
      ringStyle: immersive ? 'digits' : settings.ringStyle,
      showSeconds: settings.showSeconds,
      vibration: settings.vibration,
      immersive: immersive,
      overPhoto: overPhoto,
    );

    return Listener(
      onPointerDown: (_) => _interact(),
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
                            child: _photoLabel(
                              context,
                              overPhoto,
                              Text(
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
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  key: const Key('focus-content'),
                  children: [
                    _toolbar(context, timer, today, target),
                    Expanded(
                      child: _timerLayout(
                        context,
                        timer,
                        configuration,
                        title,
                        task,
                        dial(),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    TimerState timer,
    int today,
    int? target,
  ) {
    final insets = LumenLayout.pagePadding(context);
    final short = MediaQuery.sizeOf(context).height < 640;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        insets.left,
        short ? 6 : insets.top,
        insets.right,
        short ? 4 : 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: LumenGlass(
                padding: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(28),
                  onTap: () {
                    context.haptics.selectionClick();
                    context.go('/stats');
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: LumenLayout.rowGap,
                        children: [
                          Icon(
                            Icons.wb_sunny_outlined,
                            color: context.accentText,
                            size: 19,
                          ),
                          Text(
                            context.l10n.copy94f8b248f3,
                            style: TextStyle(
                              color: context.muted,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            target == null
                                ? context.t(
                                    '$today 个番茄',
                                    today == 1
                                        ? '1 pomodoro'
                                        : '$today pomodoros',
                                  )
                                : '$today / $target',
                            style: TextStyle(
                              color: context.fg,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: LumenLayout.rowGap),
          LumenGlass(
            padding: EdgeInsets.zero,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (timer.isActive && timer.phase == TimerPhase.focus)
                  IconButton(
                    key: const Key('focus-quick-note-button'),
                    tooltip: context.t('记下想法', 'Quick note'),
                    onPressed: _captureFocusNote,
                    icon: Icon(
                      timer.note.isEmpty
                          ? Icons.edit_note_rounded
                          : Icons.sticky_note_2_rounded,
                      color: timer.note.isEmpty
                          ? context.muted
                          : context.accentText,
                      size: 21,
                    ),
                  ),
                IconButton(
                  tooltip: context.t('声音', 'Sound'),
                  onPressed: () => showSoundSheet(context),
                  icon: Icon(LumenIcons.volume, color: context.muted, size: 20),
                ),
                IconButton(
                  key: const Key('immersion-button'),
                  tooltip: context.t('沉浸', 'Immersive view'),
                  onPressed: _toggleImmersion,
                  icon: Icon(
                    LumenIcons.maximize,
                    color: context.muted,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timerError(BuildContext context, TimerState timer) =>
      GlassCard.compact(
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: context.danger),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                timer.pendingCompletion == null
                    ? context.l10n.copy71fc12ed9f
                    : context.t(
                        '记录尚未保存，请重试。',
                        'Session not saved. Please retry.',
                      ),
                style: TextStyle(color: context.fg, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: () => ref.read(timerProvider.notifier).reconcile(),
              child: Text(context.l10n.copy2cd6945de5),
            ),
          ],
        ),
      );

  Widget _taskPill(
    BuildContext context,
    TimerState timer,
    String title,
    FocusTask? task, {
    required bool compact,
  }) {
    final idle = timer.status == TimerStatus.idle;
    final linked = timer.taskId != null || timer.taskTitle != null;
    final focus = timer.phase == TimerPhase.focus;
    final label = focus
        ? context.t('当前任务', 'Current task')
        : context.t('下轮任务', 'Next task');
    return GlassCard.compact(
      key: const Key('focus-task'),
      onTap: idle ? _selectTask : null,
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 5 : 9),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 38 : 34),
        child: Row(
          spacing: LumenLayout.rowGap,
          children: [
            Icon(
              linked ? LumenIcons.listChecks : LumenIcons.target,
              size: 20,
              color: focus ? context.accentText : context.restText,
            ),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (linked || !focus)
                    Text(
                      label,
                      style: TextStyle(fontSize: 11, color: context.muted),
                    ),
                  DefaultTextStyle.merge(
                    style: TextStyle(
                      color: context.fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                    child: linked
                        ? Text(
                            title,
                            maxLines: compact ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                          )
                        : FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
                  ),
                ],
              ),
            ),
            if (task != null)
              Text(
                '${task.completedPomodoros}/${task.estimatedPomodoros}',
                semanticsLabel: context.l10n.messageac699eb3(
                  task.completedPomodoros.toString(),
                  task.estimatedPomodoros.toString(),
                ),
                style: TextStyle(
                  color: context.muted,
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            if (idle) ...[
              if (!linked)
                Expanded(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      context.t('关联任务', 'Link task'),
                      style: TextStyle(color: context.muted, fontSize: 13),
                    ),
                  ),
                ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: context.muted,
                size: 18,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _phaseHeader(BuildContext context, TimerState timer) {
    final focus = timer.phase == TimerPhase.focus;
    if (timer.status == TimerStatus.idle) {
      return LumenSegmentedControl<TimerPhase>(
        segments: [
          for (final phase in TimerPhase.values)
            ButtonSegment(
              value: phase,
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(phase.label(context), maxLines: 1),
              ),
            ),
        ],
        value: timer.phase,
        segmentKey: (phase) => ValueKey('phase-${phase.name}'),
        onChanged: (phase) => ref.read(timerProvider.notifier).setPhase(phase),
        selectedForegroundColor: focus ? context.accentText : context.restText,
        indicatorColor: focus
            ? context.lumen.accentSoft
            : context.lumen.restSoft,
      );
    }
    final paused = timer.status == TimerStatus.paused;
    final finished = timer.status == TimerStatus.finished;
    final deadline = timer.endAt?.toLocal();
    final endTime = deadline == null
        ? null
        : TimeOfDay.fromDateTime(deadline).format(context);
    final label = finished
        ? context.t(
            '${timer.phase.label(context)}已结束',
            '${timer.phase.label(context)} ended',
          )
        : timer.phase.activeLabel(context, paused: paused);
    return Semantics(
      liveRegion: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: LumenLayout.cardGap,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                finished
                    ? LumenIcons.check
                    : paused
                    ? LumenIcons.pause
                    : focus
                    ? LumenIcons.timer
                    : Icons.coffee_outlined,
                size: 21,
                color: focus ? context.accentText : context.restText,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label, style: LumenLayout.sectionTitle(context)),
              ),
            ],
          ),
          if (endTime != null && timer.status == TimerStatus.running)
            Text(
              context.t('$endTime 结束', 'Ends at $endTime'),
              style: TextStyle(fontSize: 13, color: context.muted),
            ),
        ],
      ),
    );
  }

  Widget _rounds(
    BuildContext context,
    TimerState timer,
    TimerConfiguration settings,
  ) {
    final interval = settings.longBreakEvery.clamp(1, 12);
    final color = timer.phase == TimerPhase.focus
        ? context.accent
        : context.rest;
    final rounds = timer.completedRounds % interval;
    final atCycleEnd =
        timer.phase != TimerPhase.focus || timer.status == TimerStatus.finished;
    final completed = rounds == 0 && timer.completedRounds > 0 && atCycleEnd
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
                    ? color
                    : context.fg.withValues(alpha: .16),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rhythm(
    BuildContext context,
    TimerState timer,
    TimerConfiguration configuration,
  ) {
    final rounds = _rounds(context, timer, configuration);
    if (timer.status == TimerStatus.idle) return rounds;
    final focus = timer.phase == TimerPhase.focus;
    final completed = timer.completedRounds + (timer.isActive ? 1 : 0);
    final next = switch (timer.status) {
      TimerStatus.finished when timer.nextPhase != null => timer.nextPhase!,
      _ => focus ? configuration.breakAfter(completed) : TimerPhase.focus,
    };
    final autoStart =
        timer.isActive &&
        (focus ? configuration.autoStartBreak : configuration.autoStartFocus);
    final minutes = context.l10n.messagea2451258(
      configuration.minutesFor(next).toString(),
    );
    final lead = autoStart
        ? context.t('自动开始', 'Auto-start')
        : context.t('接下来', 'Next');
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: LumenLayout.rowGap,
      runSpacing: LumenLayout.rowGap,
      children: [
        rounds,
        Text(
          '$lead · ${next.label(context)} $minutes',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.muted, fontSize: 13),
        ),
      ],
    );
  }

  Widget _controls(
    BuildContext context,
    TimerState timer,
    TimerConfiguration settings, {
    required bool overPhoto,
  }) {
    final focus = timer.phase == TimerPhase.focus;
    final finished = timer.status == TimerStatus.finished;
    final strict =
        timer.status == TimerStatus.running && focus && settings.strictMode;
    final canReview =
        focus &&
        timer.settlement != null &&
        timer.settlement!.id == timer.sessionId;
    final label = switch (timer.status) {
      TimerStatus.idle => timer.phase.startLabel(context),
      TimerStatus.running when strict => context.t(
        '严格模式中，不可暂停',
        'Strict mode · Pause disabled',
      ),
      TimerStatus.running =>
        focus
            ? context.t('暂停专注', 'Pause focus')
            : context.t('暂停休息', 'Pause break'),
      TimerStatus.paused =>
        focus
            ? context.t('继续专注', 'Resume focus')
            : context.t('继续休息', 'Resume break'),
      TimerStatus.finished when canReview => context.l10n.copy95d83892f4,
      TimerStatus.finished when timer.error != null => context.t(
        '重试保存',
        'Retry saving',
      ),
      TimerStatus.finished => context.t('正在保存…', 'Saving…'),
    };
    final icon = switch (timer.status) {
      TimerStatus.running when strict => Icons.lock_outline_rounded,
      TimerStatus.running => LumenIcons.pause,
      TimerStatus.finished when canReview => LumenIcons.check,
      TimerStatus.finished => Icons.sync_rounded,
      _ => LumenIcons.play,
    };
    final VoidCallback? onPressed = switch (timer.status) {
      TimerStatus.running when strict => null,
      TimerStatus.finished when canReview => () => _showSettlement(force: true),
      TimerStatus.finished when timer.error != null =>
        () => ref.read(timerProvider.notifier).reconcile(),
      TimerStatus.finished => null,
      _ => _toggle,
    };
    final secondaryStyle = TextButton.styleFrom(
      foregroundColor: context.muted,
      backgroundColor: overPhoto ? context.lumen.glass : null,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 13),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const Key('timer-main-button'),
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 56),
            backgroundColor: focus ? context.accent : context.rest,
            foregroundColor: focus
                ? context.lumen.onAccent
                : context.lumen.onRest,
            disabledBackgroundColor: focus
                ? context.lumen.accentSoft
                : context.lumen.restSoft,
            disabledForegroundColor: context.fg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: Icon(icon, size: 23),
          label: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
        if (!finished) ...[
          const SizedBox(height: LumenLayout.subtitleGap),
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            children: [
              if (timer.isActive && focus)
                TextButton.icon(
                  key: const Key('abandon-button'),
                  onPressed: _confirmAbandon,
                  style: secondaryStyle,
                  icon: const Icon(LumenIcons.close, size: 17),
                  label: Text(context.t('结束专注', 'End focus')),
                ),
              TextButton.icon(
                key: const Key('timer-skip-button'),
                onPressed: () {
                  context.haptics.selectionClick();
                  ref.read(timerProvider.notifier).skip();
                },
                style: secondaryStyle,
                icon: const Icon(LumenIcons.skipForward, size: 19),
                label: Text(
                  focus
                      ? context.t('跳到休息', 'Skip to break')
                      : context.t('跳过休息', 'Skip break'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _photoLabel(BuildContext context, bool overPhoto, Widget child) {
    if (!overPhoto) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.lumen.glass,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: child,
      ),
    );
  }

  Widget _timerLayout(
    BuildContext context,
    TimerState timer,
    TimerConfiguration settings,
    String title,
    FocusTask? task,
    TimerDial dial,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= 800 ||
          (constraints.maxWidth >= 560 &&
              constraints.maxWidth > constraints.maxHeight * 1.35);
      final scaledLabel = MediaQuery.textScalerOf(context).scale(14);
      // Reserve space for a second line of status and the larger action labels.
      final extraHeight = math.max(0.0, scaledLabel - 14) * 7;
      final compact = constraints.maxHeight < (wide ? 420 : 540 + extraHeight);
      final idle = timer.status == TimerStatus.idle;
      final gap = compact ? 6.0 : 12.0;
      final header = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          if (timer.error != null) _timerError(context, timer),
          _taskPill(context, timer, title, task, compact: compact),
          _photoLabel(
            context,
            dial.overPhoto && !idle,
            _phaseHeader(context, timer),
          ),
        ],
      );
      final rhythm = _photoLabel(
        context,
        dial.overPhoto,
        _rhythm(context, timer, settings),
      );
      final controls = _controls(
        context,
        timer,
        settings,
        overPhoto: dial.overPhoto,
      );
      final gutter = LumenLayout.pagePadding(context).left;
      final reflection = _photoLabel(
        context,
        dial.overPhoto,
        const FocusReflection(),
      );
      final hint = Padding(
        padding: EdgeInsets.only(top: dial.overPhoto ? 6 : 0),
        child: _photoLabel(
          context,
          dial.overPhoto,
          Text(
            dial.ringStyle == 'digits'
                ? context.t(
                    '双击表盘进入沉浸模式',
                    'Double-tap the timer for immersive view',
                  )
                : context.t(
                    '拖动圆环调时长 · 双击表盘进入沉浸',
                    'Drag the ring to set time · Double-tap the timer to immerse',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted, fontSize: 11, height: 1.5),
          ),
        ),
      );
      if (wide) {
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: gutter,
            vertical: compact ? 4 : 12,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: compact ? 16 : 40,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        header,
                        SizedBox(height: gap * 1.5),
                        controls,
                        if (idle && !compact) hint,
                      ],
                    ),
                  ),
                ),
              ),
              Flexible(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: AspectRatio(aspectRatio: 1, child: dial)),
                    SizedBox(height: gap),
                    rhythm,
                    if (idle && constraints.maxHeight > 520) ...[
                      const SizedBox(height: 24),
                      reflection,
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      }
      final dialSize = math.min(
        constraints.maxWidth - gutter * 2,
        (constraints.maxHeight -
                (compact ? 220 : 300) -
                extraHeight -
                (dial.overPhoto && !idle ? 24 : 0))
            .clamp(172.0, 410.0),
      );
      final top = compact ? 2.0 : 10.0;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(gutter, top, gutter, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - top - 24),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: header,
              ),
              SizedBox(height: compact ? 2 : 6),
              SizedBox.square(dimension: dialSize, child: dial),
              SizedBox(height: gap),
              rhythm,
              SizedBox(height: gap * 1.5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: controls,
              ),
              if (idle) ...[hint, const SizedBox(height: 36), reflection],
            ],
          ),
        ),
      );
    },
  );
}
