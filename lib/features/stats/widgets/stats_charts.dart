import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/semantics.dart';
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
                  Text(title, style: LumenLayout.sectionTitle(context)),
                  if (subtitle != null) ...[
                    const SizedBox(height: LumenLayout.subtitleGap),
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
        const SizedBox(height: LumenLayout.cardPadding),
        child,
      ],
    ),
  );
}

String _hour(int hour) => '${hour.toString().padLeft(2, '0')}:00';

String _month(BuildContext context, int month) {
  const names = [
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
  ];
  return context.t('$month月', names[month - 1]);
}

// Use one duration unit per axis and whole-number steps on every grid line.
class _DurationScale {
  _DurationScale(double peakMinutes)
    : step = switch (peakMinutes) {
        0 => 20,
        <= 3 => 1,
        <= 15 => 5,
        <= 30 => 10,
        <= 60 => 20,
        <= 90 => 30,
        _ => (peakMinutes / 180).ceil() * 60.0,
      };

  final double step;
  double get maximum => step * 3;

  String label(BuildContext context, double minutes) {
    if (step >= 60) {
      final hours = (minutes / 60).round();
      return context.t('$hours 小时', '$hours h');
    }
    return context.t('${minutes.round()} 分钟', '${minutes.round()} min');
  }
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

  String _tick(BuildContext context, int index, bool compact) {
    final date = buckets[index].start;
    final last = index == buckets.length - 1;
    switch (period) {
      case StatsPeriod.day:
        return last || date.hour % (compact ? 12 : 6) == 0
            ? _hour(date.hour)
            : '';
      case StatsPeriod.week:
        const zh = ['一', '二', '三', '四', '五', '六', '日'];
        const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        final day = date.weekday - 1;
        return compact
            ? context.t(zh[day], en[day].substring(0, 2))
            : context.t('周${zh[day]}', en[day]);
      case StatsPeriod.month:
        // Leave space for the final day, including short and leap Februaries.
        final regular = index % (compact ? 14 : 7) == 0 && index < 28;
        return last || regular ? context.t('${date.day}日', '${date.day}') : '';
      case StatsPeriod.year:
        return index % (compact ? 3 : 2) == 0
            ? _month(context, date.month)
            : '';
    }
  }

  String _periodLabel(BuildContext context, FocusBucket bucket) {
    final start = bucket.start;
    return switch (period) {
      StatsPeriod.day =>
        '${_hour(start.hour)}–${_hour(bucket.end.hour == 0 ? 24 : bucket.end.hour)}',
      StatsPeriod.week || StatsPeriod.month => MaterialLocalizations.of(
        context,
      ).formatShortMonthDay(start),
      StatsPeriod.year => _month(context, start.month),
    };
  }

  String _tooltip(BuildContext context, FocusBucket bucket) =>
      '${_periodLabel(context, bucket)} · ${durationLabel(context, bucket.seconds)}';

  String _accessibleBucketLabel(BuildContext context, FocusBucket bucket) =>
      '${_periodLabel(context, bucket)}, ${durationLabel(context, bucket.seconds)}';

  Map<CustomSemanticsAction, VoidCallback> _bucketActions(
    BuildContext context,
  ) => {
    for (final bucket in buckets)
      CustomSemanticsAction(
        label: context.t(
          '查看${_accessibleBucketLabel(context, bucket)}的记录',
          'View records for ${_accessibleBucketLabel(context, bucket)}',
        ),
      ): () =>
          onSelected(bucket),
  };

  String _accessibleChartLabel(BuildContext context) =>
      context.l10n.copya9bf15a27b;

