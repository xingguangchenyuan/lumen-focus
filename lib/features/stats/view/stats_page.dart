import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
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
  DateTime? _selectedDate;
  int _heatmapYear = DateTime.now().year;
  String? _projectId;
  bool _filterProject = false;
  int _recordLimit = 30;
  _StatsPageData? _cachedData;

  void _move(int delta) {
    final today = ref.read(activeCivilDayProvider);
    final next = shiftPeriod(_period, _selectedDate ?? today, delta);
    final range = periodRange(_period, next);
    if (range.start.isAfter(today)) return;
    context.haptics.selectionClick();
    setState(() {
      _selectedDate = range.contains(today) ? null : next;
      _recordLimit = 30;
    });
  }

  String _rangeLabel(BuildContext context, StatsRange range) {
    final last = DateTime(range.end.year, range.end.month, range.end.day - 1);
    switch (_period) {
      case StatsPeriod.day:
        return context.l10n.messagea39ec421(
          (range.start.year).toString(),
          (range.start.month).toString(),
          (range.start.day).toString(),
        );
      case StatsPeriod.week:
        final dates =
            '${range.start.month}.${range.start.day.toString().padLeft(2, '0')} – ${last.month}.${last.day.toString().padLeft(2, '0')}';
        if (_selectedDate == null) {
          return context.t('本周  $dates', 'This week  $dates');
        }
        return range.start.year == ref.read(activeCivilDayProvider).year
            ? dates
            : '${range.start.year} · $dates';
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
    final now = ref.watch(activeCivilDayProvider);
    final sessions = sessionState.value ?? const <FocusSession>[];
    var data = _cachedData;
    if (data == null || !data.isCurrent(sessions, now)) {
      data = _StatsPageData(sessions, now);
      _cachedData = data;
    }
    final range = periodRange(_period, _selectedDate ?? now);
    final periodData = data.period(_period, range);
    final records = periodData.recordsFor(
      projectId: _projectId,
      filterProject: _filterProject,
    );
    final selectedProject = projects
        .where((project) => project.id == _projectId)
        .firstOrNull;
    final nextEnabled = !range.end.isAfter(now);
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
          physics: const AlwaysScrollableScrollPhysics(),
          padding: LumenLayout.pagePadding(context),
          children: [
            LumenPageHeader(
              title: context.l10n.tabStats,
              subtitle: context.l10n.copy64ef9563ff,
              actions: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 176),
                child: TextButton.icon(
                  onPressed: () => showGlassSheet<void>(
                    context,
                    builder: (_) => const _AllTimeStatsSheet(),
                  ),
                  icon: const Icon(Icons.all_inclusive_rounded, size: 18),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(context.t('查看累计', 'View all time')),
                  ),
                ),
              ),
            ),
            if (sessionState.hasError) ...[
              GlassCard(
                child: Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, color: context.muted),
                    const SizedBox(width: 12),
                    Expanded(child: Text(context.l10n.copy694eea04f8)),
                    TextButton(
                      onPressed: () => ref.invalidate(sessionsProvider),
                      child: Text(context.t('重新加载', 'Reload records')),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumenLayout.cardGap),
            ],
            if (sessionState.isLoading) ...[
              LinearProgressIndicator(
                minHeight: 2,
                color: context.accent,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              ),
              const SizedBox(height: LumenLayout.cardGap),
            ],
            _PeriodPicker(
              selected: _period,
              onSelected: (period) {
                if (_period == period) return;
                context.haptics.selectionClick();
                setState(() {
                  _period = period;
                  if (periodRange(period, _selectedDate ?? now).contains(now)) {
                    _selectedDate = null;
                  }
                  _recordLimit = 30;
                });
              },
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0).abs() > 100) {
                  _move(details.primaryVelocity! < 0 ? 1 : -1);
                }
              },
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: context.l10n.copy9868208e88,
                        onPressed: () => _move(-1),
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: const Icon(Icons.chevron_left_rounded, size: 20),
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _rangeLabel(context, range),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.l10n.copy959d0e0f6d,
                        onPressed: nextEnabled ? () => _move(1) : null,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: const Icon(Icons.chevron_right_rounded, size: 20),
                      ),
                    ],
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final summary = _PeriodSummaryCard(
                        totals: periodData.totals,
                        sessionCount: periodData.sessionCount,
                        hasData: sessionState.hasValue,
                      );
                      final goals = GoalSummaryCard(
                        statistics: periodData.statistics,
                      );
                      if (constraints.maxWidth >= 720) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: LumenLayout.cardGap,
                          children: [
                            Expanded(child: summary),
                            Expanded(child: goals),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: LumenLayout.cardGap,
                        children: [summary, goals],
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: LumenLayout.sectionGap),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0).abs() > 100) {
                  _move(details.primaryVelocity! < 0 ? 1 : -1);
                }
              },
              child: StatsSection(
                title: context.t('专注趋势', 'Focus trend'),
                subtitle: switch (_period) {
                  StatsPeriod.day => context.t(
                    '每小时专注时长，点柱形查看记录',
                    'Focus by hour. Tap a bar for records.',
                  ),
                  StatsPeriod.week || StatsPeriod.month => context.t(
                    '每天的专注时长，点柱形查看记录',
                    'Focus by day. Tap a bar for records.',
                  ),
                  StatsPeriod.year => context.t(
                    '每月的专注时长，点柱形查看记录',
                    'Focus by month. Tap a bar for records.',
                  ),
                },
                child: FocusTrendChart(
                  buckets: periodData.buckets,
                  period: _period,
                  onSelected: (bucket) => showFocusRecords(
                    context,
                    range: StatsRange(bucket.start, bucket.end),
                    title: switch (_period) {
                      StatsPeriod.day =>
                        '${bucket.start.month}/${bucket.start.day} · ${clockLabel(bucket.start)}',
                      StatsPeriod.year => context.l10n.messagee17cf874(
                        bucket.start.year.toString(),
                        bucket.start.month.toString(),
                      ),
                      _ => context.l10n.message1605cd86(
                        bucket.start.month.toString(),
                        bucket.start.day.toString(),
                      ),
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: LumenLayout.cardGap),
            if (periodData.hasLegacySessions)
              Padding(
                padding: const EdgeInsets.only(bottom: LumenLayout.titleGap),
                child: Text(
                  context.t(
                    '旧记录暂停区间未知，分时数据为估算。',
                    'Time splits are estimated for older records without pause details.',
                  ),
                  style: TextStyle(
                    color: context.muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ),
            HourlyFocusChart(hours: periodData.hours),
            const SizedBox(height: LumenLayout.cardGap),
            ProjectShareChart(
              shares: periodData.projectShares,
              projects: projects,
              taskShares: _filterProject
                  ? periodData.taskShares(_projectId)
                  : const <TaskShare>[],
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
            const SizedBox(height: LumenLayout.cardGap),
            AnnualHeatmap(
              year: _heatmapYear,
              values: data.heatmap(_heatmapYear),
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
            const SizedBox(height: LumenLayout.sectionGap),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.copyb1381ce48f,
                    style: LumenLayout.sectionTitle(context),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showRecordEditor(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.l10n.copy723e7e56b1),
                ),
              ],
            ),
            const SizedBox(height: LumenLayout.titleGap),
            if (_filterProject) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text(
                    selectedProject?.name ?? context.l10n.copy7eb94f2df2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: () => setState(() => _filterProject = false),
                ),
              ),
              const SizedBox(height: LumenLayout.titleGap),
            ],
            if (sessionState.hasValue && records.isEmpty)
              _EmptyRecordsCard(
                filtered: _filterProject,
                onAdd: () => showRecordEditor(context),
              )
            else if (records.isNotEmpty) ...[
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

class _StatsPageData {
  _StatsPageData(this.sessions, DateTime now)
    : statistics = FocusStatistics(sessions),
      _timeZoneName = now.timeZoneName,
      _timeZoneOffset = now.timeZoneOffset;

  final List<FocusSession> sessions;
  final FocusStatistics statistics;
  final String _timeZoneName;
  final Duration _timeZoneOffset;
  final _periods = <StatsPeriod, _PeriodStatistics>{};
  int? _heatmapYear;
  Map<DateTime, int> _heatmap = const {};

  bool isCurrent(List<FocusSession> source, DateTime now) =>
      identical(sessions, source) &&
      _timeZoneName == now.timeZoneName &&
      _timeZoneOffset == now.timeZoneOffset;

  _PeriodStatistics period(StatsPeriod period, StatsRange range) {
    final cached = _periods[period];
    if (cached != null &&
        cached.range.start == range.start &&
        cached.range.end == range.end) {
      return cached;
    }
    return _periods[period] = _PeriodStatistics(statistics, period, range);
  }

  Map<DateTime, int> heatmap(int year) {
    if (_heatmapYear != year) {
      _heatmapYear = year;
      _heatmap = statistics.heatmap(year);
    }
    return _heatmap;
  }
}

class _PeriodStatistics {
  _PeriodStatistics(this.statistics, StatsPeriod period, this.range)
    : totals = statistics.totals(range: range),
      sessionCount = statistics.sessions
          .where((session) => FocusStatistics.secondsIn(session, range) > 0)
          .length,
      records = statistics.records(range: range),
      buckets = statistics.buckets(period, range.start),
      hours = statistics.hourlyDistribution(range: range),
      projectShares = statistics.projectShares(range: range);

  final FocusStatistics statistics;
  final StatsRange range;
  final FocusTotals totals;
  final int sessionCount;
  final List<FocusSession> records;
  late final bool hasLegacySessions = records.any(
    (session) => session.intervals == null,
  );
  final List<FocusBucket> buckets;
  final List<int> hours;
  final List<ProjectShare> projectShares;
  final _projectRecords = <String?, List<FocusSession>>{};
  final _taskShares = <String?, List<TaskShare>>{};

  List<FocusSession> recordsFor({
    required String? projectId,
    required bool filterProject,
  }) => filterProject
      ? _projectRecords.putIfAbsent(
          projectId,
          () => records
              .where((session) => session.projectId == projectId)
              .toList(),
        )
      : records;

  List<TaskShare> taskShares(String? projectId) => _taskShares.putIfAbsent(
    projectId,
    () => statistics.taskShares(projectId: projectId, range: range),
  );
}

class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({required this.selected, required this.onSelected});

  final StatsPeriod selected;
  final ValueChanged<StatsPeriod> onSelected;

  @override
  Widget build(BuildContext context) {
    final labels = [
      context.t('日', 'Day'),
      context.t('周', 'Week'),
      context.t('月', 'Month'),
      context.t('年', 'Year'),
    ];
    return LumenSegmentedControl<StatsPeriod>(
      segments: [
        for (var index = 0; index < StatsPeriod.values.length; index++)
          ButtonSegment(
            value: StatsPeriod.values[index],
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(labels[index], maxLines: 1),
            ),
          ),
      ],
      value: selected,
      onChanged: onSelected,
    );
  }
}

class _PeriodSummaryCard extends StatelessWidget {
  const _PeriodSummaryCard({
    required this.totals,
    required this.sessionCount,
    required this.hasData,
  });

  final FocusTotals totals;
  final int sessionCount;
  final bool hasData;

  @override
  Widget build(BuildContext context) {
    final average = hasData && sessionCount > 0
        ? durationLabel(context, totals.seconds ~/ sessionCount)
        : '—';
    final count = hasData ? sessionCount.toString() : '—';
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: _SummaryMetric(
                  icon: Icons.timer_outlined,
                  label: context.t('专注时长', 'Focus time'),
                  value: hasData ? durationLabel(context, totals.seconds) : '—',
                ),
              ),
              const SizedBox(width: LumenLayout.cardGap),
              Expanded(
                flex: 2,
                child: _SummaryMetric(
                  icon: Icons.check_circle_outline_rounded,
                  label: context.t('完成番茄', 'Pomodoros'),
                  value: hasData ? totals.pomodoros.toString() : '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: LumenLayout.cardGap),
          const Divider(height: 1),
          const SizedBox(height: LumenLayout.rowGap),
          DefaultTextStyle.merge(
            style: TextStyle(color: context.muted, fontSize: 12, height: 1.5),
            child: Wrap(
              spacing: LumenLayout.cardGap,
              runSpacing: LumenLayout.subtitleGap,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(context.t('专注次数  $count', 'Sessions  $count')),
                Text(context.t('单次平均  $average', 'Average  $average')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: context.accentText),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: context.muted, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: LumenLayout.subtitleGap),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: context.fg,
              fontSize: 28,
              height: 1.3,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

class _EmptyRecordsCard extends StatelessWidget {
  const _EmptyRecordsCard({required this.filtered, required this.onAdd});

  final bool filtered;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.symmetric(
      horizontal: LumenLayout.cardPadding,
      vertical: LumenLayout.sectionGap,
    ),
    child: Column(
      children: [
        Icon(Icons.spa_outlined, color: context.accentText, size: 30),
        const SizedBox(height: LumenLayout.cardGap),
        Text(
          filtered
              ? context.t(
                  '这个清单在所选周期没有记录',
                  'No records for this list in this period',
                )
              : context.l10n.copy6277d13dd0,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: LumenLayout.subtitleGap),
        Text(
          context.l10n.copy5006b86cfb,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.muted, fontSize: 12, height: 1.6),
        ),
        const SizedBox(height: LumenLayout.titleGap),
        TextButton(onPressed: onAdd, child: Text(context.l10n.copy8b3d5bc2b6)),
      ],
    ),
  );
}

class _AllTimeStatsSheet extends ConsumerWidget {
  const _AllTimeStatsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionState = ref.watch(sessionsProvider);
    final projects =
        ref.watch(projectsProvider).asData?.value ?? <FocusProject>[];
    final sessions = sessionState.value ?? <FocusSession>[];
    final statistics = FocusStatistics(sessions);
    final totals = statistics.totals();
    final records = statistics.records();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .84,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        children: [
          LumenSheetHeader(
            title: context.t('累计专注', 'All time'),
            trailing: IconButton(
              onPressed: () => showRecordEditor(context),
              icon: Icon(Icons.add_rounded, color: context.accentText),
              tooltip: context.l10n.copy723e7e56b1,
            ),
          ),
          const SizedBox(height: 12),
          if (sessionState.isLoading && !sessionState.hasValue)
            const LinearProgressIndicator(minHeight: 2),
          if (sessionState.hasError)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(child: Text(context.l10n.copy694eea04f8)),
                  TextButton(
                    onPressed: () => ref.invalidate(sessionsProvider),
                    child: Text(context.t('重试', 'Retry')),
                  ),
                ],
              ),
            ),
          _PeriodSummaryCard(
            totals: totals,
            sessionCount: statistics.sessions.length,
            hasData: sessionState.hasValue,
          ),
          const SizedBox(height: 14),
          Text(
            context.t('全部记录', 'All records'),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          if (sessionState.hasValue && records.isEmpty)
            _EmptyRecordsCard(
              filtered: false,
              onAdd: () => showRecordEditor(context),
            )
          else if (records.isNotEmpty)
            FocusTimeline(records: records, projects: projects),
        ],
      ),
    );
  }
}
