import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../timer/providers/timer_provider.dart';
import '../task_utils.dart';

class TasksPage extends ConsumerStatefulWidget {
  const TasksPage({super.key});

  @override
  ConsumerState<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends ConsumerState<TasksPage> {
  late DateTime _selectedDay;
  TaskBucket _bucket = TaskBucket.today;
  String? _projectFilter;
  final Set<String> _changingTasks = {};

  @override
  void initState() {
    super.initState();
    _selectedDay = ref.read(activeCivilDayProvider);
    ref.listenManual(activeCivilDayProvider, (previous, next) {
      if (previous != null && isSameDay(_selectedDay, previous)) {
        setState(() => _selectedDay = next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tasksValue = ref.watch(tasksProvider);
    final projectsValue = ref.watch(projectsProvider);
    final projects = projectsValue.value ?? const <FocusProject>[];
    final allTasks = tasksValue.value ?? const <FocusTask>[];
    final hierarchy = TaskHierarchy(allTasks);
    final filtered = _visibleTasks(allTasks, hierarchy);
    final completedCount = allTasks.where((task) => task.isCompleted).length;
    final openCount = allTasks.where((task) => !task.isCompleted).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _buildAddButton(context),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
              sliver: SliverToBoxAdapter(
                child: _PageHeading(
                  openCount: openCount,
                  completedCount: completedCount,
                  onProjectAction: () => _showProjects(projects),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              sliver: SliverToBoxAdapter(
                child: _DateStrip(
                  selectedDay: _selectedDay,
                  onChanged: (day) => setState(() => _selectedDay = day),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 8),
              sliver: SliverToBoxAdapter(
                child: _BucketSelector(
                  value: _bucket,
                  onChanged: (bucket) => setState(() => _bucket = bucket),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
              sliver: SliverToBoxAdapter(
                child: _ProjectFilters(
                  projects: projects,
                  selectedId: _projectFilter,
                  onChanged: (id) => setState(() => _projectFilter = id),
                  onManage: () => _showProjects(projects),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
              sliver: SliverToBoxAdapter(
                child: _ListCaption(
                  bucket: _bucket,
                  selectedDay: _selectedDay,
                  count: filtered.length,
                ),
              ),
            ),
            if (tasksValue.isLoading && allTasks.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator.adaptive()),
              )
            else if (tasksValue.hasError)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _ErrorState(
                  onRetry: () => ref.invalidate(tasksProvider),
                ),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(
                  bucket: _bucket,
                  onCreate: () => _openEditor(projects: projects),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
                sliver: SliverReorderableList(
                  itemCount: filtered.length,
                  onReorderItem: (oldIndex, newIndex) =>
                      _reorder(filtered, oldIndex, newIndex),
                  itemBuilder: (context, index) {
                    final task = filtered[index];
                    final project = _projectFor(task, projects, hierarchy);
                    final parent = hierarchy.parentOf(task);
                    return Padding(
                      key: ValueKey(task.id),
                      padding: const EdgeInsets.only(bottom: 9),
                      child: _TaskSwipeCard(
                        task: task,
                        project: project,
                        parentTitle: parent?.title,
                        depth: hierarchy.depthOf(task),
                        isChanging: _changingTasks.contains(task.id),
                        onToggle: () =>
                            _setTaskCompleted(task.id, !task.isCompleted),
                        onEdit: () =>
                            _openEditor(task: task, projects: projects),
                        onDelete: () => _deleteTask(task, allTasks),
                        onStart: () => _startFocus(task),
                        onAddSubtask: () =>
                            _openEditor(projects: projects, parentId: task.id),
                        dragHandle: ReorderableDragStartListener(
                          index: index,
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            size: 21,
                            color: context.muted.withValues(alpha: 0.48),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<FocusTask> _visibleTasks(
    List<FocusTask> allTasks,
    TaskHierarchy hierarchy,
  ) {
    var visible = filterTasks(allTasks, _bucket, _selectedDay);
    if (_projectFilter != null) {
      visible = visible
          .where((task) => hierarchy.projectIdOf(task) == _projectFilter)
          .toList();
    }
    return hierarchy.orderVisible(sortForDisplay(visible));
  }

  Future<void> _setTaskCompleted(
    String id,
    bool completed, {
    bool showUndo = true,
  }) async {
    if (!mounted || _changingTasks.contains(id)) return;
    setState(() => _changingTasks.add(id));
    try {
      await ref.read(repositoryProvider).setTaskCompleted(id, completed);
      if (!mounted) return;
      HapticFeedback.selectionClick();
      if (showUndo) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                completed
                    ? context.t('任务已完成', 'Task completed')
                    : context.t('任务已恢复', 'Task reopened'),
              ),
              action: SnackBarAction(
                label: context.l10n.copy414c2063d5,
                onPressed: () =>
                    _setTaskCompleted(id, !completed, showUndo: false),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } on Object {
      if (mounted) _showUpdateError();
    } finally {
      if (mounted) {
        setState(() => _changingTasks.remove(id));
      }
    }
  }

  void _showUpdateError() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.l10n.copy786e9ed1db)));
  }

  Future<void> _deleteTask(FocusTask task, List<FocusTask> allTasks) async {
    final current = ref.read(tasksProvider).value ?? allTasks;
    final deleted = TaskHierarchy(current).subtreeOf(task.id);
    if (deleted.isEmpty) return;
    try {
      await ref
          .read(repositoryProvider)
          .deleteTasks(deleted.map((item) => item.id).toList());
    } on Object {
      if (mounted) _showUpdateError();
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.copyaa46ff04ec),
          action: SnackBarAction(
            label: context.l10n.copy414c2063d5,
            onPressed: () async {
              try {
                await ref.read(repositoryProvider).saveTasks(deleted);
              } on Object {
                if (mounted) _showUpdateError();
              }
            },
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _reorder(
    List<FocusTask> items,
    int oldIndex,
    int newIndex,
  ) async {
    // onReorderItem already adjusts the destination for the removed item.
    if (oldIndex == newIndex) return;
    final ids = items.map((task) => task.id).toList();
    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex, moved);
    await ref.read(repositoryProvider).reorderTasks(ids);
    HapticFeedback.selectionClick();
  }

  Future<void> _startFocus(FocusTask task) async {
    final started = await ref
        .read(timerProvider.notifier)
        .startForTask(task.id);
    if (!mounted) return;
    if (started) {
      context.go('/focus');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.copy063e8aa922),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openEditor({
    FocusTask? task,
    required List<FocusProject> projects,
    String? parentId,
  }) async {
    await showGlassSheet<void>(
      context,
      isScrollControlled: true,
      builder: (context) =>
          _TaskEditorSheet(task: task, projects: projects, parentId: parentId),
    );
  }

  Future<void> _showProjects(List<FocusProject> projects) async {
    await showGlassSheet<void>(
      context,
      builder: (context) => _ProjectsSheet(projects: projects),
    );
  }

  Widget _buildAddButton(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16, right: 4),
    child: FloatingActionButton.extended(
      onPressed: () => _openEditor(
        projects: ref.read(projectsProvider).value ?? const <FocusProject>[],
      ),
      icon: const Icon(Icons.add_rounded),
      label: Text(context.l10n.copy1466170a64),
      backgroundColor: context.accent,
      foregroundColor: Colors.white,
      elevation: 4,
    ),
  );

  FocusProject? _projectFor(
    FocusTask task,
    List<FocusProject> projects,
    TaskHierarchy hierarchy,
  ) {
    final projectId = hierarchy.projectIdOf(task);
    for (final project in projects) {
      if (project.id == projectId) return project;
    }
    return null;
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.openCount,
    required this.completedCount,
    required this.onProjectAction,
  });

  final int openCount;
  final int completedCount;
  final VoidCallback onProjectAction;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.copy22f1f2f5fd,
              style: TextStyle(
                color: context.muted.withValues(alpha: 0.78),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.l10n.copy9cfe556ec0,
              style: TextStyle(
                color: context.fg,
                fontSize: 25,
                height: 1.12,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.l10n.message446ea1de(
                (openCount).toString(),
                (completedCount).toString(),
              ),
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(width: 10),
      IconButton.filledTonal(
        tooltip: context.l10n.copy2add18dfdb,
        onPressed: onProjectAction,
        icon: const Icon(Icons.folder_open_rounded),
      ),
    ],
  );
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.selectedDay, required this.onChanged});

  final DateTime selectedDay;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final monday = _dateOnly(selectedDay)
        .subtract(Duration(days: selectedDay.weekday - 1));
    final today = _dateOnly(DateTime.now());
    final format = DateFormat(
      'EEE',
      Localizations.localeOf(context).languageCode,
    );
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
      child: Row(
        children: List.generate(7, (index) {
          final day = monday.add(Duration(days: index));
          final selected = isSameDay(day, selectedDay);
          final isToday = isSameDay(day, today);
          return Expanded(
            child: Semantics(
              button: true,
              selected: selected,
              label: DateFormat.yMMMMEEEEd(
                Localizations.localeOf(context).languageCode,
              ).format(day),
              child: InkWell(
                borderRadius: BorderRadius.circular(15),
                onTap: () => onChanged(day),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: selected
                        ? context.accent.withValues(alpha: 0.92)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: isToday && !selected
                        ? Border.all(
                            color: context.accent.withValues(alpha: 0.5),
                          )
                        : null,
                  ),
                  child: Column(
                    children: [
                      Text(
                        format.format(day).toUpperCase(),
                        style: TextStyle(
                          fontSize: 9,
                          letterSpacing: 0.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white70 : context.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${day.day}',
                        style: TextStyle(
                          fontSize: 17,
                          height: 1,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: selected ? Colors.white : context.fg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isToday
                              ? (selected ? Colors.white : context.accent)
                              : Colors.transparent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _BucketSelector extends StatelessWidget {
  const _BucketSelector({required this.value, required this.onChanged});

  final TaskBucket value;
  final ValueChanged<TaskBucket> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(TaskBucket, String, String)>[
      (TaskBucket.today, '今天', 'Today'),
      (TaskBucket.planned, '计划中', 'Planned'),
      (TaskBucket.completed, '已完成', 'Done'),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.fg.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: context.fg.withValues(alpha: 0.075)),
      ),
      child: Row(
        children: options.map((option) {
          final active = value == option.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(option.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: active
                      ? context.accent.withValues(alpha: 0.22)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  border: active
                      ? Border.all(
                          color: context.accent.withValues(alpha: 0.22),
                        )
                      : null,
                ),
                child: Text(
                  context.t(option.$2, option.$3),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? context.fg : context.muted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ProjectFilters extends StatelessWidget {
  const _ProjectFilters({
    required this.projects,
    required this.selectedId,
    required this.onChanged,
    required this.onManage,
  });

  final List<FocusProject> projects;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        _FilterPill(
          label: context.l10n.copyc2ae26e4bd,
          selected: selectedId == null,
          onTap: () => onChanged(null),
        ),
        ...projects.map(
          (project) => Padding(
            padding: const EdgeInsets.only(left: 7),
            child: _FilterPill(
              label: project.name,
              selected: selectedId == project.id,
              color: Color(project.color),
              icon: _projectIcon(project.icon),
              onTap: () => onChanged(project.id),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 7),
          child: ActionChip(
            avatar: const Icon(Icons.tune_rounded, size: 15),
            label: Text(context.l10n.copy8da6f090ef),
            onPressed: onManage,
            visualDensity: VisualDensity.compact,
            side: BorderSide(color: context.fg.withValues(alpha: 0.10)),
            backgroundColor: context.fg.withValues(alpha: 0.045),
            labelStyle: TextStyle(color: context.muted, fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    avatar: icon == null
        ? null
        : Icon(icon, size: 15, color: color ?? context.accent),
    selected: selected,
    onSelected: (_) => onTap(),
    visualDensity: VisualDensity.compact,
    side: BorderSide(
      color: selected
          ? context.accent.withValues(alpha: 0.28)
          : context.fg.withValues(alpha: 0.10),
    ),
    backgroundColor: context.fg.withValues(alpha: 0.045),
    selectedColor: context.accent.withValues(alpha: 0.18),
    labelStyle: TextStyle(
      color: selected ? context.fg : context.muted,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      fontSize: 11,
    ),
  );
}

class _ListCaption extends StatelessWidget {
  const _ListCaption({
    required this.bucket,
    required this.selectedDay,
    required this.count,
  });

  final TaskBucket bucket;
  final DateTime selectedDay;
  final int count;

  @override
  Widget build(BuildContext context) {
    final title = switch (bucket) {
      TaskBucket.today =>
        isSameDay(selectedDay, DateTime.now())
            ? context.l10n.copy76c71c02ea
            : DateFormat.MMMEd(Localizations.localeOf(context).languageCode)
                  .format(selectedDay),
      TaskBucket.planned => context.l10n.copy366fee6657,
      TaskBucket.completed => context.l10n.copy58782c566c,
    };
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            color: context.fg,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Text('$count', style: TextStyle(color: context.muted, fontSize: 12)),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(
                Icons.swipe_rounded,
                size: 15,
                color: context.muted.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  context.l10n.copy1670bef3c2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(color: context.muted, fontSize: 10),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TaskSwipeCard extends StatelessWidget {
  const _TaskSwipeCard({
    required this.task,
    required this.project,
    required this.depth,
    required this.isChanging,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onStart,
    required this.onAddSubtask,
    required this.dragHandle,
    this.parentTitle,
  });

  final FocusTask task;
  final FocusProject? project;
  final String? parentTitle;
  final int depth;
  final bool isChanging;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onStart;
  final VoidCallback onAddSubtask;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) {
    final due = task.dueAt;
    final isOverdue =
        due != null && due.isBefore(DateTime.now()) && !task.isCompleted;
    final priorityColor = _priorityColor(task.priority, context);
    return Slidable(
      key: ValueKey('slide-${task.id}'),
      startActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.26,
        children: [
          SlidableAction(
            onPressed: isChanging ? null : (_) => onToggle(),
            backgroundColor: const Color(0xff48b79a),
            foregroundColor: Colors.white,
            icon: task.isCompleted ? Icons.undo_rounded : Icons.check_rounded,
            label: task.isCompleted
                ? context.l10n.copy9f89b87f97
                : context.l10n.copy23c91b78cd,
            borderRadius: BorderRadius.circular(18),
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.50,
        children: [
          SlidableAction(
            onPressed: isChanging ? null : (_) => onEdit(),
            backgroundColor: const Color(0xff6579bf),
            foregroundColor: Colors.white,
            icon: Icons.edit_rounded,
            label: context.l10n.copyed035142dc,
            borderRadius: BorderRadius.circular(18),
          ),
          SlidableAction(
            onPressed: isChanging ? null : (_) => onDelete(),
            backgroundColor: const Color(0xffbd6077),
            foregroundColor: Colors.white,
            icon: Icons.delete_outline_rounded,
            label: context.l10n.copy6cba6a2c08,
            borderRadius: BorderRadius.circular(18),
          ),
        ],
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: isChanging ? null : onEdit,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                (12 + (depth.clamp(0, 3) * 12)).toDouble(),
                13,
                12,
                13,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GestureDetector(
                    key: ValueKey('task-toggle-${task.id}'),
                    onTap: isChanging ? null : onToggle,
                    child: Semantics(
                      button: true,
                      enabled: !isChanging,
                      checked: task.isCompleted,
                      label: task.isCompleted
                          ? context.l10n.copy7cfc7a384d
                          : context.l10n.copyfd4448459f,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: task.isCompleted
                              ? context.accent
                              : Colors.transparent,
                          border: Border.all(
                            color: task.isCompleted
                                ? context.accent
                                : context.muted.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                        ),
                        child: task.isCompleted
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (parentTitle != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              '${context.l10n.copy84ac0713a7} $parentTitle',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.muted,
                                fontSize: 9,
                              ),
                            ),
                          ),
                        Row(
                          children: [
                            if (task.priority != TaskPriority.none)
                              Container(
                                width: 3,
                                height: 16,
                                margin: const EdgeInsets.only(right: 7),
                                decoration: BoxDecoration(
                                  color: priorityColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            Expanded(
                              child: Text(
                                task.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: task.isCompleted
                                      ? context.muted
                                      : context.fg,
                                  fontSize: 14,
                                  height: 1.22,
                                  fontWeight: FontWeight.w600,
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  decorationColor: context.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 9,
                          runSpacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (project != null)
                              _MetaLabel(
                                icon: _projectIcon(project!.icon),
                                label: project!.name,
                                color: Color(project!.color),
                              ),
                            if (due != null)
                              _MetaLabel(
                                icon: isOverdue
                                    ? Icons.warning_amber_rounded
                                    : Icons.event_outlined,
                                label: DateFormat.MMMd(
                                  Localizations.localeOf(context).languageCode,
                                ).format(due),
                                color: isOverdue
                                    ? const Color(0xffef8c91)
                                    : context.muted,
                              ),
                            if (task.recurrence.isNotEmpty)
                              _MetaLabel(
                                icon: Icons.repeat_rounded,
                                label: recurrenceLabel(
                                  task.recurrence,
                                  context.t,
                                ),
                                color: context.accent,
                              ),
                            if (task.reminderAt != null)
                              _MetaLabel(
                                icon: Icons.notifications_none_rounded,
                                label: DateFormat.jm(
                                  Localizations.localeOf(context).languageCode,
                                ).format(task.reminderAt!),
                                color: context.muted,
                              ),
                            if (task.note.trim().isNotEmpty)
                              Icon(
                                Icons.notes_rounded,
                                size: 13,
                                color: context.muted,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: context.l10n.copy04cbb1900b,
                        child: IconButton(
                          onPressed: isChanging ? null : onStart,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 42,
                            minHeight: 42,
                          ),
                          icon: Icon(
                            Icons.play_circle_fill_rounded,
                            size: 25,
                            color: context.accent,
                          ),
                        ),
                      ),
                      Text(
                        '${List.filled(task.completedPomodoros.clamp(0, 8), '●').join()}${List.filled((task.estimatedPomodoros - task.completedPomodoros).clamp(0, 8), '○').join()}',
                        style: TextStyle(
                          color: context.accent,
                          fontSize: 9,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 1),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: context.l10n.copyc9eb16c472,
                        onPressed: isChanging ? null : onAddSubtask,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        icon: Icon(
                          Icons.subdirectory_arrow_right_rounded,
                          size: 18,
                          color: context.muted.withValues(alpha: 0.78),
                        ),
                      ),
                      dragHandle,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaLabel extends StatelessWidget {
  const _MetaLabel({
    required this.icon,
    required this.label,
    required this.color,
  });
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: color),
      const SizedBox(width: 3),
      Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.bucket, required this.onCreate});
  final TaskBucket bucket;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(34, 0, 34, 50),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.accent.withValues(alpha: 0.11),
              border: Border.all(color: context.accent.withValues(alpha: 0.22)),
            ),
            child: Icon(
              bucket == TaskBucket.completed
                  ? Icons.auto_awesome_rounded
                  : Icons.inbox_rounded,
              size: 36,
              color: context.accent,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            bucket == TaskBucket.completed
                ? context.l10n.copy1b86306cd9
                : context.l10n.copyadaf825721,
            style: TextStyle(
              color: context.fg,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            bucket == TaskBucket.completed
                ? context.l10n.copy5e3acccbd3
                : context.l10n.copy8049e57edf,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted, fontSize: 13, height: 1.4),
          ),
          if (bucket != TaskBucket.completed) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.copy881ffbd73a),
            ),
          ],
        ],
      ),
    ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.cloud_off_rounded, color: context.muted, size: 32),
        const SizedBox(height: 8),
        Text(
          context.l10n.copy8ba0913b69,
          style: TextStyle(color: context.fg, fontWeight: FontWeight.w600),
        ),
        TextButton(
          onPressed: onRetry,
          child: Text(context.l10n.copy053480f229),
        ),
      ],
    ),
  );
}

class _TaskEditorSheet extends ConsumerStatefulWidget {
  const _TaskEditorSheet({this.task, required this.projects, this.parentId});

  final FocusTask? task;
  final List<FocusProject> projects;
  final String? parentId;

  @override
  ConsumerState<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<_TaskEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  late int _estimate;
  late TaskPriority _priority;
  String? _projectId;
  DateTime? _dueAt;
  DateTime? _reminderAt;
  String _recurrence = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _title = TextEditingController(text: task?.title ?? '');
    _note = TextEditingController(text: task?.note ?? '');
    _estimate = task?.estimatedPomodoros ?? 1;
    _priority = task?.priority ?? TaskPriority.none;
    _projectId = task?.projectId;
    _dueAt = task?.dueAt;
    _reminderAt = task?.reminderAt;
    _recurrence = task?.recurrence ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 13, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.muted.withValues(alpha: 0.32),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                widget.task == null
                    ? (widget.parentId == null
                          ? context.l10n.copybf1ca1e28a
                          : context.l10n.copy5795ac949d)
                    : context.l10n.copyac200d12cb,
                style: TextStyle(
                  color: context.fg,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: _title,
                autofocus: widget.task == null,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                maxLength: 120,
                decoration: InputDecoration(
                  hintText: context.l10n.copyfd08df6fc3,
                  labelText: context.l10n.copye7ded3bb51,
                  counterText: '',
                  prefixIcon: const Icon(Icons.edit_note_rounded),
                  filled: true,
                  fillColor: context.fg.withValues(alpha: 0.045),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _EditorSection(
                title: context.l10n.copy2fd72ad93c,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.filledTonal(
                      tooltip: context.l10n.copy0f04f9395a,
                      onPressed: _estimate > 1
                          ? () => setState(() => _estimate--)
                          : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '$_estimate',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.fg,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: context.l10n.copye2580a8b8f,
                      onPressed: _estimate < 12
                          ? () => setState(() => _estimate++)
                          : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _EditorSection(
                title: context.l10n.copy307dd9cf0b,
                trailing: Wrap(
                  spacing: 4,
                  children: TaskPriority.values.map((priority) {
                    final color = _priorityColor(priority, context);
                    return Semantics(
                      button: true,
                      selected: priority == _priority,
                      label: _priorityLabel(priority, context),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _priority = priority),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: priority == _priority
                                ? color.withValues(alpha: 0.18)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: priority == _priority
                                  ? color
                                  : context.fg.withValues(alpha: 0.10),
                            ),
                          ),
                          child: Icon(
                            Icons.flag_rounded,
                            size: 16,
                            color: priority == TaskPriority.none
                                ? context.muted
                                : color,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
              _sectionLabel(context, context.l10n.copy7a05b0c011),
              const SizedBox(height: 8),
              _ProjectDropdown(
                projects: widget.projects,
                value: _projectId,
                onChanged: (value) => setState(() => _projectId = value),
              ),
              if (widget.parentId == null) ...[
                const SizedBox(height: 8),
                _DateField(
                  icon: Icons.event_outlined,
                  title: context.l10n.copy5e3a0bf829,
                  value: _dueAt == null
                      ? null
                      : DateFormat.yMMMd(
                          Localizations.localeOf(context).languageCode,
                        ).format(_dueAt!),
                  onTap: _pickDue,
                  onClear: _dueAt == null
                      ? null
                      : () => setState(() => _dueAt = null),
                ),
                const SizedBox(height: 8),
                _DateField(
                  icon: Icons.notifications_none_rounded,
                  title: context.l10n.copy05c588b193,
                  value: _reminderAt == null
                      ? null
                      : '${DateFormat.MMMd(Localizations.localeOf(context).languageCode).format(_reminderAt!)} · ${DateFormat.jm(Localizations.localeOf(context).languageCode).format(_reminderAt!)}',
                  onTap: _pickReminder,
                  onClear: _reminderAt == null
                      ? null
                      : () => setState(() => _reminderAt = null),
                ),
                const SizedBox(height: 14),
                _sectionLabel(context, context.l10n.copy62c7e53ca7),
                const SizedBox(height: 8),
                _RecurrencePicker(
                  value: _recurrence,
                  onChanged: (value) => setState(() => _recurrence = value),
                ),
              ],
              const SizedBox(height: 15),
              _sectionLabel(context, context.l10n.copy5b9cf6ea35),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: context.l10n.copy7e800b4b31,
                  filled: true,
                  fillColor: context.fg.withValues(alpha: 0.045),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(context.l10n.copy4d5762632b),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color: context.muted,
      fontSize: 10,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    ),
  );

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final picked = await _pickDateTimeSheet(
      initial: _dueAt ?? now,
      title: context.l10n.copy38c60d2ee8,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) setState(() => _dueAt = picked);
  }

  Future<void> _pickReminder() async {
    final now = DateTime.now();
    final existing = _reminderAt ?? _dueAt ?? now;
    final picked = await _pickDateTimeSheet(
      initial: existing,
      title: context.l10n.copyec9ef27ba8,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
      includeTime: true,
    );
    if (picked != null) setState(() => _reminderAt = picked);
  }

  Future<DateTime?> _pickDateTimeSheet({
    required DateTime initial,
    required String title,
    required DateTime firstDate,
    required DateTime lastDate,
    bool includeTime = false,
  }) {
    var selectedDay = _dateOnly(initial);
    var selectedTime = TimeOfDay.fromDateTime(initial);
    return showGlassSheet<DateTime>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: context.fg,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                CalendarDatePicker(
                  initialDate: selectedDay,
                  firstDate: firstDate,
                  lastDate: lastDate,
                  onDateChanged: (date) =>
                      setSheetState(() => selectedDay = _dateOnly(date)),
                ),
                if (includeTime) ...[
                  const SizedBox(height: 3),
                  Text(
                    context.l10n.copy5f5e151063,
                    style: TextStyle(
                      color: context.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: selectedTime.hour,
                          decoration: InputDecoration(
                            labelText: context.l10n.copy28ea0ff0e2,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          items: List.generate(
                            24,
                            (hour) => DropdownMenuItem(
                              value: hour,
                              child: Text(hour.toString().padLeft(2, '0')),
                            ),
                          ),
                          onChanged: (hour) {
                            if (hour != null) {
                              setSheetState(
                                () => selectedTime = TimeOfDay(
                                  hour: hour,
                                  minute: selectedTime.minute,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: selectedTime.minute,
                          decoration: InputDecoration(
                            labelText: context.l10n.copy791c815fda,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          items: List.generate(
                            60,
                            (minute) => DropdownMenuItem(
                              value: minute,
                              child: Text(minute.toString().padLeft(2, '0')),
                            ),
                          ),
                          onChanged: (minute) {
                            if (minute != null) {
                              setSheetState(
                                () => selectedTime = TimeOfDay(
                                  hour: selectedTime.hour,
                                  minute: minute,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(
                      DateTime(
                        selectedDay.year,
                        selectedDay.month,
                        selectedDay.day,
                        includeTime ? selectedTime.hour : initial.hour,
                        includeTime ? selectedTime.minute : initial.minute,
                      ),
                    ),
                    child: Text(context.l10n.copyadeaf1752f),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      HapticFeedback.selectionClick();
      return;
    }
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.task;
    final task = existing == null
        ? FocusTask(
            id: newId(),
            title: title,
            note: _note.text.trim(),
            projectId: _projectId,
            parentId: widget.parentId,
            priority: _priority,
            estimatedPomodoros: _estimate,
            dueAt: _dueAt,
            reminderAt: _reminderAt,
            recurrence: _recurrence,
            sortOrder: DateTime.now().millisecondsSinceEpoch,
            createdAt: now,
          )
        : existing.copyWith(
            title: title,
            note: _note.text.trim(),
            projectId: _projectId,
            priority: _priority,
            estimatedPomodoros: _estimate,
            dueAt: _dueAt,
            reminderAt: _reminderAt,
            recurrence: _recurrence,
          );
    await ref.read(repositoryProvider).saveTask(task);
    if (!mounted) return;
    Navigator.of(context).pop();
  }
}

class _EditorSection extends StatelessWidget {
  const _EditorSection({required this.title, required this.trailing});
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        title,
        style: TextStyle(
          color: context.fg,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      const Spacer(),
      trailing,
    ],
  );
}

class _ProjectDropdown extends StatelessWidget {
  const _ProjectDropdown({
    required this.projects,
    required this.value,
    required this.onChanged,
  });
  final List<FocusProject> projects;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String?>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.folder_open_rounded),
      filled: true,
      fillColor: context.fg.withValues(alpha: 0.045),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 13),
    ),
    hint: Text(context.l10n.copye06a979f8e),
    items: [
      DropdownMenuItem<String?>(
        value: null,
        child: Text(context.l10n.copy94d124dce2),
      ),
      ...projects.map(
        (project) => DropdownMenuItem<String?>(
          value: project.id,
          child: Row(
            children: [
              Icon(
                _projectIcon(project.icon),
                color: Color(project.color),
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(project.name, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    ],
    onChanged: onChanged,
  );
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
    this.onClear,
  });
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Material(
    color: context.fg.withValues(alpha: 0.045),
    borderRadius: BorderRadius.circular(15),
    child: InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: context.accent, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: context.fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (value != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      value!,
                      style: TextStyle(color: context.muted, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: context.l10n.copy7164bdadb3,
                onPressed: onClear,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, size: 17, color: context.muted),
              )
            else
              Icon(Icons.chevron_right_rounded, color: context.muted),
          ],
        ),
      ),
    ),
  );
}

class _RecurrencePicker extends StatelessWidget {
  const _RecurrencePicker({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = value == TaskRecurrence.daily
        ? 'daily'
        : value == TaskRecurrence.weekdays
        ? 'weekdays'
        : value.startsWith(TaskRecurrence.weeklyPrefix)
        ? 'weekly'
        : value.startsWith(TaskRecurrence.monthlyPrefix)
        ? 'custom'
        : 'none';
    final choices = <(String, String, String)>[
      ('none', '不重复', 'Never'),
      ('daily', '每天', 'Daily'),
      ('weekdays', '工作日', 'Weekdays'),
      ('weekly', '每周', 'Weekly'),
      ('custom', '自定义', 'Custom'),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: choices
          .map(
            (option) => ChoiceChip(
              label: Text(context.t(option.$2, option.$3)),
              selected: chosen == option.$1,
              onSelected: (_) async {
                switch (option.$1) {
                  case 'daily':
                    onChanged(TaskRecurrence.daily);
                  case 'weekdays':
                    onChanged(TaskRecurrence.weekdays);
                  case 'weekly':
                    final days = await _pickWeekdays(context, value);
                    if (days.isNotEmpty) onChanged(TaskRecurrence.weekly(days));
                  case 'custom':
                    final day = await _pickMonthDay(context, value);
                    if (day != null) onChanged(TaskRecurrence.monthly([day]));
                  default:
                    onChanged('');
                }
              },
              visualDensity: VisualDensity.compact,
              side: BorderSide(
                color: chosen == option.$1
                    ? context.accent.withValues(alpha: 0.35)
                    : context.fg.withValues(alpha: 0.09),
              ),
              selectedColor: context.accent.withValues(alpha: 0.16),
              labelStyle: TextStyle(
                fontSize: 11,
                color: chosen == option.$1 ? context.fg : context.muted,
                fontWeight: chosen == option.$1
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          )
          .toList(),
    );
  }

  Future<List<int>> _pickWeekdays(BuildContext context, String current) async {
    final currently = current.startsWith(TaskRecurrence.weeklyPrefix)
        ? current
              .substring(TaskRecurrence.weeklyPrefix.length)
              .split(',')
              .map(int.tryParse)
              .whereType<int>()
              .toSet()
        : <int>{DateTime.now().weekday};
    final days = <int>{...currently};
    final labelsZh = ['一', '二', '三', '四', '五', '六', '日'];
    final labelsEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final result = await showGlassSheet<List<int>>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.copy3cbc61cd2f,
                style: TextStyle(
                  color: context.fg,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: List.generate(
                  7,
                  (index) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: ChoiceChip(
                        label: Text(
                          context.t(labelsZh[index], labelsEn[index]),
                        ),
                        selected: days.contains(index + 1),
                        onSelected: (selected) => setSheetState(() {
                          if (selected) {
                            days.add(index + 1);
                          } else {
                            days.remove(index + 1);
                          }
                        }),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(sheetContext).pop(days.toList()..sort()),
                  child: Text(context.l10n.copy9d4c15d038),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return result ?? const [];
  }

  Future<int?> _pickMonthDay(BuildContext context, String current) async {
    final currentDays = current.startsWith(TaskRecurrence.monthlyPrefix)
        ? current
              .substring(TaskRecurrence.monthlyPrefix.length)
              .split(',')
              .map(int.tryParse)
              .whereType<int>()
        : <int>[];
    final controller = TextEditingController(
      text: currentDays.isEmpty
          ? '${DateTime.now().day}'
          : currentDays.first.toString(),
    );
    final result = await showGlassSheet<int>(
      context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.copy9b2d8be23b,
              style: TextStyle(
                color: context.fg,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: context.l10n.copya54f77766f,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final day = int.tryParse(controller.text);
                  if (day != null && day >= 1 && day <= 31) {
                    Navigator.of(sheetContext).pop(day);
                  }
                },
                child: Text(context.l10n.copy9d4c15d038),
              ),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }
}

class _ProjectEditorSheet extends StatefulWidget {
  const _ProjectEditorSheet({required this.colors});
  final List<int> colors;

  @override
  State<_ProjectEditorSheet> createState() => _ProjectEditorSheetState();
}

class _ProjectEditorSheetState extends State<_ProjectEditorSheet> {
  final _name = TextEditingController();
  late int _color = widget.colors.first;
  bool _missingName = false;

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _missingName = true);
      return;
    }
    Navigator.of(context).pop((name: name, color: _color));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      key: const Key('project-editor-scroll'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.copy2308993571,
            style: TextStyle(
              color: context.fg,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('project-name-field'),
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) {
              if (_missingName) setState(() => _missingName = false);
            },
            decoration: InputDecoration(
              labelText: context.l10n.copy84f28b852b,
              errorText: _missingName
                  ? context.t('请输入清单名称', 'Enter a list name')
                  : null,
              prefixIcon: const Icon(Icons.folder_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: widget.colors
                .map(
                  (value) => Semantics(
                    button: true,
                    selected: _color == value,
                    label: context.t(
                      '清单颜色 ${widget.colors.indexOf(value) + 1}',
                      'List color ${widget.colors.indexOf(value) + 1}',
                    ),
                    child: InkWell(
                      key: ValueKey('project-color-$value'),
                      onTap: () => setState(() => _color = value),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 29,
                        height: 29,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(value),
                          border: Border.all(
                            color: _color == value
                                ? context.fg
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('project-save-button'),
              onPressed: _save,
              child: Text(context.l10n.copy64f9f5f785),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProjectsSheet extends ConsumerStatefulWidget {
  const _ProjectsSheet({required this.projects});
  final List<FocusProject> projects;

  @override
  ConsumerState<_ProjectsSheet> createState() => _ProjectsSheetState();
}

class _ProjectsSheetState extends ConsumerState<_ProjectsSheet> {
  static const _colors = <int>[
    0xffa5aefc,
    0xff79c9bb,
    0xfff0ad7b,
    0xffe58ba5,
    0xff83b7df,
    0xffc09bdf,
    0xffd2c16b,
    0xff9cabb8,
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 15, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: context.muted.withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.copy8da6f090ef,
                  style: TextStyle(
                    color: context.fg,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _createProject,
                icon: const Icon(Icons.add_rounded),
                label: Text(context.l10n.copy891f3045c0),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (widget.projects.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                context.l10n.copyc0ed8d2b6e,
                style: TextStyle(color: context.muted),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.projects.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: context.fg.withValues(alpha: 0.07),
                ),
                itemBuilder: (context, index) {
                  final project = widget.projects[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: Color(project.color)
                          .withValues(alpha: 0.18),
                      child: Icon(
                        _projectIcon(project.icon),
                        color: Color(project.color),
                        size: 19,
                      ),
                    ),
                    title: Text(
                      project.name,
                      style: TextStyle(
                        color: context.fg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: context.l10n.copya70de34e4d,
                      onPressed: () => _deleteProject(project),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: context.muted,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _createProject() async {
    final draft = await showGlassSheet<({String name, int color})>(
      context,
      builder: (context) => _ProjectEditorSheet(colors: _colors),
    );
    if (draft == null || !mounted) return;
    await ref
        .read(repositoryProvider)
        .saveProject(
          FocusProject(
            id: newId(),
            name: draft.name,
            color: draft.color,
            sortOrder: widget.projects.length,
          ),
        );
  }

  Future<void> _deleteProject(FocusProject project) async {
    await ref.read(repositoryProvider).deleteProject(project.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.copy66bb480038),
          action: SnackBarAction(
            label: context.l10n.copy414c2063d5,
            onPressed: () async {
              await ref.read(repositoryProvider).saveProject(project);
            },
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

Color _priorityColor(TaskPriority priority, BuildContext context) =>
    switch (priority) {
      TaskPriority.none => context.muted,
      TaskPriority.low => const Color(0xff76bda8),
      TaskPriority.medium => const Color(0xffe3b66c),
      TaskPriority.high => const Color(0xffe47d91),
    };

String _priorityLabel(TaskPriority priority, BuildContext context) =>
    switch (priority) {
      TaskPriority.none => context.l10n.copy15ea695c95,
      TaskPriority.low => context.l10n.copyf91dcfe05a,
      TaskPriority.medium => context.l10n.copy6257fd6f0f,
      TaskPriority.high => context.l10n.copyaea08b9581,
    };

IconData _projectIcon(String name) => switch (name) {
  'school' => Icons.school_rounded,
  'work' => Icons.work_outline_rounded,
  'heart' => Icons.favorite_border_rounded,
  'book' => Icons.menu_book_rounded,
  'home' => Icons.home_outlined,
  'fitness' => Icons.fitness_center_rounded,
  _ => Icons.folder_rounded,
};
