import 'package:material_ui/material_ui.dart';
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
  _StatsPageData? _cachedData;

  void _move(int delta) {
    final next = shiftPeriod(_period, _anchor, delta);
    if (periodRange(_period, next).start.isAfter(DateTime.now())) return;
    context.haptics.selectionClick();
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
    final now = DateTime.now();
    final sessions = sessionState.asData?.value ?? const <FocusSession>[];
    var data = _cachedData;
    if (data == null || !data.isCurrent(sessions, now)) {
      data = _StatsPageData(sessions, now);
      _cachedData = data;
    }
    final range = periodRange(_period, _anchor);
    final periodData = data.period(_period, range);
    final records = periodData.recordsFor(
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
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.tabStats,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w400,
                    fontSize: 28,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.copy64ef9563ff,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: context.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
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
              const SizedBox(height: 16),
            ],
            if (sessionState.isLoading) ...[
              LinearProgressIndicator(
                minHeight: 2,
                color: context.accent,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              ),
              const SizedBox(height: 16),
            ],
            _PeriodPicker(
              selected: _period,
              onSelected: (period) {
                if (_period == period) return;
                context.haptics.selectionClick();
                setState(() {
                  _period = period;
                  _recordLimit = 30;
                });
              },
              onAllTime: () => showGlassSheet<void>(
                context,
                builder: (_) => const _AllTimeStatsSheet(),
              ),
            ),
            const SizedBox(height: 12),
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
                  const SizedBox(height: 8),
                  _PeriodSummaryCard(
                    totals: periodData.totals,
                    sessionCount: periodData.sessionCount,
                    hasData: sessionState.hasValue,
                    isLoading: sessionState.isLoading,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('目标与徽章', 'Goals & badges'),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton.filledTonal(
                  key: const ValueKey('stats-goals-button'),
                  tooltip: context.t('查看目标', 'View goals'),
                  onPressed: () => showGoalsSheet(context),
                  icon: const Icon(Icons.track_changes_outlined, size: 20),
                ),
                IconButton.filledTonal(
                  key: const ValueKey('stats-badges-button'),
                  tooltip: context.t('查看徽章', 'View badges'),
                  onPressed: () => showBadgesSheet(context),
                  icon: const Icon(Icons.workspace_premium_outlined, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const GoalSummaryCard(),
            const SizedBox(height: 24),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0).abs() > 100) {
                  _move(details.primaryVelocity! < 0 ? 1 : -1);
                }
              },
              child: StatsSection(
                title: context.t('专注趋势', 'Focus trend'),
                subtitle: context.t(
                  '轻点柱形，查看当时的记录',
                  'Tap a bar to view its records',
                ),
                child: FocusTrendChart(
                  buckets: periodData.buckets,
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
            const SizedBox(height: 16),
            if (data.hasLegacySessions)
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
            HourlyFocusChart(hours: periodData.hours),
            const SizedBox(height: 16),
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
            const SizedBox(height: 16),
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
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.copyb1381ce48f,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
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
      _timeZoneOffset = now.timeZoneOffset {
    hasLegacySessions = statistics.sessions.any(
      (session) => session.intervals == null,
    );
  }

  final List<FocusSession> sessions;
  final FocusStatistics statistics;
  final String _timeZoneName;
  final Duration _timeZoneOffset;
  late final bool hasLegacySessions;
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
  const _PeriodPicker({
    required this.selected,
    required this.onSelected,
    required this.onAllTime,
  });

  final StatsPeriod selected;
  final ValueChanged<StatsPeriod> onSelected;
  final VoidCallback onAllTime;

  @override
  Widget build(BuildContext context) {
    final labels = [
      context.t('日', 'Day'),
      context.t('周', 'Week'),
      context.t('月', 'Month'),
      context.t('年', 'Year'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumenSegmentedControl<StatsPeriod>(
          segments: [
            for (var index = 0; index < StatsPeriod.values.length; index++)
              ButtonSegment(
                value: StatsPeriod.values[index],
                label: Text(labels[index]),
              ),
          ],
          value: selected,
          onChanged: onSelected,
          selectedForegroundColor: context.accent,
          foregroundColor: context.muted,
          indicatorColor: context.accent.withValues(alpha: .14),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onAllTime,
            icon: Icon(
              Icons.all_inclusive_rounded,
              color: context.accent,
              size: 18,
            ),
            label: Text(context.t('查看累计', 'View all time')),
          ),
        ),
      ],
    );
  }
}

class _PeriodSummaryCard extends StatelessWidget {
  const _PeriodSummaryCard({
    required this.totals,
    required this.sessionCount,
    required this.hasData,
    required this.isLoading,
  });

  final FocusTotals totals;
  final int sessionCount;
  final bool hasData;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final average = sessionCount == 0
        ? null
        : durationLabel(context, totals.seconds ~/ sessionCount);
    final duration = !hasData && isLoading
        ? context.t('加载中…', 'Loading…')
        : durationLabel(context, totals.seconds);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: context.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                context.t('周期摘要', 'Period summary'),
                style: TextStyle(
                  color: context.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _SummaryMetric(
                  label: context.t('专注时长', 'Focus time'),
                  value: duration,
                  valueStyle: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(
                        color: context.fg,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
              Expanded(
                flex: 3,
                child: _SummaryMetric(
                  label: context.t('专注次数', 'Sessions'),
                  value: '$sessionCount',
                ),
              ),
              Expanded(
                flex: 4,
                child: _SummaryMetric(
                  label: context.t('单次平均', 'Average'),
                  value: average ?? '—',
                ),
              ),
            ],
          ),
          if (totals.pomodoros > 0) ...[
            const SizedBox(height: 14),
            Text(
              context.l10n.message0fc646b1(totals.pomodoros.toString()),
              style: TextStyle(fontSize: 11, color: context.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.valueStyle,
  });

  final String label;
  final String value;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.muted, fontSize: 11),
      ),
      const SizedBox(height: 7),
      Text(
        value,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style:
            valueStyle ??
            Theme.of(context).textTheme.titleMedium?.copyWith(
              color: context.fg,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    ],
  );
}

class _EmptyRecordsCard extends StatelessWidget {
  const _EmptyRecordsCard({required this.filtered, required this.onAdd});

  final bool filtered;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 25),
    child: Column(
      children: [
        Icon(Icons.spa_outlined, color: context.accent, size: 30),
        const SizedBox(height: 14),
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
        const SizedBox(height: 7),
        Text(
          context.l10n.copy5006b86cfb,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.muted, fontSize: 12, height: 1.6),
        ),
        const SizedBox(height: 12),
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
    final sessions = sessionState.asData?.value ?? <FocusSession>[];
    final statistics = FocusStatistics(sessions);
    final totals = statistics.totals();
    final records = statistics.records();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .84,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('累计专注', 'All time'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showRecordEditor(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.l10n.copy723e7e56b1),
                ),
              ],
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
              isLoading: sessionState.isLoading,
            ),
            const SizedBox(height: 14),
            Text(
              context.t('全部记录', 'All records'),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: sessionState.hasValue && records.isEmpty
                  ? SingleChildScrollView(
                      child: _EmptyRecordsCard(
                        filtered: false,
                        onAdd: () => showRecordEditor(context),
                      ),
                    )
                  : sessionState.hasValue
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FocusTimeline(
                        records: records,
                        projects: projects,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