  @override
  Widget build(BuildContext context) {
    final peak = buckets.fold<double>(
      0,
      (value, item) => math.max(value, item.minutes),
    );
    final scale = _DurationScale(peak);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final labelSize = MediaQuery.textScalerOf(context).scale(10);
    final axisWidth = labelSize * 4.2;
    final tickStyle = TextStyle(fontSize: 10, color: context.muted);
    return Semantics(
      key: const ValueKey('focus-trend-accessibility'),
      label: _accessibleChartLabel(context),
      customSemanticsActions: _bucketActions(context),
      child: SizedBox(
        height: 190,
        child: LayoutBuilder(
          builder: (context, constraints) => BarChart(
            duration: Duration(milliseconds: reduced ? 0 : 300),
            BarChartData(
              minY: 0,
              maxY: scale.maximum,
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
                        (constraints.maxWidth - axisWidth) /
                            buckets.length *
                            .56,
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(5),
                      ),
                      color: context.accent,
                      backDrawRodData: BackgroundBarChartRodData(
                        show: true,
                        toY: scale.maximum,
                        color: context.fg.withValues(alpha: .035),
                      ),
                    ),
                  ],
                ),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                allowTouchBarBackDraw: true,
                touchCallback: (event, response) {
                  if (event is FlTapUpEvent && response?.spot != null) {
                    final index = response!.spot!.touchedBarGroupIndex;
                    onSelected(buckets[index]);
                  }
                },
                touchTooltipData: BarTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) =>
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                    _tooltip(context, buckets[group.x]),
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
                horizontalInterval: scale.step,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: context.fg.withValues(alpha: .1),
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
                    reservedSize: axisWidth,
                    interval: scale.step,
                    getTitlesWidget: (value, meta) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        scale.label(context, value),
                        style: tickStyle,
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: LumenLayout.titleGap + labelSize * 1.5,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (index < 0 || index >= buckets.length) {
                        return const SizedBox.shrink();
                      }
                      final compact = meta.parentAxisSize < labelSize * 20;
                      final label = _tick(context, index, compact);
                      if (label.isEmpty) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        fitInside: SideTitleFitInsideData.fromTitleMeta(
                          meta,
                          distanceFromEdge: 0,
                        ),
                        child: Text(label, style: tickStyle),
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

  String _range(int hour) => '${_hour(hour)}–${_hour(hour + 1)}';

  String _summary(BuildContext context, int peak) {
    if (peak == 0) {
      return context.t('所选周期暂无专注记录', 'No focus time in this period');
    }
    final duration = durationLabel(context, peak);
    final count = hours.where((value) => value == peak).length;
    if (count > 1) {
      return context.t(
        '$count 个时段并列最高，各 $duration',
        '$count peak hours · $duration each',
      );
    }
    final range = _range(hours.indexOf(peak));
    return context.t('高峰 $range，累计 $duration', 'Peak $range · $duration total');
  }

  @override
  Widget build(BuildContext context) {
    final peak = hours.reduce(math.max);
    final scale = _DurationScale(peak / 60);
    final labelSize = MediaQuery.textScalerOf(context).scale(10);
    final axisWidth = labelSize * 4.2;
    final tickStyle = TextStyle(fontSize: 10, color: context.muted);
    const plotHeight = 102.0;
    final pixelsPerSecond = plotHeight / (60 * scale.maximum);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);

    Widget hourBar(int hour) {
      final seconds = hours[hour];
      return Expanded(
        child: Tooltip(
          message: '${_range(hour)} · ${durationLabel(context, seconds)}',
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              widthFactor: .6,
              child: AnimatedContainer(
                duration: duration,
                height: seconds == 0
                    ? 0
                    : math.max(1, seconds * pixelsPerSecond),
                decoration: BoxDecoration(
                  color: seconds == peak
                      ? context.accent
                      : context.accent.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return StatsSection(
      title: context.t('24 小时分布', 'Focus by hour'),
      subtitle: _summary(context, peak),
      child: Column(
        children: [
          SizedBox(
            height: plotHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i <= 3; i++)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: i * plotHeight / 3,
                    child: FractionalTranslation(
                      translation: const Offset(0, .5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: axisWidth,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                scale.label(context, i * scale.step),
                                style: tickStyle,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              height: 1,
                              color: context.fg.withValues(alpha: .1),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(left: axisWidth),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List.generate(hours.length, hourBar),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LumenLayout.titleGap),
          Padding(
            padding: EdgeInsets.only(left: axisWidth),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final step = constraints.maxWidth < labelSize * 17 ? 12 : 6;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var hour = 0; hour <= 24; hour += step)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_hour(hour), style: tickStyle),
                        ),
                      ),
                  ],
                );
              },
            ),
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
                  color: context.accentText,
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
          : context.t('分组用时占比', 'Focus time by group'),
      subtitle: hasSelection
          ? context.t('此分组的任务用时', 'Task time within this group')
          : shares.isEmpty
          ? null
          : context.t(
              '点击扇区或图例查看任务用时',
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
          : total == 0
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
                final legendWidth =
                    MediaQuery.textScalerOf(context).scale(12) * 14;
                final narrow =
                    constraints.maxWidth <
                    128 + LumenLayout.cardGap + legendWidth;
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
                                  radius: 12,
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
                      IgnorePointer(
                        child: SizedBox.square(
                          dimension: 72,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    context.t('总计', 'Total'),
                                    style: TextStyle(
                                      color: context.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    durationLabel(context, total),
                                    style: LumenLayout.sectionTitle(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
                final legend = Column(
                  children: shares.map((share) {
                    final percent = share.seconds / total * 100;
                    final label = switch (percent) {
                      > 0 && < 1 => '<1%',
                      > 99 && < 100 => '>99%',
                      _ => '${percent.round()}%',
                    };
                    return InkWell(
                      onTap: () => onSelected(share.projectId),
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 4,
                          ),
                          child: Row(
                            spacing: LumenLayout.rowGap,
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: _color(context, share.projectId),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _groupName(context, share.projectId),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                    Text(
                                      durationLabel(context, share.seconds),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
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
                        spacing: LumenLayout.cardGap,
                        children: [chart, legend],
                      )
                    : Row(
                        spacing: LumenLayout.cardGap,
                        children: [
                          chart,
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
    // Use calendar days for grid offsets, then local dates for the actual records.
    final first = DateTime.utc(year);
    final gridStart = first.subtract(Duration(days: first.weekday - 1));
    final last = DateTime.utc(year, 12, 31);
    final columns = last.difference(gridStart).inDays ~/ 7 + 1;
    final today = dayStart(DateTime.now());
    final labelSize = MediaQuery.textScalerOf(context).scale(10);
    final cellSize = math.max(15.0, labelSize * 1.25);
    final monthHeight = labelSize * 1.5 + LumenLayout.subtitleGap;
    final axisStyle = TextStyle(
      color: context.muted,
      fontSize: 10,
      height: 1.1,
    );
    final weekdays = context.chinese
        ? const ['周一', '周三', '周五', '周日']
        : const ['Mon', 'Wed', 'Fri', 'Sun'];
    final max = values.values.isEmpty ? 0 : values.values.reduce(math.max);
    return StatsSection(
      title: context.t('年度热力图', 'Focus calendar'),
      subtitle: context.t(
        '已专注 ${values.length} 天',
        values.length == 1 ? '1 focus day' : '${values.length} focus days',
      ),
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
            onPressed: year < today.year ? () => onYearChanged(year + 1) : null,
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
                padding: EdgeInsets.only(
                  top: monthHeight,
                  right: LumenLayout.titleGap,
                ),
                child: Column(
                  children: List.generate(
                    7,
                    (i) => SizedBox(
                      height: cellSize,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        child: Text(
                          i.isEven ? weekdays[i ~/ 2] : '',
                          style: axisStyle,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: year == today.year,
                  child: SizedBox(
                    width: columns * cellSize,
                    child: Column(
                      children: [
                        SizedBox(
                          height: monthHeight,
                          child: Stack(
                            children: List.generate(12, (index) {
                              final month = DateTime.utc(year, index + 1);
                              final col =
                                  month.difference(gridStart).inDays ~/ 7;
                              return Positioned(
                                left: col * cellSize,
                                top: 0,
                                child: Text(
                                  _month(context, index + 1),
                                  style: axisStyle,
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
                                if (date.year != year || date.isAfter(today)) {
                                  return SizedBox.square(dimension: cellSize);
                                }
                                final seconds = values[date] ?? 0;
                                final label =
                                    '${dateKey(date)} · ${durationLabel(context, seconds)}';
                                return Tooltip(
                                  message: label,
                                  excludeFromSemantics: true,
                                  child: Semantics(
                                    button: true,
                                    label: label,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => onDaySelected(date),
                                      child: Container(
                                        width: cellSize - 3,
                                        height: cellSize - 3,
                                        margin: const EdgeInsets.only(
                                          right: 3,
                                          bottom: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _color(context, seconds),
                                          borderRadius: BorderRadius.circular(
                                            2.5,
                                          ),
                                          border: date == today
                                              ? Border.all(
                                                  color: context.fg,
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
          const SizedBox(height: LumenLayout.cardGap),
          Wrap(
            spacing: LumenLayout.cardGap,
            runSpacing: LumenLayout.rowGap,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (seconds, label) in const [
                (0, '0'),
                (1, '<30'),
                (1800, '30–59'),
                (3600, '60–119'),
                (7200, '≥120'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: LumenLayout.subtitleGap,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _color(context, seconds),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Text(label, style: axisStyle),
                  ],
                ),
              Text(context.t('分钟/天', 'min/day'), style: axisStyle),
            ],
          ),
          if (max > 0) ...[
            const SizedBox(height: LumenLayout.titleGap),
            Text(
              context.l10n.message1ac09f56(durationLabel(context, max)),
              style: TextStyle(color: context.muted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}
