import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../goals/view/goals_sheet.dart';
import '../../goals/widgets/goal_summary_card.dart';
import '../providers/stats_calculations.dart';
import '../widgets/focus_timeline.dart';
import '../widgets/stats_charts.dart';
import 'record_editor.dart';

class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  StatsPeriod _period = StatsPeriod.week;
  DateTime _anchor = DateTime.now();
  int _heatmapYear = DateTime.now().year;
  String? _projectId;
  bool _filterProject = false;
  int _recordLimit = 30;

  void _move(int delta) {
    final next = shiftPeriod(_period, _anchor, delta);
    if (periodRange(_period, next).start.isAfter(DateTime.now())) return;
    HapticFeedback.selectionClick();
    setState(() {
      _anchor = next;
      _recordLimit = 30;
    });
  }

  String _rangeLabel(BuildContext context, StatsRange range) {
    final last = range.end.subtract(const Duration(days: 1));
    switch (_period) {
      case StatsPeriod.day:
        return context.l10n.messagea39ec421(
          (range.start.year).toString(),
          (range.start.month).toString(),
          (range.start.day).toString(),
        );
      case StatsPeriod.week:
        return '${range.start.month}.${range.start.day.toString().padLeft(2, '0')} – ${last.month}.${last.day.toString().padLeft(2, '0')}';
      case StatsPeriod.month:
        return context.l10n.messagee17cf874(
          (range.start.year).toString(),
          (range.start.month).toString(),
        );
      case StatsPeriod.year:
        return context.l10n.messagec174239f((range.start.year).toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(sessionsProvider);
    final projectsState = ref.watch(projectsProvider);
    final projects = projectsState.asData?.value ?? <FocusProject>[];
    final tasksState = ref.watch(tasksProvider);
    final tasks = tasksState.asData?.value ?? <FocusTask>[];
    final statistics = FocusStatistics(
      sessionState.asData?.value ?? <FocusSession>[],
    );
    final now = DateTime.now();
    final today = statistics.totals(range: periodRange(StatsPeriod.day, now));
    final week = statistics.totals(range: periodRange(StatsPeriod.week, now));
    final all = statistics.totals();
    final range = periodRange(_period, _anchor);
    final periodTotals = statistics.totals(range: range);
    final records = statistics.records(
      range: range,
      projectId: _projectId,
      filterProject: _filterProject,
    );
    final selectedProject = projects
        .where((project) => project.id == _projectId)
        .firstOrNull;
    final nextEnabled = !periodRange(
      _period,
      shiftPeriod(_period, _anchor, 1),
    ).start.isAfter(now);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: context.accent,
        onRefresh: () async {
          ref.invalidate(sessionsProvider);
          ref.invalidate(goalsProvider);
          await ref.read(sessionsProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.copydc5fe6dde0,
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 2.6,
                          color: context.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        context.l10n.copy64ef9563ff,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w400,
                              letterSpacing: -.6,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: context.l10n.copy392837d566,
                  onPressed: () => showGoalsSheet(context),
                  icon: const Icon(Icons.track_changes_rounded),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (sessionState.hasError)
              GlassCard(
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_rounded),
                    const SizedBox(width: 12),
                    Expanded(child: Text(context.l10n.copy694eea04f8)),
                    TextButton(
                      onPressed: () => ref.invalidate(sessionsProvider),
                      child: Text(context.l10n.copy2cd6945de5),
                    ),
                  ],
                ),
              ),
            if (sessionState.isLoading)
              const LinearProgressIndicator(minHeight: 2),
            _TodayCard(totals: today),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _SmallMetric(
                    title: context.l10n.copyc4011a836e,
                    totals: week,
                    icon: Icons.date_range_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SmallMetric(
                    title: context.l10n.copy90075b23b2,
                    totals: all,
                    icon: Icons.all_inclusive_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const GoalSummaryCard(),
            const SizedBox(height: 26),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: context.fg.withValues(alpha: .055),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: StatsPeriod.values.map((period) {
                  final index = StatsPeriod.values.indexOf(period);
                  final selected = _period == period;
                  return Expanded(
                    child: Semantics(
                      selected: selected,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _period = period;
                            _recordLimit = 30;
                          });
                        },
                        child: AnimatedContainer(
                          duration: Duration(
                            milliseconds:
                                MediaQuery.disableAnimationsOf(context)
                                ? 0
                                : 250,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          decoration: BoxDecoration(
                            color: selected
                                ? context.fg.withValues(alpha: .11)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            context.t(
                              const ['日', '周', '月', '年'][index],
                              const ['Day', 'Week', 'Month', 'Year'][index],
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              color: selected ? context.fg : context.muted,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),
            GestureDetector(
              onHorizontalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0).abs() > 100) {
                  _move(details.primaryVelocity! < 0 ? 1 : -1);
                }
              },
              child: StatsSection(
                title: _rangeLabel(context, range),
                subtitle:
                    '${durationLabel(context, periodTotals.seconds)}  ·  ${context.l10n.message0fc646b1((periodTotals.pomodoros).toString())}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.l10n.copy9868208e88,
                      onPressed: () => _move(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: context.l10n.copy959d0e0f6d,
                      onPressed: nextEnabled ? () => _move(1) : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                child: FocusTrendChart(
                  buckets: statistics.buckets(_period, _anchor),
                  period: _period,
                  onSelected: (bucket) => showFocusRecords(
                    context,
                    range: StatsRange(bucket.start, bucket.end),
                    title: _period == StatsPeriod.day
                        ? '${bucket.start.month}/${bucket.start.day} · ${clockLabel(bucket.start)}'
                        : context.l10n.message1605cd86(
                            (bucket.start.month).toString(),
                            (bucket.start.day).toString(),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (statistics.sessions.any((session) => session.intervals == null))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  context.t(
                    '旧记录暂停区间未知，分时数据为估算。',
                    'Older records have unknown pause intervals; their time split is estimated.',
                  ),
                  style: TextStyle(
                    color: context.muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ),
            HourlyFocusChart(
              hours: statistics.hourlyDistribution(range: range),
            ),
            const SizedBox(height: 14),
            ProjectShareChart(
              shares: statistics.projectShares(range: range),
              projects: projects,
              taskShares: statistics.taskShares(
                projectId: _projectId,
                range: range,
              ),
              tasks: tasks,
              tasksLoaded: tasksState.hasValue,
              projectsLoaded: projectsState.hasValue,
              selectedId: _projectId,
              hasSelection: _filterProject,
              onSelected: (id) => setState(() {
                _projectId = id;
                _filterProject = true;
              }),
              onBack: () => setState(() => _filterProject = false),
            ),
            const SizedBox(height: 14),
            AnnualHeatmap(
              year: _heatmapYear,
              values: statistics.heatmap(_heatmapYear),
              onYearChanged: (year) => setState(() => _heatmapYear = year),
              onDaySelected: (day) => showFocusRecords(
                context,
                range: periodRange(StatsPeriod.day, day),
                title: context.l10n.message1605cd86(
                  (day.month).toString(),
                  (day.day).toString(),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.copyb1381ce48f,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showRecordEditor(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.l10n.copy723e7e56b1),
                ),
              ],
            ),
            if (_filterProject)
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text(
                    selectedProject?.name ?? context.l10n.copy7eb94f2df2,
                  ),
                  onDeleted: () => setState(() => _filterProject = false),
                ),
              ),
            if (records.isEmpty)
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 25),
                  child: Column(
                    children: [
                      Icon(Icons.spa_outlined, color: context.accent, size: 30),
                      const SizedBox(height: 14),
                      Text(
                        context.l10n.copy6277d13dd0,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        context.l10n.copy5006b86cfb,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.muted,
                          fontSize: 12,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => showRecordEditor(context),
                        child: Text(context.l10n.copy8b3d5bc2b6),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              FocusTimeline(
                records: records.take(_recordLimit).toList(),
                projects: projects,
              ),
              if (records.length > _recordLimit)
                TextButton(
                  onPressed: () => setState(() => _recordLimit += 30),
                  child: Text(context.l10n.copy84f0e93930),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.totals});
  final FocusTotals totals;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: context.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.l10n.copy0dbef4ae65,
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
            const Spacer(),
            Icon(Icons.wb_twilight_rounded, color: context.accent, size: 22),
          ],
        ),
        const SizedBox(height: 18),
        TweenAnimationBuilder<double>(
          tween: Tween(end: totals.seconds / 60),
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 700,
          ),
          curve: Curves.easeOutCubic,
          builder: (context, minutes, _) => Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 8,
            children: [
              Text(
                '${minutes.floor()}',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontWeight: FontWeight.w300,
                  letterSpacing: -2,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Text(
                  context.l10n.copy5062d0dde2,
                  style: TextStyle(color: context.muted, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TweenAnimationBuilder<double>(
          tween: Tween(end: totals.pomodoros.toDouble()),
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 600,
          ),
          builder: (context, number, _) => Text(
            context.l10n.messagef62f939d((number.round()).toString()),
            style: TextStyle(fontSize: 12, color: context.muted),
          ),
        ),
      ],
    ),
  );
}

class _SmallMetric extends StatelessWidget {
  const _SmallMetric({
    required this.title,
    required this.totals,
    required this.icon,
  });
  final String title;
  final FocusTotals totals;
  final IconData icon;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 11, color: context.muted),
              ),
            ),
            Icon(icon, size: 15, color: context.muted),
          ],
        ),
        const SizedBox(height: 12),
        TweenAnimationBuilder<double>(
          tween: Tween(end: totals.seconds.toDouble()),
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 700,
          ),
          builder: (context, seconds, _) => Text(
            durationLabel(context, seconds.round()),
            maxLines: 2,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          context.l10n.message0fc646b1((totals.pomodoros).toString()),
          style: TextStyle(fontSize: 10, color: context.muted),
        ),
      ],
    ),
  );
}
