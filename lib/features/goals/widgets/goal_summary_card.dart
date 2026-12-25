import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../stats/providers/stats_calculations.dart';
import '../providers/goal_progress.dart';
import '../view/goals_sheet.dart';

String goalTitle(
  BuildContext context,
  FocusGoal goal,
  List<FocusProject> projects,
) {
  switch (goal.kind) {
    case GoalKind.dailyPomodoros:
      return context.l10n.copyab3fd12921;
    case GoalKind.dailyMinutes:
      return context.l10n.copyf951c3236e;
    case GoalKind.weeklyMinutes:
      return context.l10n.copy45decad7c6;
    case GoalKind.projectMinutes:
      final project = projects
          .where((project) => project.id == goal.projectId)
          .firstOrNull;
      return context.l10n.message728c8d77(
        (project?.name ?? '清单').toString(),
        (project?.name ?? 'List').toString(),
      );
  }
}

String goalValueLabel(BuildContext context, GoalProgress progress) =>
    progress.goal.kind == GoalKind.dailyPomodoros
    ? context.l10n.message0b86177d(
        (progress.value.floor()).toString(),
        (progress.goal.target).toString(),
      )
    : context.l10n.message197d9486(
        (progress.value.floor()).toString(),
        (progress.goal.target).toString(),
      );

class GoalRing extends StatelessWidget {
  const GoalRing({super.key, required this.progress, this.size = 58});
  final GoalProgress progress;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.messageae8a057d(
      ((progress.fraction * 100).round()).toString(),
    ),
    child: SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress.fraction),
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 700,
        ),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: value,
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
                backgroundColor: context.fg.withValues(alpha: .09),
                color: !progress.goal.enabled
                    ? context.muted
                    : progress.achieved
                    ? context.restText
                    : context.accentText,
              ),
            ),
            progress.achieved
                ? Icon(
                    Icons.check_rounded,
                    size: 22,
                    color: progress.goal.enabled
                        ? context.restText
                        : context.muted,
                  )
                : Padding(
                    padding: const EdgeInsets.all(6),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${(value * 100).round()}%',
                        style: TextStyle(
                          fontSize: size < 60 ? 12 : 17,
                          fontWeight: FontWeight.w500,
                          color: progress.goal.enabled
                              ? context.fg
                              : context.muted,
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    ),
  );
}

class GoalSummaryCard extends ConsumerWidget {
  const GoalSummaryCard({super.key, this.compact = false, this.statistics});

  final bool compact;
  final FocusStatistics? statistics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(activeCivilDayProvider);
    final goalState = ref.watch(goalsProvider);
    final sessionState = ref.watch(sessionsProvider);
    final projects =
        ref.watch(projectsProvider).value ?? const <FocusProject>[];
    final goals = goalState.value ?? const <FocusGoal>[];
    final stats = statistics ?? FocusStatistics(sessionState.value ?? const []);
    final ready = goalState.hasValue && sessionState.hasValue;
    final progress = ready
        ? goalProgress(goals, stats, today)
        : const <GoalProgress>[];
    final streak = ready ? goalStreak(goals, stats, today) : 0;
    final daily = progress
        .where(
          (item) =>
              item.goal.kind == GoalKind.dailyPomodoros ||
              item.goal.kind == GoalKind.dailyMinutes,
        )
        .firstOrNull;
    final weekly = progress
        .where(
          (item) =>
              item.goal.kind == GoalKind.weeklyMinutes ||
              item.goal.kind == GoalKind.projectMinutes,
        )
        .firstOrNull;
    // Show both time frames when available. All targets remain in the sheet.
    final visible = <GoalProgress>{
      ?daily,
      ?weekly,
      ...progress,
    }.take(compact ? 1 : 2);
    final empty = ready && progress.isEmpty;
    return GlassCard(
      key: const ValueKey('stats-goals-button'),
      onTap: () => showGoalsSheet(context),
      padding: EdgeInsets.fromLTRB(16, 6, 16, visible.isEmpty ? 6 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: LumenLayout.rowGap,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            empty
                                ? context.t('设置目标', 'Set a goal')
                                : context.t('目标进度', 'Current goals'),
                            style: LumenLayout.sectionTitle(context),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: context.muted,
                        ),
                      ],
                    ),
                    if (streak > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 15,
                            color: context.accentText,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              context.l10n.message1366d13f(streak.toString()),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (!compact)
                IconButton(
                  key: const ValueKey('stats-badges-button'),
                  tooltip: context.t('查看徽章', 'View badges'),
                  onPressed: () => showBadgesSheet(context),
                  icon: Icon(
                    Icons.workspace_premium_outlined,
                    size: 22,
                    color: context.muted,
                  ),
                ),
            ],
          ),
          if (!ready && goalState.hasError)
            TextButton(
              onPressed: () => ref.invalidate(goalsProvider),
              child: Text(context.t('重新加载目标', 'Reload goals')),
            ),
          if (!ready && goalState.isLoading)
            const LinearProgressIndicator(minHeight: 2),
          if (visible.isNotEmpty)
            Column(
              spacing: LumenLayout.cardGap,
              children: [
                for (final item in visible)
                  _GoalProgressRow(progress: item, projects: projects),
              ],
            ),
        ],
      ),
    );
  }
}

