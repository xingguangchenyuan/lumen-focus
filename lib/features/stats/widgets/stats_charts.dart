import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../providers/stats_calculations.dart';
import '../view/record_editor.dart';

class StatsSection extends StatelessWidget {
  const StatsSection({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 22),
        child,
      ],
    ),
  );
}

class FocusTrendChart extends StatelessWidget {
  const FocusTrendChart({
    super.key,
    required this.buckets,
    required this.period,
    required this.onSelected,
  });
  final List<FocusBucket> buckets;
  final StatsPeriod period;
  final ValueChanged<FocusBucket> onSelected;

  @override
  Widget build(BuildContext context) {
    final peak = buckets.fold<double>(
      0,
      (value, item) => math.max(value, item.minutes),
    );
    final maxY = peak == 0 ? 60.0 : (peak / 30).ceil() * 30.0;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: context.l10n.copya9bf15a27b,
      child: SizedBox(
        height: 190,
        child: LayoutBuilder(
          builder: (context, constraints) => BarChart(
            duration: Duration(milliseconds: reduced ? 0 : 300),
            BarChartData(
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              barGroups: List.generate(
                buckets.length,
                (i) => BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: buckets[i].minutes,
                      width: math.min(
                        17,
                        (constraints.maxWidth - 34) / buckets.length * .56,
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(5),
                      ),
                      color: sameDay(buckets[i].start, DateTime.now())
                          ? context.accent
                          : context.accent.withValues(alpha: .68),
                      backDrawRodData: BackgroundBarChartRodData(
                        show: true,
                        toY: maxY,
                        color: context.fg.withValues(alpha: .035),
                      ),
                    ),
                  ],
                ),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                touchCallback: (event, response) {
                  if (event is FlTapUpEvent && response?.spot != null) {
                    final index = response!.spot!.touchedBarGroupIndex;
                    onSelected(buckets[index]);
                  }
                },
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) =>
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                    durationLabel(context, buckets[group.x].seconds),
                    TextStyle(
                      color: context.fg,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 3,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: context.fg.withValues(alpha: .06),
                  strokeWidth: 1,
                  dashArray: [3, 5],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 32,
                    interval: maxY / 3,
                    getTitlesWidget: (value, meta) => Text(
                      value >= 60
                          ? '${(value / 60).toStringAsFixed(value % 60 == 0 ? 0 : 1)}h'
                          : '${value.toInt()}m',
                      style: TextStyle(color: context.muted, fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= buckets.length) {
                        return const SizedBox.shrink();
                      }
                      final date = buckets[i].start;
                      String label;
                      switch (period) {
                        case StatsPeriod.day:
                          label = i % 6 == 0 || i == 23 ? '${date.hour}' : '';
                        case StatsPeriod.week:
                          const zh = ['一', '二', '三', '四', '五', '六', '日'];
                          const en = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                          label = context.t(zh[i], en[i]);
                        case StatsPeriod.month:
                          label =
                              i == 0 ||
                                  (i + 1) % 7 == 0 ||
                                  i == buckets.length - 1
                              ? '${date.day}'
                              : '';
                        case StatsPeriod.year:
                          label = i % 2 == 0
                              ? context.l10n.message34b0f793(
                                  (date.month).toString(),
                                )
                              : '';
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          label,
                          style: TextStyle(color: context.muted, fontSize: 10),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HourlyFocusChart extends StatelessWidget {
  const HourlyFocusChart({super.key, required this.hours});
  final List<int> hours;

  @override
  Widget build(BuildContext context) {
    final peak = hours.reduce(math.max);
    final peakHour = hours.indexOf(peak);
    return StatsSection(
      title: context.l10n.copyb1e6ac2ace,
      subtitle: peak == 0
          ? context.l10n.copy33f1d3b2fe
          : context.l10n.message310e6a7d(
              (peakHour.toString().padLeft(2, '0')).toString(),
            ),
      child: Column(
        children: [
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(
                24,
                (i) => Expanded(
                  child: Tooltip(
                    message:
                        '${i.toString().padLeft(2, '0')}:00 · ${durationLabel(context, hours[i])}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: AnimatedContainer(
                        duration: Duration(
                          milliseconds: MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : 300,
                        ),
                        height: peak == 0
                            ? 4
                            : math.max(4, hours[i] / peak * 76),
                        decoration: BoxDecoration(
                          color: hours[i] == peak && peak > 0
                              ? const Color(0xFF91C7B5)
                              : context.accent.withValues(
                                  alpha: hours[i] == 0 ? .12 : .4,
                                ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: ['00', '06', '12', '18', '24']
                .map(
                  (label) => Text(
                    label,
                    style: TextStyle(color: context.muted, fontSize: 10),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class ProjectShareChart extends StatelessWidget {
  const ProjectShareChart({
    super.key,
    required this.shares,
    required this.projects,
    required this.taskShares,
    required this.tasks,
    required this.onSelected,
    required this.onBack,
    this.tasksLoaded = false,
    this.projectsLoaded = false,
    this.selectedId,
    this.hasSelection = false,
  });
  final List<ProjectShare> shares;
  final List<FocusProject> projects;
  final List<TaskShare> taskShares;
  final List<FocusTask> tasks;
  final bool tasksLoaded;
  final bool projectsLoaded;
  final String? selectedId;
  final bool hasSelection;
  final ValueChanged<String?> onSelected;
  final VoidCallback onBack;

  Color _color(BuildContext context, String? id) =>
      projects.where((project) => project.id == id).firstOrNull == null
      ? context.accent.withValues(alpha: .6)
      : Color(projects.firstWhere((project) => project.id == id).color);

  String _groupName(BuildContext context, String? id) {
    if (id == null) return context.t('未分组', 'Ungrouped');
    final project = projects.where((project) => project.id == id).firstOrNull;
    if (project != null) return project.name;
    final status = projectsLoaded
        ? context.t('已删除分组', 'Deleted group')
        : context.t('未知分组', 'Unknown group');
    final suffix = id.length > 6 ? id.substring(0, 6) : id;
    return '$status · $suffix';
  }

  Widget _taskDetails(BuildContext context) {
    if (taskShares.isEmpty) {
      return SizedBox(
        height: 90,
        child: Center(
          child: Text(
            context.t(
              '此分组在所选时间段没有任务用时',
              'No task time in this group for this period',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted),
          ),
        ),
      );
    }
    final total = taskShares.fold<int>(0, (sum, item) => sum + item.seconds);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(child: Text(context.t('分组合计', 'Group total'))),
              Text(
                durationLabel(context, total),
                style: TextStyle(
                  color: context.accent,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 22),
        ...taskShares.map((share) {
          final task = share.taskId == null
              ? null
              : tasks.where((item) => item.id == share.taskId).firstOrNull;
          final deleted = tasksLoaded && share.taskId != null && task == null;
          final title = share.taskId == null
              ? context.t('未关联任务', 'Unassigned')
              : task?.title ??
                    (share.title?.trim().isNotEmpty == true
                        ? share.title!.trim()
                        : context.t('已删除任务', 'Deleted task'));
          return Padding(
            key: ValueKey('task-share:${share.taskId ?? 'unassigned'}'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _color(context, selectedId),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                      if (deleted)
                        Text(
                          context.t('已删除任务', 'Deleted task'),
                          style: TextStyle(color: context.muted, fontSize: 10),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  durationLabel(context, share.seconds),
                  style: TextStyle(
                    color: context.muted,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = shares.fold<int>(0, (sum, item) => sum + item.seconds);
    return StatsSection(
      title: hasSelection
          ? _groupName(context, selectedId)
          : context.l10n.copy5acea48977,
      subtitle: hasSelection
          ? context.t('此分组的任务用时', 'Task time within this group')
          : context.t(
              '点击分组扇形或图例，查看任务用时',
              'Tap a group slice or legend to view task time',
            ),
      trailing: hasSelection
          ? IconButton(
              tooltip: context.t('返回分组总览', 'Back to group overview'),
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            )
          : null,
      child: hasSelection
          ? _taskDetails(context)
          : shares.isEmpty
          ? SizedBox(
              height: 130,
              child: Center(
                child: Text(
                  context.l10n.copy86bd85a49b,
                  style: TextStyle(color: context.muted),
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 270;
                final chart = SizedBox.square(
                  dimension: 128,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        duration: Duration(
                          milliseconds: MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : 300,
                        ),
                        PieChartData(
                          centerSpaceRadius: 44,
                          sectionsSpace: 3,
                          startDegreeOffset: -90,
                          sections: shares
                              .map(
                                (share) => PieChartSectionData(
                                  value: share.seconds.toDouble(),
                                  color: _color(context, share.projectId),
                                  radius:
                                      hasSelection &&
                                          selectedId == share.projectId
                                      ? 17
                                      : 12,
                                  showTitle: false,
                                ),
                              )
                              .toList(),
                          pieTouchData: PieTouchData(
                            touchCallback: (event, response) {
                              final index =
                                  response?.touchedSection?.touchedSectionIndex;
                              if (event is FlTapUpEvent &&
                                  index != null &&
                                  index >= 0 &&
                                  index < shares.length) {
                                onSelected(shares[index].projectId);
                              }
                            },
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            (total / 3600).toStringAsFixed(1),
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          Text(
                            context.l10n.copyee26243ccb,
                            style: TextStyle(
                              color: context.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
                final legend = Column(
                  children: shares.map((share) {
                    final selected =
                        hasSelection && selectedId == share.projectId;
                    return InkWell(
                      onTap: () => onSelected(share.projectId),
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _color(context, share.projectId),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  _groupName(context, share.projectId),
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${(share.seconds / total * 100).round()}%',
                                style: TextStyle(
                                  color: selected
                                      ? context.accent
                                      : context.muted,
                                  fontSize: 12,
                                ),
                              ),
                              if (selected)
                                Padding(
                                  padding: const EdgeInsets.only(left: 5),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 14,
                                    color: context.accent,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
                return narrow
                    ? Column(
                        children: [chart, const SizedBox(height: 12), legend],
                      )
                    : Row(
                        children: [
                          chart,
                          const SizedBox(width: 20),
                          Expanded(child: legend),
                        ],
                      );
              },
            ),
    );
  }
}

class AnnualHeatmap extends StatelessWidget {
  const AnnualHeatmap({
    super.key,
    required this.year,
    required this.values,
    required this.onDaySelected,
    required this.onYearChanged,
  });
  final int year;
  final Map<DateTime, int> values;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<int> onYearChanged;

  Color _color(BuildContext context, int seconds) {
    if (seconds == 0) return context.fg.withValues(alpha: .065);
    final level = seconds < 1800
        ? .26
        : seconds < 3600
        ? .48
        : seconds < 7200
        ? .72
        : 1.0;
    return context.accent.withValues(alpha: level);
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(year);
    final gridStart = first.subtract(Duration(days: first.weekday - 1));
    final last = DateTime(year + 1).subtract(const Duration(days: 1));
    final columns = (last.difference(gridStart).inDays / 7).floor() + 1;
    final max = values.values.isEmpty ? 0 : values.values.reduce(math.max);
    return StatsSection(
      title: context.l10n.copy279031b7ed,
      subtitle: context.l10n.messagee544c588((values.length).toString()),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.l10n.copy635fda84e6,
            onPressed: () => onYearChanged(year - 1),
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
          ),
          Text('$year', style: TextStyle(color: context.muted, fontSize: 12)),
          IconButton(
            tooltip: context.l10n.copy1211c97259,
            onPressed: year < DateTime.now().year
                ? () => onYearChanged(year + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 20, right: 8),
                child: Column(
                  children: List.generate(
                    7,
                    (i) => SizedBox(
                      height: 14,
                      child: Text(
                        i == 0
                            ? context.l10n.copye397a4bd6b
                            : i == 2
                            ? context.l10n.copy85dee2f1a9
                            : i == 4
                            ? context.l10n.copya1e69d74b2
                            : '',
                        style: TextStyle(color: context.muted, fontSize: 8),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: year == DateTime.now().year,
                  child: SizedBox(
                    width: columns * 14.0,
                    child: Column(
                      children: [
                        SizedBox(
                          height: 20,
                          child: Stack(
                            children: List.generate(12, (index) {
                              final month = DateTime(year, index + 1);
                              final col =
                                  month.difference(gridStart).inDays ~/ 7;
                              return Positioned(
                                left: col * 14,
                                top: 0,
                                child: Text(
                                  context.t(
                                    '${index + 1}月',
                                    const [
                                      'Jan',
                                      'Feb',
                                      'Mar',
                                      'Apr',
                                      'May',
                                      'Jun',
                                      'Jul',
                                      'Aug',
                                      'Sep',
                                      'Oct',
                                      'Nov',
                                      'Dec',
                                    ][index],
                                  ),
                                  style: TextStyle(
                                    color: context.muted,
                                    fontSize: 9,
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                        Row(
                          children: List.generate(
                            columns,
                            (col) => Column(
                              children: List.generate(7, (row) {
                                final date = DateTime(
                                  gridStart.year,
                                  gridStart.month,
                                  gridStart.day + col * 7 + row,
                                );
                                final valid =
                                    date.year == year &&
                                    !date.isAfter(dayStart(DateTime.now()));
                                final seconds = values[date] ?? 0;
                                return Tooltip(
                                  message:
                                      '${dateKey(date)} · ${durationLabel(context, seconds)}',
                                  child: Semantics(
                                    button: valid,
                                    label:
                                        '${dateKey(date)}, ${durationLabel(context, seconds)}',
                                    child: GestureDetector(
                                      onTap: valid
                                          ? () => onDaySelected(date)
                                          : null,
                                      child: Container(
                                        width: 11,
                                        height: 11,
                                        margin: const EdgeInsets.only(
                                          right: 3,
                                          bottom: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: valid
                                              ? _color(context, seconds)
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            2.5,
                                          ),
                                          border: sameDay(date, DateTime.now())
                                              ? Border.all(
                                                  color: context.accent,
                                                  width: 1,
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 20,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.copy99e64e23d8,
                    style: TextStyle(color: context.muted, fontSize: 10),
                  ),
                  const SizedBox(width: 5),
                  ...[0, 900, 1800, 3600, 7200].map(
                    (seconds) => Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(left: 3),
                      decoration: BoxDecoration(
                        color: _color(context, seconds),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    context.l10n.copy641af594da,
                    style: TextStyle(color: context.muted, fontSize: 10),
                  ),
                ],
              ),
              Text(
                context.l10n.message1ac09f56(
                  (durationLabel(context, max)).toString(),
                ),
                style: TextStyle(color: context.muted, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
