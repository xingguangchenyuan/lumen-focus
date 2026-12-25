import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../stats/providers/stats_calculations.dart';
import '../providers/goal_progress.dart';
import '../widgets/goal_summary_card.dart';
import 'badges_sheet.dart';
import 'goal_editors.dart';

export 'badges_sheet.dart' show showBadgesSheet;

Future<void> showGoalsSheet(BuildContext context) => showGlassSheet<void>(
  context,
  builder: (context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .86,
    child: const ScaffoldMessenger(
      child: Scaffold(backgroundColor: Colors.transparent, body: GoalsSheet()),
    ),
  ),
);

class GoalsSheet extends ConsumerStatefulWidget {
  const GoalsSheet({super.key});
  @override
  ConsumerState<GoalsSheet> createState() => _GoalsSheetState();
}

class _GoalsSheetState extends ConsumerState<GoalsSheet> {
  bool _schedules = false;

  final _pending = <(Type, String)>{};

  Future<void> _update(
    (Type, String) key,
    Future<void> Function() change, {
    String? deletedMessage,
    Future<void> Function()? undo,
  }) async {
    if (_pending.contains(key)) return;
    setState(() => _pending.add(key));
    try {
      await change();
      if (!mounted) return;
      if (deletedMessage != null && undo != null) {
        context.haptics.vibrate();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(deletedMessage),
            action: SnackBarAction(
              label: context.l10n.copy414c2063d5,
              onPressed: () => _update(key, undo),
            ),
          ),
        );
      } else {
        context.haptics.selectionClick();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.copy786e9ed1db)));
      }
    } finally {
      if (mounted) setState(() => _pending.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final goalState = ref.watch(goalsProvider);
    final scheduleState = ref.watch(schedulesProvider);
    final goals = goalState.asData?.value ?? <FocusGoal>[];
    final schedules = scheduleState.asData?.value ?? <FocusSchedule>[];
    final projects =
        ref.watch(projectsProvider).asData?.value ?? <FocusProject>[];
    final tasks = ref.watch(tasksProvider).asData?.value ?? <FocusTask>[];
    final statistics = FocusStatistics(
      ref.watch(sessionsProvider).asData?.value ?? <FocusSession>[],
    );
    final today = ref.watch(activeCivilDayProvider);
    final streak = goalStreak(goals, statistics, today);
    final state = _schedules ? scheduleState : goalState;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 16, 0),
          child: LumenSheetHeader(
            title: context.l10n.copyd40ff650a4,
            busy: _pending.isNotEmpty,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Row(
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    color: context.accentText,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.l10n.message69947c39(streak.toString()),
                      style: TextStyle(color: context.accentText, fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => showBadgesSheet(context),
                    child: Text(context.l10n.copy5493876e6b),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              LumenSegmentedControl<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(context.l10n.copye280b3c238),
                    icon: const Icon(Icons.track_changes_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(context.l10n.copy3efc8ee7d7),
                    icon: const Icon(Icons.alarm_rounded, size: 16),
                  ),
                ],
                value: _schedules,
                onChanged: (value) {
                  context.haptics.selectionClick();
                  setState(() => _schedules = value);
                },
              ),
              const SizedBox(height: 20),
              if (state.isLoading)
                const Center(child: CircularProgressIndicator())
              else if (state.hasError)
                TextButton(
                  onPressed: () {
                    if (_schedules) {
                      ref.invalidate(schedulesProvider);
                    } else {
                      ref.invalidate(goalsProvider);
                    }
                  },
                  child: Text(context.l10n.copyaacf717537),
                )
              else if (_schedules) ...[
                if (schedules.isEmpty)
                  _empty(
                    context.l10n.copybbd1c686e9,
                    context.l10n.copy5c58a634e8,
                    Icons.alarm_rounded,
                  ),
                for (final schedule in schedules)
                  _scheduleCard(schedule, tasks),
              ] else ...[
                if (goals.isEmpty)
                  _empty(
                    context.l10n.copycc9a17fbe5,
                    context.l10n.copy97bae2d4b9,
                    Icons.track_changes_rounded,
                  ),
                for (final goal in goals)
                  _goalCard(progressForGoal(goal, statistics, today), projects),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: FilledButton.icon(
            onPressed: () => _schedules
                ? showScheduleEditor(context)
                : showGoalEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              context.t(
                _schedules ? '新建定时计划' : '新建目标',
                _schedules ? 'Add schedule' : 'Add goal',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _goalCard(GoalProgress progress, List<FocusProject> projects) {
    final goal = progress.goal;
    final key = (FocusGoal, goal.id);
    final pending = _pending.contains(key);
    final edit = pending ? null : () => showGoalEditor(context, goal: goal);
    final repository = ref.read(repositoryProvider);
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: edit,
      child: Column(
        children: [
          Row(
            children: [
              GoalRing(progress: progress, size: 62),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goalTitle(context, goal, projects),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      goalValueLabel(context, progress),
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      !goal.enabled
                          ? context.l10n.copy30dbdeeb99
                          : progress.achieved
                          ? context.l10n.copyb21c857558
                          : context.l10n.copye28a448e3c,
                      style: TextStyle(
                        fontSize: 12,
                        color: progress.achieved && goal.enabled
                            ? context.restText
                            : context.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: context.l10n.copy7b3b996d11,
                child: Switch.adaptive(
                  value: goal.enabled,
                  onChanged: pending
                      ? null
                      : (value) => _update(
                          key,
                          () => repository.saveGoal(
                            goal.copyWith(enabled: value),
                          ),
                        ),
                ),
              ),
            ],
          ),
          _actions(
            edit: edit,
            delete: () => _update(
              key,
              () => repository.deleteGoal(goal.id),
              deletedMessage: context.l10n.copyc5b05d1dda,
              undo: () => repository.saveGoal(goal),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scheduleCard(FocusSchedule schedule, List<FocusTask> tasks) {
    final key = (FocusSchedule, schedule.id);
    final pending = _pending.contains(key);
    final edit = pending
        ? null
        : () => showScheduleEditor(context, schedule: schedule);
    final repository = ref.read(repositoryProvider);
    final task = tasks.where((task) => task.id == schedule.taskId).firstOrNull;
    final days = schedule.weekdays.toSet().toList()..sort();
    final dayNames = context.chinese
        ? const ['一', '二', '三', '四', '五', '六', '日']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayLabel = days.length == 7
        ? context.l10n.copy06ab31f865
        : days.isEmpty
        ? context.l10n.copy93fe6b8483
        : days.map((day) => dayNames[(day - 1).clamp(0, 6)]).join(' · ');
    void toggle(bool enabled) {
      final updated = schedule.copyWith(enabled: enabled);
      if (enabled && updated.weekdays.isEmpty) {
        showScheduleEditor(context, schedule: updated);
        return;
      }
      _update(key, () => repository.saveSchedule(updated));
    }

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: edit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  alignment: AlignmentDirectional.centerStart,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${schedule.hour.toString().padLeft(2, '0')}:${schedule.minute.toString().padLeft(2, '0')}',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w300,
                      color: schedule.enabled ? context.fg : context.muted,
                    ),
                  ),
                ),
              ),
              Semantics(
                label: context.l10n.copy41d48cad57,
                child: Switch.adaptive(
                  value: schedule.enabled,
                  onChanged: pending ? null : toggle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            dayLabel,
            style: TextStyle(
              fontSize: 12,
              color: schedule.enabled ? context.accentText : context.muted,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            task?.title ?? context.l10n.copy7eb94f2df2,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: context.muted),
          ),
          _actions(
            edit: edit,
            delete: () => _update(
              key,
              () => repository.deleteSchedule(schedule.id),
              deletedMessage: context.l10n.copy710ae08c1f,
              undo: () => repository.saveSchedule(schedule),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions({
    required VoidCallback? edit,
    required VoidCallback delete,
  }) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      IconButton(
        tooltip: _schedules
            ? context.l10n.copy341d1cab2a
            : context.l10n.copyc577c39bef,
        onPressed: edit,
        color: context.muted,
        icon: const Icon(Icons.edit_outlined, size: 18),
      ),
      IconButton(
        tooltip: _schedules
            ? context.l10n.copy46f924e682
            : context.l10n.copy0a158b068f,
        onPressed: edit == null ? null : delete,
        color: context.muted,
        icon: const Icon(Icons.delete_outline_rounded, size: 18),
      ),
    ],
  );

  Widget _empty(String title, String text, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 45),
    child: Column(
      children: [
        Icon(icon, size: 46, color: context.accentText),
        const SizedBox(height: 18),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.muted, fontSize: 12, height: 1.7),
        ),
      ],
    ),
  );
}