class _GoalProgressRow extends StatelessWidget {
  const _GoalProgressRow({required this.progress, required this.projects});

  final GoalProgress progress;
  final List<FocusProject> projects;

  @override
  Widget build(BuildContext context) {
    final project = projects
        .where((p) => p.id == progress.goal.projectId)
        .firstOrNull;
    final title = switch (progress.goal.kind) {
      GoalKind.dailyPomodoros => context.t('今日番茄', 'Pomodoros today'),
      GoalKind.dailyMinutes => context.t('今日专注', 'Focus today'),
      GoalKind.weeklyMinutes => context.t('本周专注', 'Focus this week'),
      GoalKind.projectMinutes => context.t(
        '本周 · ${project?.name ?? '清单'}',
        'This week · ${project?.name ?? 'List'}',
      ),
    };
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: LumenLayout.rowGap,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.muted, fontSize: 13),
              ),
              Text(
                goalValueLabel(context, progress),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            key: ValueKey('goal-progress-${progress.goal.id}'),
            value: progress.fraction,
            minHeight: 6,
            borderRadius: BorderRadius.circular(6),
            color: context.accent,
            backgroundColor: context.accent.withValues(alpha: .14),
            semanticsValue: '${(progress.fraction * 100).floor()}%',
          ),
        ],
      ),
    );
  }
}

/// Alias used by the profile page's inline goal summary.
class GoalSummaryCardCompact extends StatelessWidget {
  const GoalSummaryCardCompact({super.key});
  @override
  Widget build(BuildContext context) => const GoalSummaryCard(compact: true);
}

class BadgePreview extends ConsumerWidget {
  const BadgePreview({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(earnedBadgesProvider).length;
    return GlassCard(
      onTap: () => showBadgesSheet(context),
      child: Row(
        children: [
          Icon(Icons.workspace_premium_rounded, color: context.accentText),
          const SizedBox(width: 12),
          Expanded(child: Text(context.l10n.copy4fbc442cfa)),
          Text(
            '$count / ${badgeIds.length}',
            style: TextStyle(color: context.muted, fontSize: 12),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: context.muted),
        ],
      ),
    );
  }
}

final earnedBadgesProvider = Provider<Set<String>>((ref) {
  final sessions =
      ref.watch(sessionsProvider).asData?.value ?? <FocusSession>[];
  final goals = ref.watch(goalsProvider).asData?.value ?? <FocusGoal>[];
  final stored =
      ref.watch(preferencesProvider).getStringList('goal_badges') ?? <String>[];
  return {
    ...stored,
    ...eligibleBadges(FocusStatistics(sessions), goals, DateTime.now()),
  };
});
