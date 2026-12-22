import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../app/lumen_tokens.dart';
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
          Text(
            context.t('记下想法', 'Quick note'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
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

  Future<void> _confirmAbandon() async {
    if (!ref.read(timerProvider).isActive) return;
    final abandon = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t('放弃本次专注', 'Abandon this focus'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            Text(
              context.t(
                '已专注时间仍会记录。',
                'Focused time so far will still be recorded.',
              ),
              style: TextStyle(color: context.muted, height: 1.5),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.danger,
                foregroundColor: context.lumen.ink,
              ),
              onPressed: () => Navigator.pop(sheetContext, true),
              child: Text(context.t('放弃本次专注', 'Abandon this focus')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheetContext, false),
              child: Text(context.t('继续专注', 'Keep focusing')),
            ),
          ],
        ),
      ),
    );
    if (abandon == true && mounted) {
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
                                  child: LumenGlass(
                                    padding: EdgeInsets.zero,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(28),
                                      onTap: () {
                                        context.haptics.selectionClick();
                                        context.go('/stats');
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 14,
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.wb_sunny_outlined,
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
                                ),
                              ),
                              const SizedBox(width: 8),
                              LumenGlass(
                                padding: EdgeInsets.zero,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      key: const Key('focus-quick-note-button'),
                                      tooltip: context.t('记下想法', 'Quick note'),
                                      onPressed:
                                          timer.isActive &&
                                              timer.phase == TimerPhase.focus
                                          ? _captureFocusNote
                                          : null,
                                      icon: Icon(
                                        timer.note.isEmpty
                                            ? Icons.edit_note_rounded
                                            : Icons.sticky_note_2_rounded,
                                        color: timer.note.isEmpty
                                            ? context.muted
                                            : context.accent,
                                        size: 21,
                                      ),
                                    ),
                                    IconButton(
                                      key: const Key('immersion-button'),
                                      tooltip: context.t(
                                        '沉浸',
                                        'Immersive view',
                                      ),
                                      onPressed: _toggleImmersion,
                                      icon: Icon(
                                        Icons.fullscreen_rounded,
                                        color: context.muted,
                                        size: 22,
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      tooltip: context.t('更多', 'More'),
                                      onSelected: (value) {
                                        if (value == 'sound') {
                                          showSoundSheet(context);
                                        } else if (value == 'immersive') {
                                          _toggleImmersion();
                                        }
                                      },
                                      itemBuilder: (context) => [
                                        PopupMenuItem(
                                          value: 'sound',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.volume_up_outlined,
                                                size: 19,
                                              ),
                                              const SizedBox(width: 12),
                                              Text(context.t('声音', 'Sound')),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'immersive',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.fullscreen_rounded,
                                                size: 19,
                                              ),
                                              const SizedBox(width: 12),
                                              Text(
                                                context.t(
                                                  '沉浸',
                                                  'Immersive view',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      child: const SizedBox.square(
                                        dimension: 48,
                                        child: Icon(Icons.more_horiz_rounded),
                                      ),
                                    ),
                                  ],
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
    child: LumenSegmentedControl<TimerPhase>(
      segments: [
        for (final phase in TimerPhase.values)
          ButtonSegment(
            value: phase,
            label: Text(
              switch (phase) {
                TimerPhase.focus => context.l10n.tabFocus,
                TimerPhase.shortBreak => context.l10n.copya2de87bb3b,
                TimerPhase.longBreak => context.l10n.copyc8fd541c14,
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      value: timer.phase,
      segmentKey: (phase) => ValueKey('phase-${phase.name}'),
      onChanged: timer.status == TimerStatus.idle
          ? (phase) => ref.read(timerProvider.notifier).setPhase(phase)
          : null,
      selectedForegroundColor: context.fg,
      foregroundColor: context.muted,
      indicatorColor: context.accent.withValues(alpha: .14),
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
    final paused = timer.status == TimerStatus.paused;
    final label = finished
        ? context.l10n.copy95d83892f4
        : running
        ? context.l10n.copyf55ca3af76
        : paused
        ? context.t(
            timer.phase == TimerPhase.focus ? '继续专注' : '继续休息',
            timer.phase == TimerPhase.focus ? 'Resume focus' : 'Resume break',
          )
        : timer.phase == TimerPhase.focus
        ? context.l10n.copy2a9831884b
        : context.l10n.copy22472c965a;
    final strict =
        running && timer.phase == TimerPhase.focus && settings.strictMode;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 350),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 58,
            child: FilledButton(
              key: const Key('timer-main-button'),
              onPressed: finished
                  ? () => _showSettlement(force: true)
                  : strict
                  ? null
                  : _toggle,
              style: FilledButton.styleFrom(
                backgroundColor: context.accent,
                foregroundColor: context.lumen.ink,
                disabledBackgroundColor: context.lumen.accentSoft,
                disabledForegroundColor: context.lumen.muted,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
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
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  key: const Key('abandon-button'),
                  onPressed: timer.isActive ? _confirmAbandon : null,
                  style: TextButton.styleFrom(
                    foregroundColor: context.danger,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(
                    context.t('结束专注', 'End focus'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextButton.icon(
                  key: const Key('timer-skip-button'),
                  onPressed: finished
                      ? null
                      : () {
                          if (settings.vibration) {
                            context.haptics.selectionClick();
                          }
                          ref.read(timerProvider.notifier).skip();
                        },
                  style: TextButton.styleFrom(
                    foregroundColor: context.muted,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.skip_next_rounded, size: 19),
                  label: Text(
                    context.t('跳过本阶段', 'Skip this interval'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          if (strict)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                context.t(
                  '严格模式中，本次专注不可暂停',
                  'Strict mode is on; this focus cannot be paused.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: context.muted, fontSize: 12),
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
