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
      return context.l10n.message728c8d77((project?.name ?? '清单').toString(), (project?.name ?? 'List').toString());
  }
}

String goalValueLabel(BuildContext context, GoalProgress progress) =>
    progress.goal.kind == GoalKind.dailyPomodoros
    ? context.l10n.message0b86177d((progress.value.floor()).toString(), (progress.goal.target).toString())
    : context.l10n.message197d9486((progress.value.floor()).toString(), (progress.goal.target).toString());

class GoalRing extends StatelessWidget {
  const GoalRing({super.key, required this.progress, this.size = 58});
  final GoalProgress progress;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.messageae8a057d(((progress.fraction * 100).round()).toString()),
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
                color: progress.achieved
                    ? const Color(0xFF91C7B5)
                    : context.accent,
              ),
            ),
            progress.achieved
                ? const Icon(
                    Icons.check_rounded,
                    size: 22,
                    color: Color(0xFF91C7B5),
                  )
                : Text(
                    '${(value * 100).round()}%',
                    style: TextStyle(
                      fontSize: size < 60 ? 12 : 17,
                      fontWeight: FontWeight.w500,
                      color: context.fg,
                    ),
                  ),
          ],
        ),
      ),
    ),
  );
}

class GoalSummaryCard extends ConsumerWidget {
  const GoalSummaryCard({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider).asData?.value ?? <FocusGoal>[];
    final sessions =
        ref.watch(sessionsProvider).asData?.value ?? <FocusSession>[];
    final projects =
        ref.watch(projectsProvider).asData?.value ?? <FocusProject>[];
    final statistics = FocusStatistics(sessions);
    final progress = goalProgress(goals, statistics, DateTime.now());
    final daily = progress.where(
      (item) =>
          item.goal.kind == GoalKind.dailyPomodoros ||
          item.goal.kind == GoalKind.dailyMinutes,
    );
    final primary = daily.isNotEmpty ? daily.first : progress.firstOrNull;
    final streak = goalStreak(goals, statistics, DateTime.now());
    return GlassCard(
      onTap: () => showGoalsSheet(context),
      padding: EdgeInsets.all(compact ? 16 : 18),
      child: Row(
        children: [
          if (primary != null)
            GoalRing(progress: primary, size: compact ? 46 : 54)
          else
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: context.accent.withValues(alpha: .1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.track_changes_rounded, color: context.accent),
            ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  primary == null
                      ? context.l10n.copy4250212f74
                      : goalTitle(context, primary.goal, projects),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  primary == null
                      ? context.l10n.copya1c9b1fc44
                      : goalValueLabel(context, primary),
                  style: TextStyle(fontSize: 11, color: context.muted),
                ),
                if (streak > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.local_fire_department_rounded,
                          color: context.accent,
                          size: 13,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          context.l10n.message1366d13f((streak).toString()),
                          style: TextStyle(fontSize: 10, color: context.accent),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.muted, size: 20),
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
          Icon(Icons.workspace_premium_rounded, color: context.accent),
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
