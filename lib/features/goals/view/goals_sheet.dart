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

Future<void> showGoalsSheet(BuildContext context) =>
    showGlassSheet<void>(context, builder: (_) => const GoalsSheet());

class GoalsSheet extends ConsumerStatefulWidget {
  const GoalsSheet({super.key});
  @override
  ConsumerState<GoalsSheet> createState() => _GoalsSheetState();
}

class _GoalsSheetState extends ConsumerState<GoalsSheet> {
  bool _schedules = false;

  Future<void> _deleteGoal(FocusGoal goal) async {
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(repositoryProvider);
    final deleted = context.l10n.copyc5b05d1dda;
    final undo = context.l10n.copy414c2063d5;
    final failed = context.l10n.copy786e9ed1db;
    try {
      await repository.deleteGoal(goal.id);
      if (mounted) {
        context.haptics.vibrate();
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(deleted),
          action: SnackBarAction(
            label: undo,
            onPressed: () async {
              try {
                await repository.saveGoal(goal);
              } catch (_) {
                messenger.showSnackBar(SnackBar(content: Text(failed)));
              }
            },
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _deleteSchedule(FocusSchedule schedule) async {
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(repositoryProvider);
    final deleted = context.l10n.copy710ae08c1f;
    final undo = context.l10n.copy414c2063d5;
    final failed = context.l10n.copy786e9ed1db;
    try {
      await repository.deleteSchedule(schedule.id);
      if (mounted) {
        context.haptics.vibrate();
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(deleted),
          action: SnackBarAction(
            label: undo,
            onPressed: () async {
              try {
                await repository.saveSchedule(schedule);
              } catch (_) {
                messenger.showSnackBar(SnackBar(content: Text(failed)));
              }
            },
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _toggleGoal(FocusGoal goal, bool enabled) async {
    try {
      await ref
          .read(repositoryProvider)
          .saveGoal(goal.copyWith(enabled: enabled));
      if (mounted) {
        context.haptics.selectionClick();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.copy786e9ed1db,
            ),
          ),
        );
      }
    }
  }

  Future<void> _toggleSchedule(FocusSchedule schedule, bool enabled) async {
    if (enabled && schedule.weekdays.isEmpty) {
      await showScheduleEditor(context, schedule: schedule);
      return;
    }
    try {
      await ref
          .read(repositoryProvider)
          .saveSchedule(schedule.copyWith(enabled: enabled));
      if (mounted) {
        context.haptics.selectionClick();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.copy786e9ed1db,
            ),
          ),
        );
      }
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
    final streak = goalStreak(goals, statistics, DateTime.now());
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .86,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.copyd40ff650a4,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.copyfbd8cee012,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Row(
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  color: context.accent,
                  size: 20,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.l10n.message69947c39((streak).toString()),
                    style: TextStyle(color: context.accent, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: () => showBadgesSheet(context),
                  child: Text(context.l10n.copy5493876e6b),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: SegmentedButton<bool>(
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
              selected: {_schedules},
              onSelectionChanged: (value) {
                context.haptics.selectionClick();
                setState(() => _schedules = value.first);
              },
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: (_schedules ? scheduleState.isLoading : goalState.isLoading)
                ? const Center(child: CircularProgressIndicator())
                : (_schedules ? scheduleState.hasError : goalState.hasError)
                ? Center(
                    child: TextButton(
                      onPressed: () {
                        if (_schedules) {
                          ref.invalidate(schedulesProvider);
                        } else {
                          ref.invalidate(goalsProvider);
                        }
                      },
                      child: Text(
                        context.l10n.copyaacf717537,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
                    children: [
                      if (!_schedules && goals.isEmpty)
                        _empty(
                          context.l10n.copycc9a17fbe5,
                          context.l10n.copy97bae2d4b9,
                          Icons.track_changes_rounded,
                        ),
                      if (_schedules && schedules.isEmpty)
                        _empty(
                          context.l10n.copybbd1c686e9,
                          context.l10n.copy5c58a634e8,
                          Icons.alarm_rounded,
                        ),
                      if (!_schedules)
                        ...goals.map((goal) {
                          final progress = progressForGoal(
                            goal,
                            statistics,
                            DateTime.now(),
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GlassCard(
                              onTap: () => showGoalEditor(context, goal: goal),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Opacity(
                                        opacity: goal.enabled ? 1 : .4,
                                        child: GoalRing(
                                          progress: progress,
                                          size: 62,
                                        ),
                                      ),
                                      const SizedBox(width: 18),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              goalTitle(
                                                context,
                                                goal,
                                                projects,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              goalValueLabel(context, progress),
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: context.muted,
                                              ),
                                            ),
                                            const SizedBox(height: 5),
                                            Text(
                                              !goal.enabled
                                                  ? context.l10n.copy30dbdeeb99
                                                  : progress.achieved
                                                  ? context.l10n.copyb21c857558
                                                  : context.l10n.copye28a448e3c,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color:
                                                    progress.achieved &&
                                                        goal.enabled
                                                    ? const Color(0xFF91C7B5)
                                                    : context.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: goal.enabled,
                                        onChanged: (value) =>
                                            _toggleGoal(goal, value),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      IconButton(
                                        tooltip: context.l10n.copyc577c39bef,
                                        onPressed: () =>
                                            showGoalEditor(context, goal: goal),
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: context.muted,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: context.l10n.copy0a158b068f,
                                        onPressed: () => _deleteGoal(goal),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: context.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      if (_schedules)
                        ...schedules.map((schedule) {
                          final task = tasks
                              .where((task) => task.id == schedule.taskId)
                              .firstOrNull;
                          final days = schedule.weekdays.toSet().toList()
                            ..sort();
                          final dayLabel = days.length == 7
                              ? context.l10n.copy06ab31f865
                              : days.isEmpty
                              ? context.l10n.copy93fe6b8483
                              : days
                                    .map(
                                      (day) => context.t(
                                        const [
                                          '一',
                                          '二',
                                          '三',
                                          '四',
                                          '五',
                                          '六',
                                          '日',
                                        ][(day - 1).clamp(0, 6)],
                                        const [
                                          'Mon',
                                          'Tue',
                                          'Wed',
                                          'Thu',
                                          'Fri',
                                          'Sat',
                                          'Sun',
                                        ][(day - 1).clamp(0, 6)],
                                      ),
                                    )
                                    .join(' · ');
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GlassCard(
                              onTap: () => showScheduleEditor(
                                context,
                                schedule: schedule,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${schedule.hour.toString().padLeft(2, '0')}:${schedule.minute.toString().padLeft(2, '0')}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w300,
                                                color: schedule.enabled
                                                    ? context.fg
                                                    : context.muted,
                                              ),
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: schedule.enabled,
                                        onChanged: (value) =>
                                            _toggleSchedule(schedule, value),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    dayLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.accent,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    task?.title ??
                                        context.l10n.copy7eb94f2df2,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.muted,
                                    ),
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      IconButton(
                                        tooltip: context.l10n.copy341d1cab2a,
                                        onPressed: () => showScheduleEditor(
                                          context,
                                          schedule: schedule,
                                        ),
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: context.muted,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: context.l10n.copy46f924e682,
                                        onPressed: () =>
                                            _deleteSchedule(schedule),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: context.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: SizedBox(
              width: double.infinity,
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
          ),
        ],
      ),
    );
  }

  Widget _empty(String title, String text, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 45),
    child: Column(
      children: [
        Icon(icon, size: 46, color: context.accent),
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
