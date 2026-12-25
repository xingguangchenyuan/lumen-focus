import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/ui.dart';
import '../../../app/settings.dart';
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
  List<FocusTask>? _cachedTaskSource;
  TaskHierarchy? _cachedHierarchy;
  final Set<String> _changingTasks = {};
  bool _confirmingTaskCompletion = false;
  bool _confirmingTaskDeletion = false;
  final _search = TextEditingController();
  bool _searchOpen = false, _selecting = false, _organizing = false;
  final _selectedIds = <String>{};
  int _historyLimit = 100;

  bool get _searching => _search.text.trim().isNotEmpty;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _changeView(VoidCallback change) => setState(() {
    change();
    _selectedIds.clear();
    _selecting = false;
    _historyLimit = 100;
  });

  void _toggleSelection(String id) {
    if (_organizing) return;
    context.haptics.selectionClick();
    setState(() {
      _selecting = true;
      if (!_selectedIds.remove(id)) _selectedIds.add(id);
    });
  }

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
    final pageTitle = ref.watch(taskTitleProvider);
    final projectsValue = ref.watch(projectsProvider);
    final goals = ref.watch(goalsProvider).value ?? const <FocusGoal>[];
    final sessions =
        ref.watch(sessionsProvider).value ?? const <FocusSession>[];
    final projects = projectsValue.value ?? const <FocusProject>[];
    final allTasks = tasksValue.value ?? const <FocusTask>[];
    final hierarchy = _hierarchyFor(allTasks);
    final filtered = _visibleTasks(allTasks, hierarchy);
    final history = _bucket == TaskBucket.completed && !_searching;
    final shown = history ? filtered.take(_historyLimit).toList() : filtered;
    final series = allTasks.any((task) => task.recurrence.isNotEmpty)
        ? ref.watch(recurringSeriesProvider).value ?? const <RecurringSeries>[]
        : const <RecurringSeries>[];
    final seriesById = {for (final item in series) item.seriesId: item};
    final selected = allTasks
        .where((task) => _selectedIds.contains(task.id))
        .toList();
    final completedCount = allTasks.where((task) => task.isCompleted).length;
    final openCount = allTasks.where((task) => !task.isCompleted).length;
    final showTodayOverview =
        !_selecting &&
        !_searchOpen &&
        _bucket == TaskBucket.today &&
        isSameDay(_selectedDay, DateTime.now());
    final todayTasks = showTodayOverview
        ? filterTasks(
                allTasks,
                TaskBucket.today,
                _selectedDay,
                now: ref.read(calendarClockProvider)(),
              )
              .where((task) {
                return _projectFilter == null ||
                    hierarchy.projectIdOf(task) == _projectFilter;
              })
              .toList(growable: false)
        : const <FocusTask>[];
    final estimatedPomodoros = todayTasks.fold<int>(
      0,
      (total, task) => total + task.estimatedPomodoros,
    );
    final completedToday = sessions.where((session) {
      final endedAt = session.endedAt.toLocal();
      return session.phase == TimerPhase.focus &&
          session.completed &&
          session.actualSeconds > 0 &&
          isSameDay(endedAt, _selectedDay);
    }).length;
    final dailyTarget =
        goals
            .where(
              (goal) => goal.enabled && goal.kind == GoalKind.dailyPomodoros,
            )
            .firstOrNull
            ?.target ??
        8;
    final pagePadding = LumenLayout.pagePadding(context);
    final cardInsets = pagePadding.copyWith(
      top: 0,
      bottom: LumenLayout.cardGap,
    );
    final titleInsets = pagePadding.copyWith(
      top: 0,
      bottom: LumenLayout.titleGap,
    );
    final hasMoreHistory = history && shown.length < filtered.length;
    final showProjectFilters = projects.isNotEmpty || _projectFilter != null;
    final dateStrip = _DateStrip(
      selectedDay: _selectedDay,
      onChanged: (day) => _changeView(() => _selectedDay = day),
    );
    final todaySummary = _TodayLoadSummary(
      openTasks: todayTasks.length,
      estimatedPomodoros: estimatedPomodoros,
      completedPomodoros: completedToday,
      dailyTarget: dailyTarget,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: pagePadding.copyWith(
            top: LumenLayout.titleGap,
            bottom: LumenLayout.titleGap,
          ),
          child: _selecting
              ? Align(
                  heightFactor: 1,
                  child: _buildBulkActions(projects, selected, allTasks, shown),
                )
              : Row(
                  spacing: LumenLayout.cardGap,
                  children: [
                    Expanded(
                      child: shown.isEmpty
                          ? const SizedBox.shrink()
                          : _TaskHint(
                              icon: Icons.swipe_rounded,
                              text: _searching || history
                                  ? context.l10n.taskBrowseHint
                                  : context.l10n.taskReorderHint,
                            ),
                    ),
                    _buildAddButton(context),
                  ],
                ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: pagePadding.copyWith(
                bottom: _selecting ? LumenLayout.titleGap : 0,
              ),
              sliver: SliverToBoxAdapter(
                child: _selecting
                    ? Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.taskBulkAction,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          TextButton(
                            key: const ValueKey('task-bulk-toggle'),
                            onPressed: _organizing
                                ? null
                                : () => setState(() {
                                    _selecting = false;
                                    _selectedIds.clear();
                                  }),
                            child: Text(context.l10n.copyd94a8eaf28),
                          ),
                        ],
                      )
                    : _PageHeading(
                        openCount: openCount,
                        completedCount: completedCount,
                        title: pageTitle,
                        onProjectAction: _showProjects,
                        searching: _searchOpen,
                        onSearch: _organizing
                            ? null
                            : () => _changeView(() {
                                _searchOpen = !_searchOpen;
                                if (!_searchOpen) _search.clear();
                              }),
                        onSelect: _organizing
                            ? null
                            : () => setState(() {
                                _selecting = !_selecting;
                                _selectedIds.clear();
                              }),
                      ),
              ),
            ),
            if (!_selecting && !_searchOpen && !history)
              SliverPadding(
                padding: cardInsets,
                sliver: SliverToBoxAdapter(
                  child: !showTodayOverview
                      ? dateStrip
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth >= 680) {
                              return IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: LumenLayout.cardGap,
                                  children: [
                                    Expanded(child: dateStrip),
                                    Expanded(child: todaySummary),
                                  ],
                                ),
                              );
                            }
                            return Column(
                              spacing: LumenLayout.cardGap,
                              children: [dateStrip, todaySummary],
                            );
                          },
                        ),
                ),
              ),
            if (!_selecting && !_searchOpen)
              SliverPadding(
                padding: titleInsets,
                sliver: SliverToBoxAdapter(
                  child: _BucketSelector(
                    value: _bucket,
                    onChanged: (bucket) => _changeView(() => _bucket = bucket),
                  ),
                ),
              ),
            if (!_selecting && showProjectFilters)
              SliverPadding(
                padding: cardInsets,
                sliver: SliverToBoxAdapter(
                  child: _ProjectFilters(
                    projects: projects,
                    selectedId: _projectFilter,
                    onChanged: (id) => _changeView(() => _projectFilter = id),
                  ),
                ),
              ),
            if (_searchOpen)
              SliverPadding(
                padding: cardInsets,
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: LumenLayout.titleGap,
                    children: [
                      if (!_selecting)
                        TextField(
                          key: const ValueKey('task-search-field'),
                          controller: _search,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => FocusScope.of(context).unfocus(),
                          onChanged: (_) => _changeView(() {}),
                          decoration: InputDecoration(
                            hintText: context.l10n.taskSearchHint,
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    key: const ValueKey('task-search-clear'),
                                    tooltip: context.l10n.taskClearSearch,
                                    onPressed: () => _changeView(_search.clear),
                                    icon: const Icon(Icons.clear_rounded),
                                  ),
                          ),
                        ),
                      if (_searching)
                        Text(
                          context.l10n.taskSearchScope(filtered.length),
                          style: TextStyle(color: context.muted, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ),
            if (!showTodayOverview)
              SliverPadding(
                padding: titleInsets,
                sliver: SliverToBoxAdapter(
                  child: _ListCaption(
                    bucket: _bucket,
                    selectedDay: _selectedDay,
                    count: filtered.length,
                    searching: _searching,
                    selecting: _selecting,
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
                child: _searching
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            context.l10n.taskSearchEmpty,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : _EmptyState(
                        bucket: _bucket,
                        onCreate: () => _openEditor(projects: projects),
                      ),
              )
            else
              SliverPadding(
                padding: pagePadding.copyWith(
                  top: 0,
                  bottom: hasMoreHistory ? 0 : pagePadding.bottom,
                ),
                sliver: SliverReorderableList(
                  itemCount: shown.length,
                  onReorderItem: (oldIndex, newIndex) {
                    if (!_selecting && !_searching && !history) {
                      _reorder(shown, oldIndex, newIndex);
                    }
                  },
                  itemBuilder: (context, index) => _buildTaskRow(
                    index,
                    shown,
                    allTasks,
                    projects,
                    hierarchy,
                    seriesById,
                    history: history,
                  ),
                ),
              ),
            if (hasMoreHistory)
              SliverPadding(
                padding: pagePadding.copyWith(top: 0),
                sliver: SliverToBoxAdapter(
                  child: TextButton.icon(
                    key: const ValueKey('task-history-more'),
                    onPressed: () => setState(() => _historyLimit += 100),
                    icon: const Icon(Icons.expand_more_rounded),
                    label: Text(
                      context.l10n.taskLoadHistory(
                        shown.length,
                        filtered.length,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskRow(
    int index,
    List<FocusTask> shown,
    List<FocusTask> allTasks,
    List<FocusProject> projects,
    TaskHierarchy hierarchy,
    Map<String, RecurringSeries> series, {
    required bool history,
  }) {
    final task = shown[index];
    final canReorder = !_selecting && !_searching && !history;
    final month = taskCompletionMonth(task);
    final monthStart =
        history &&
        (index == 0 || taskCompletionMonth(shown[index - 1]) != month);
    return Padding(
      key: ValueKey(task.id),
      padding: const EdgeInsets.only(bottom: LumenLayout.rowGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (monthStart)
            Padding(
              key: ValueKey('task-archive-$month'),
              padding: EdgeInsets.only(
                top: index == 0
                    ? 0
                    : LumenLayout.sectionGap - LumenLayout.rowGap,
                bottom: LumenLayout.titleGap,
              ),
              child: Text(
                task.completedAt == null
                    ? context.l10n.taskHistoryUnknown
                    : DateFormat.yMMMM(
                        Localizations.localeOf(context).languageCode,
                      ).format(task.completedAt!.toLocal()),
                style: TextStyle(
                  color: context.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          _TaskSwipeCard(
            task: task,
            project: _projectFor(task, projects, hierarchy),
            parentTitle: hierarchy.parentOf(task)?.title,
            depth: hierarchy.depthOf(task),
            isChanging: _organizing || _changingTasks.contains(task.id),
            selectionMode: _selecting,
            selected: _selectedIds.contains(task.id),
            nextRuleDate: nextTaskRuleDate(
              task,
              ref.read(calendarClockProvider)(),
              series: series[task.seriesId ?? task.id],
            ),
            onToggle: () => _setTaskCompleted(task.id, !task.isCompleted),
            onCircleTap: () => _selecting
                ? _toggleSelection(task.id)
                : _confirmTaskCompletion(task),
            onEdit: () => _selecting
                ? _toggleSelection(task.id)
                : _openEditor(task: task, projects: projects),
            onLongPress: () => _toggleSelection(task.id),
            onDelete: () => _deleteTask(task),
            onStart: () => _startFocus(task),
            onAddSubtask: () =>
                _openEditor(projects: projects, parentId: task.id),
            dragHandle: canReorder
                ? ReorderableDragStartListener(
                    index: index,
                    child: SizedBox.square(
                      dimension: 48,
                      child: Icon(
                        Icons.drag_indicator_rounded,
                        size: 20,
                        color: context.muted,
                      ),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildBulkActions(
    List<FocusProject> projects,
    List<FocusTask> selected,
    List<FocusTask> allTasks,
    List<FocusTask> shown,
  ) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 300),
    child: Material(
      elevation: 5,
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(context.l10n.taskSelectedCount(selected.length)),
                TextButton(
                  key: const ValueKey('task-select-all'),
                  onPressed: _organizing
                      ? null
                      : () => setState(() {
                          final ids = shown.map((task) => task.id).toSet();
                          if (_selectedIds.containsAll(ids)) {
                            _selectedIds.removeAll(ids);
                          } else {
                            _selectedIds.addAll(ids);
                          }
                        }),
                  child: Text(context.l10n.taskSelectResults),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (_organizing)
              const LinearProgressIndicator()
            else
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.tonalIcon(
                    key: const ValueKey('task-bulk-project'),
                    onPressed: selected.isEmpty
                        ? null
                        : () => _moveSelected(projects, selected, allTasks),
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: Text(context.l10n.taskMoveProject),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('task-bulk-date'),
                    onPressed: selected.isEmpty
                        ? null
                        : () => _dateSelected(selected),
                    icon: const Icon(Icons.event_outlined, size: 18),
                    label: Text(context.l10n.taskChangeDate),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> _moveSelected(
    List<FocusProject> projects,
    List<FocusTask> selected,
    List<FocusTask> allTasks,
  ) async {
    final ids = selected.map((task) => task.id).toSet();
    final hierarchy = TaskHierarchy(allTasks);
    final currentProjects = selected.map(hierarchy.projectIdOf).toSet();
    bool isCurrent(String? id) =>
        currentProjects.length == 1 && currentProjects.contains(id);
    final affected = {
      for (final id in ids) ...hierarchy.subtreeOf(id).map((task) => task.id),
    };
    final target = await showGlassSheet<({String? projectId})>(
      context,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .65,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(22),
            children: [
              LumenSheetHeader(title: context.l10n.taskMoveProject),
              const SizedBox(height: 8),
              Text(
                context.l10n.taskMoveProjectHelp(affected.length),
                style: TextStyle(color: context.muted),
              ),
              const SizedBox(height: 12),
              for (final project in <FocusProject?>[null, ...projects])
                ListTile(
                  key: project == null
                      ? const ValueKey('task-bulk-no-project')
                      : ValueKey('task-bulk-project-${project.id}'),
                  title: Text(project?.name ?? context.l10n.taskNoProject),
                  selected: isCurrent(project?.id),
                  trailing: isCurrent(project?.id)
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, (projectId: project?.id)),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || target == null) return;
    await _applyOrganization(
      ids,
      moveProject: true,
      projectId: target.projectId,
    );
  }

  Future<void> _dateSelected(List<FocusTask> selected) async {
    final ids = selected.map((task) => task.id).toSet();
    final canClear = selected.every((task) => task.recurrence.trim().isEmpty);
    final action = await showGlassSheet<String>(
      context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LumenSheetHeader(title: context.l10n.taskChangeDate),
              const SizedBox(height: 8),
              Text(
                context.l10n.taskChangeDateHelp,
                style: TextStyle(color: context.muted),
              ),
              ListTile(
                key: const ValueKey('task-bulk-date-today'),
                title: Text(context.l10n.taskDateToday),
                onTap: () => Navigator.pop(context, 'today'),
              ),
              ListTile(
                key: const ValueKey('task-bulk-date-tomorrow'),
                title: Text(context.l10n.taskDateTomorrow),
                onTap: () => Navigator.pop(context, 'tomorrow'),
              ),
              ListTile(
                key: const ValueKey('task-bulk-date-pick'),
                title: Text(context.l10n.taskDatePick),
                onTap: () => Navigator.pop(context, 'pick'),
              ),
              ListTile(
                key: const ValueKey('task-bulk-date-clear'),
                enabled: canClear,
                title: Text(context.l10n.taskDateClear),
                subtitle: canClear
                    ? null
                    : Text(context.l10n.taskRecurringKeepDate),
                onTap: () => Navigator.pop(context, 'clear'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    final now = ref.read(calendarClockProvider)();
    DateTime? day;
    if (action == 'pick') {
      day = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
      );
      if (!mounted || day == null) return;
    } else if (action != 'clear') {
      day = DateTime(
        now.year,
        now.month,
        now.day + (action == 'tomorrow' ? 1 : 0),
      );
    }
    await _applyOrganization(ids, changeDate: true, dueDay: day);
  }

  Future<void> _applyOrganization(
    Set<String> ids, {
    bool moveProject = false,
    String? projectId,
    bool changeDate = false,
    DateTime? dueDay,
  }) async {
    if (_organizing) return;
    setState(() => _organizing = true);
    try {
      final count = await ref
          .read(repositoryProvider)
          .organizeTasks(
            ids,
            moveProject: moveProject,
            projectId: projectId,
            changeDate: changeDate,
            dueDay: dueDay,
          );
      if (!mounted) return;
      context.haptics.selectionClick();
      setState(() {
        _selectedIds.clear();
        _selecting = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.taskOrganizedCount(count))),
        );
    } on Object {
      if (mounted) _showUpdateError();
    } finally {
      if (mounted) setState(() => _organizing = false);
    }
  }

  List<FocusTask> _visibleTasks(
    List<FocusTask> allTasks,
    TaskHierarchy hierarchy,
  ) {
    var visible = _searching
        ? allTasks
              .where((task) => taskMatchesSearch(task, _search.text))
              .toList()
        : filterTasks(allTasks, _bucket, _selectedDay);
    if (_projectFilter != null) {
      visible = visible
          .where((task) => hierarchy.projectIdOf(task) == _projectFilter)
          .toList();
    }
    if (_bucket == TaskBucket.completed && !_searching) {
      return sortCompletedTasks(visible);
    }
    return hierarchy.orderVisible(sortForDisplay(visible));
  }

  TaskHierarchy _hierarchyFor(List<FocusTask> tasks) {
    if (identical(_cachedTaskSource, tasks) && _cachedHierarchy != null) {
      return _cachedHierarchy!;
    }
    _cachedTaskSource = tasks;
    return _cachedHierarchy = TaskHierarchy(tasks);
  }

  Future<void> _confirmTaskCompletion(FocusTask task) async {
    if (!mounted ||
        _changingTasks.contains(task.id) ||
        _confirmingTaskCompletion) {
      return;
    }
    if (task.isCompleted) {
      await _setTaskCompleted(task.id, false);
      return;
    }
    _confirmingTaskCompletion = true;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(context.l10n.taskCompleteConfirmTitle),
          content: Text(context.l10n.taskCompleteConfirmMessage(task.title)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.copyd94a8eaf28),
            ),
            FilledButton(
              key: const ValueKey('task-complete-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.taskCompleteConfirmAction),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      // The stream may change while the dialog is open. Never toggle a newer
      // state or recreate a task removed by another action.
      final current = (ref.read(tasksProvider).value ?? const <FocusTask>[])
          .where((item) => item.id == task.id)
          .firstOrNull;
      if (current != null && !current.isCompleted) {
        await _setTaskCompleted(task.id, true);
      }
    } finally {
      _confirmingTaskCompletion = false;
    }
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
      context.haptics.selectionClick();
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
              showCloseIcon: true,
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

  Future<void> _deleteTask(FocusTask task) async {
    if (!mounted || _confirmingTaskDeletion) return;
    final current = ref.read(tasksProvider).value;
    if (current == null) return;
    final proposed = TaskHierarchy(current).subtreeOf(task.id);
    if (proposed.isEmpty ||
        proposed.any((item) => _changingTasks.contains(item.id))) {
      return;
    }
    _confirmingTaskDeletion = true;
    final changingIds = <String>{};
    var dialogClosed = false;
    void closeDialog(BuildContext dialogContext, bool confirmed) {
      if (dialogClosed) return;
      dialogClosed = true;
      Navigator.pop(dialogContext, confirmed);
    }

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(context.l10n.taskDeleteConfirmTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.taskDeleteConfirmMessage(proposed.first.title)),
              if (proposed.length > 1) ...[
                const SizedBox(height: 12),
                Text(context.l10n.taskDeleteDescendants(proposed.length - 1)),
              ],
              if (proposed.any(
                (item) => item.recurrence.trim().isNotEmpty,
              )) ...[
                const SizedBox(height: 12),
                Text(context.l10n.taskDeleteRecurringWarning),
              ],
              const SizedBox(height: 12),
              Text(context.l10n.taskDeleteHistoryAndUndo),
            ],
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => closeDialog(context, false),
              child: Text(context.l10n.copyd94a8eaf28),
            ),
            FilledButton(
              key: const ValueKey('task-delete-confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => closeDialog(context, true),
              child: Text(context.l10n.copy6cba6a2c08),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      final latest = ref.read(tasksProvider).value;
      if (latest == null) return;
      final deleted = TaskHierarchy(latest).subtreeOf(task.id);
      if (deleted.isEmpty) return;
      final proposedById = {for (final item in proposed) item.id: item};
      // Never silently expand the confirmed scope or discard edits made while
      // the dialog was open. Let the user review the latest data and retry.
      if (deleted.length != proposed.length ||
          deleted.any(
            (item) =>
                !mapEquals(item.toJson(), proposedById[item.id]?.toJson()) ||
                _changingTasks.contains(item.id),
          )) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.taskDeleteChanged)),
          );
        return;
      }
      changingIds.addAll(deleted.map((item) => item.id));
      setState(() => _changingTasks.addAll(changingIds));
      await ref.read(repositoryProvider).deleteTasks(changingIds.toList());
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(context.l10n.copyaa46ff04ec),
            action: SnackBarAction(
              label: context.l10n.copy414c2063d5,
              onPressed: () async {
                if (!mounted) return;
                try {
                  await ref.read(repositoryProvider).saveTasks(deleted);
                } on Object {
                  if (mounted) _showUpdateError();
                }
              },
            ),
            behavior: SnackBarBehavior.floating,
            showCloseIcon: true,
          ),
        );
    } on Object {
      if (mounted) _showUpdateError();
    } finally {
      _confirmingTaskDeletion = false;
      if (mounted && changingIds.isNotEmpty) {
        setState(() => _changingTasks.removeAll(changingIds));
      }
    }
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
    if (mounted) {
      context.haptics.selectionClick();
    }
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

  Future<void> _showProjects() async {
    await showGlassSheet<void>(
      context,
      builder: (context) => const _ProjectsSheet(),
    );
    if (!mounted || _projectFilter == null) return;
    final projects = ref.read(projectsProvider).asData?.value;
    if (projects != null && projects.every((p) => p.id != _projectFilter)) {
      _changeView(() => _projectFilter = null);
    }
  }

  Widget _buildAddButton(BuildContext context) => FloatingActionButton.extended(
    isExtended:
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(14) <= 21,
    onPressed: () => _openEditor(
      projects: ref.read(projectsProvider).value ?? const <FocusProject>[],
    ),
    icon: const Icon(Icons.add_rounded),
    label: Text(context.l10n.copy1466170a64),
    tooltip: context.l10n.copy1466170a64,
    backgroundColor: context.accent,
    foregroundColor: Theme.of(context).colorScheme.onPrimary,
    elevation: 2,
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
    required this.title,
    required this.onProjectAction,
    required this.onSearch,
    required this.onSelect,
    required this.searching,
  });

  final bool searching;
  final VoidCallback? onSearch, onSelect;
  final int openCount;
  final int completedCount;
  final String title;
  final VoidCallback onProjectAction;

  @override
  Widget build(BuildContext context) => LumenPageHeader(
    title: title.isEmpty || title == defaultTaskTitle
        ? context.t(defaultTaskTitle, defaultTaskTitleEnglish)
        : title,
    subtitle: context.l10n.message446ea1de(
      openCount.toString(),
      completedCount.toString(),
    ),
    actions: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const ValueKey('task-search-toggle'),
          tooltip: context.l10n.taskSearchAction,
          onPressed: onSearch,
          icon: Icon(
            searching ? Icons.search_off_rounded : Icons.search_rounded,
          ),
          style: IconButton.styleFrom(
            foregroundColor: context.muted,
            minimumSize: const Size(48, 48),
          ),
        ),
        PopupMenuButton<String>(
          key: const ValueKey('task-bulk-toggle'),
          tooltip: context.l10n.taskBulkAction,
          onSelected: (action) {
            if (action == 'projects') {
              onProjectAction();
            } else if (action == 'selection') {
              onSelect?.call();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'projects',
              child: Row(
                children: [
                  const Icon(Icons.folder_open_rounded, size: 19),
                  const SizedBox(width: 10),
                  Flexible(child: Text(context.l10n.copy2add18dfdb)),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'selection',
              enabled: onSelect != null,
              child: Row(
                children: [
                  const Icon(Icons.checklist_rounded, size: 19),
                  const SizedBox(width: 10),
                  Flexible(child: Text(context.l10n.taskBulkAction)),
                ],
              ),
            ),
          ],
          icon: const Icon(Icons.more_horiz_rounded),
          style: IconButton.styleFrom(
            foregroundColor: context.muted,
            minimumSize: const Size(48, 48),
          ),
        ),
      ],
    ),
  );
}

class _TodayLoadSummary extends StatelessWidget {
  const _TodayLoadSummary({
    required this.openTasks,
    required this.estimatedPomodoros,
    required this.completedPomodoros,
    required this.dailyTarget,
  });

  final int openTasks;
  final int estimatedPomodoros;
  final int completedPomodoros;
  final int dailyTarget;

  @override
  Widget build(BuildContext context) {
    final progress = dailyTarget <= 0
        ? 0.0
        : (completedPomodoros / dailyTarget).clamp(0.0, 1.0);
    return GlassCard(
      key: const ValueKey('today-load-summary'),
      padding: const EdgeInsets.symmetric(
        horizontal: LumenLayout.cardPadding,
        vertical: LumenLayout.cardGap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: LumenLayout.titleGap,
            runSpacing: LumenLayout.subtitleGap,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: LumenLayout.titleGap,
                children: [
                  Icon(
                    Icons.wb_sunny_outlined,
                    size: 17,
                    color: context.accentText,
                  ),
                  Flexible(
                    child: Text(
                      context.t('今日一览', 'Today at a glance'),
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: LumenLayout.subtitleGap,
                children: [
                  Flexible(
                    child: Text(
                      context.t('今日目标', 'Daily goal'),
                      style: TextStyle(color: context.muted, fontSize: 11),
                    ),
                  ),
                  Text(
                    '$completedPomodoros / $dailyTarget',
                    key: const ValueKey('today-load-goal'),
                    style: TextStyle(
                      color: context.fg,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: LumenLayout.titleGap),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: context.accent.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation(context.accent),
            ),
          ),
          const SizedBox(height: LumenLayout.cardGap),
          Row(
            children: [
              Expanded(
                child: _TodayLoadMetric(
                  value: openTasks,
                  label: context.t('待办', 'To do'),
                  valueKey: 'today-load-open-value',
                ),
              ),
              _TodayLoadDivider(),
              Expanded(
                child: _TodayLoadMetric(
                  value: estimatedPomodoros,
                  label: context.t('预计番茄', 'Estimated'),
                  valueKey: 'today-load-estimated-value',
                ),
              ),
              _TodayLoadDivider(),
              Expanded(
                child: _TodayLoadMetric(
                  value: completedPomodoros,
                  label: context.t('完成番茄', 'Done today'),
                  valueKey: 'today-load-completed-value',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayLoadMetric extends StatelessWidget {
  const _TodayLoadMetric({
    required this.value,
    required this.label,
    required this.valueKey,
  });

  final int value;
  final String label;
  final String valueKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$value',
        key: ValueKey(valueKey),
        style: TextStyle(
          color: context.fg,
          fontSize: 17,
          height: 1.1,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: LumenLayout.subtitleGap),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(color: context.muted, fontSize: 11),
        ),
      ),
    ],
  );
}

class _TodayLoadDivider extends StatelessWidget {
  const _TodayLoadDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 28,
    margin: const EdgeInsets.symmetric(horizontal: 10),
    color: context.fg.withValues(alpha: 0.08),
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
    return GlassCard.compact(
      padding: const EdgeInsets.all(6),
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
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
                  decoration: BoxDecoration(
                    color: selected ? context.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                    border: isToday && !selected
                        ? Border.all(color: context.accentText)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          format.format(day).toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.5,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? Theme.of(context).colorScheme.onPrimary
                                : context.muted,
                          ),
                        ),
                      ),
                      const SizedBox(height: LumenLayout.subtitleGap),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 17,
                            height: 1,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected
                                ? Theme.of(context).colorScheme.onPrimary
                                : context.fg,
                          ),
                        ),
                      ),
                      const SizedBox(height: LumenLayout.subtitleGap),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isToday
                              ? (selected
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : context.accentText)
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
    return LumenSegmentedControl<TaskBucket>(
      segments: [
        for (final option in options)
          ButtonSegment(
            value: option.$1,
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(context.t(option.$2, option.$3), maxLines: 1),
            ),
          ),
      ],
      value: value,
      onChanged: onChanged,
    );
  }
}

class _ProjectFilters extends StatelessWidget {
  const _ProjectFilters({
    required this.projects,
    required this.selectedId,
    required this.onChanged,
  });

  final List<FocusProject> projects;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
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
              color: _projectIconColor(context, project.color),
              icon: _projectIcon(project.icon),
              onTap: () => onChanged(project.id),
            ),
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
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width / 2),
    child: ChoiceChip(
      tooltip: label,
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      avatar: icon == null || selected
          ? null
          : Icon(icon, size: 16, color: color),
      selected: selected,
      onSelected: (_) => onTap(),
    ),
  );
}

class _ListCaption extends StatelessWidget {
  const _ListCaption({
    required this.bucket,
    required this.selectedDay,
    required this.count,
    required this.searching,
    required this.selecting,
  });

  final bool searching, selecting;
  final TaskBucket bucket;
  final DateTime selectedDay;
  final int count;

  @override
  Widget build(BuildContext context) {
    final title = searching
        ? context.l10n.taskSearchResults
        : switch (bucket) {
            TaskBucket.today =>
              isSameDay(selectedDay, DateTime.now())
                  ? context.l10n.copy76c71c02ea
                  : DateFormat.MMMEd(
                      Localizations.localeOf(context).languageCode,
                    ).format(selectedDay),
            TaskBucket.planned => context.l10n.copy366fee6657,
            TaskBucket.completed => context.l10n.copy58782c566c,
          };
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: LumenLayout.titleGap,
      runSpacing: LumenLayout.subtitleGap,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: LumenLayout.titleGap,
          children: [
            Flexible(
              child: Text(title, style: LumenLayout.sectionTitle(context)),
            ),
            Text(
              '$count',
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ],
        ),
        if (selecting)
          _TaskHint(
            icon: Icons.checklist_rounded,
            text: context.l10n.taskSelectionHint,
          ),
      ],
    );
  }
}

class _TaskHint extends StatelessWidget {
  const _TaskHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: LumenLayout.subtitleGap,
    children: [
      Icon(icon, size: 15, color: context.muted),
      Flexible(
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.muted, fontSize: 11),
        ),
      ),
    ],
  );
}

class _TaskSwipeCard extends StatelessWidget {
  const _TaskSwipeCard({
    required this.task,
    required this.project,
    required this.depth,
    required this.isChanging,
    required this.onToggle,
    required this.onCircleTap,
    required this.onEdit,
    required this.onDelete,
    required this.onStart,
    required this.onAddSubtask,
    required this.dragHandle,
    this.parentTitle,
    this.selectionMode = false,
    this.selected = false,
    this.nextRuleDate,
    this.onLongPress,
  });

  final bool selectionMode, selected;
  final DateTime? nextRuleDate;
  final VoidCallback? onLongPress;
  final FocusTask task;
  final FocusProject? project;
  final String? parentTitle;
  final int depth;
  final bool isChanging;
  final VoidCallback onToggle;
  final VoidCallback onCircleTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onStart;
  final VoidCallback onAddSubtask;
  final Widget? dragHandle;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(LumenLayout.compactRadius);
    return Slidable(
      key: ValueKey('slide-${task.id}'),
      enabled: !selectionMode,
      startActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.26,
        children: [
          SlidableAction(
            onPressed: isChanging ? null : (_) => onToggle(),
            backgroundColor: context.accent,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            icon: task.isCompleted ? Icons.undo_rounded : Icons.check_rounded,
            label: task.isCompleted
                ? context.l10n.copy9f89b87f97
                : context.l10n.copy23c91b78cd,
            borderRadius: radius,
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.50,
        children: [
          SlidableAction(
            onPressed: isChanging ? null : (_) => onEdit(),
            backgroundColor: context.muted,
            foregroundColor: Theme.of(context).colorScheme.surface,
            icon: Icons.edit_rounded,
            label: context.l10n.copyed035142dc,
            borderRadius: radius,
          ),
          SlidableAction(
            onPressed: isChanging ? null : (_) => onDelete(),
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
            icon: Icons.delete_outline_rounded,
            label: context.l10n.copy6cba6a2c08,
            borderRadius: radius,
          ),
        ],
      ),
      child: GlassCard.compact(
        padding: EdgeInsets.zero,
        selected: selectionMode && selected,
        child: InkWell(
          borderRadius: radius,
          onTap: isChanging ? null : onEdit,
          onLongPress: isChanging ? null : onLongPress,
          child: LayoutBuilder(builder: _buildRow),
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, BoxConstraints constraints) {
    final actionAxis = constraints.maxWidth >= 480
        ? Axis.horizontal
        : Axis.vertical;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: depth.clamp(0, 3) * LumenLayout.titleGap,
        end: selectionMode ? LumenLayout.cardGap : LumenLayout.subtitleGap,
      ),
      child: Row(
        children: [
          _buildToggle(context),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: LumenLayout.cardGap,
              ),
              child: _buildDetails(context),
            ),
          ),
          if (!selectionMode) ...[
            const SizedBox(width: LumenLayout.titleGap),
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: LumenLayout.titleGap,
              ),
              child: _buildFocusAction(context, actionAxis),
            ),
            Flex(
              direction: actionAxis,
              mainAxisSize: MainAxisSize.min,
              children: [_buildMoreMenu(context), ?dragHandle],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildToggle(BuildContext context) {
    final checked = selectionMode ? selected : task.isCompleted;
    return GestureDetector(
      key: ValueKey('task-toggle-${task.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: isChanging ? null : onCircleTap,
      child: Semantics(
        button: true,
        enabled: !isChanging,
        checked: checked,
        label: selectionMode
            ? context.l10n.taskSelectTask(task.title)
            : checked
            ? context.l10n.copy7cfc7a384d
            : context.l10n.copyfd4448459f,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: checked ? context.accent : Colors.transparent,
              border: Border.all(
                color: checked ? context.accent : context.muted,
                width: 1.5,
              ),
            ),
            child: checked
                ? Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onPrimary,
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    late final shortDate = DateFormat.MMMd(locale);
    final due = task.dueAt;
    final isOverdue =
        due != null && due.isBefore(DateTime.now()) && !task.isCompleted;
    final primary = <Widget>[
      if (due != null)
        _MetaLabel(
          icon: isOverdue ? Icons.warning_amber_rounded : Icons.event_outlined,
          label: shortDate.format(due),
          primary: true,
          color: isOverdue ? context.danger : context.fg,
        ),
      if (project != null)
        _MetaLabel(
          icon: _projectIcon(project!.icon),
          iconColor: _projectIconColor(context, project!.color),
          label: project!.name,
          primary: true,
          maxLines: 1,
        ),
    ];
    final secondary = <Widget>[
      if (task.recurrence.trim().isNotEmpty)
        _MetaLabel(
          icon: Icons.repeat_rounded,
          label: recurrenceLabel(task.recurrence, context.t),
        ),
      if (nextRuleDate != null)
        _MetaLabel(
          icon: Icons.event_repeat_rounded,
          label: context.l10n.taskNextRuleDate(shortDate.format(nextRuleDate!)),
        ),
      if (task.reminderAt != null)
        _MetaLabel(
          icon: Icons.notifications_none_rounded,
          label: DateFormat.jm(locale).format(task.reminderAt!),
        ),
      if (task.note.trim().isNotEmpty)
        Icon(
          Icons.notes_rounded,
          semanticLabel: context.l10n.copy5b9cf6ea35,
          size: 13,
          color: context.muted,
        ),
      if (parentTitle != null)
        _MetaLabel(
          icon: Icons.subdirectory_arrow_right_rounded,
          label: '${context.l10n.copy84ac0713a7} $parentTitle',
          maxLines: 1,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: LumenLayout.subtitleGap,
      children: [
        Row(
          children: [
            if (task.priority != TaskPriority.none)
              Container(
                width: 3,
                height: 16,
                margin: const EdgeInsets.only(right: 7),
                decoration: BoxDecoration(
                  color: _priorityColor(task.priority, context),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            Expanded(
              child: Text(
                task.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: task.isCompleted ? context.muted : context.fg,
                  fontSize: 16,
                  height: 1.3,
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
        for (final labels in [primary, secondary])
          if (labels.isNotEmpty)
            Wrap(
              spacing: LumenLayout.titleGap,
              runSpacing: LumenLayout.subtitleGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: labels,
            ),
      ],
    );
  }

  Widget _buildFocusAction(BuildContext context, Axis direction) => Flex(
    direction: direction,
    mainAxisSize: MainAxisSize.min,
    spacing: direction == Axis.horizontal ? LumenLayout.titleGap : 3,
    children: [
      Semantics(
        button: true,
        label: context.l10n.copy04cbb1900b,
        child: Tooltip(
          message: context.l10n.copy04cbb1900b,
          child: IconButton(
            onPressed: isChanging ? null : onStart,
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            style: IconButton.styleFrom(
              backgroundColor: context.accent.withValues(alpha: 0.12),
              foregroundColor: context.accentText,
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 25),
          ),
        ),
      ),
      Container(
        constraints: const BoxConstraints(minWidth: 42, maxWidth: 48),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: context.accent.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(8),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${task.completedPomodoros}/${task.estimatedPomodoros}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.accentText,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _buildMoreMenu(BuildContext context) => PopupMenuButton<String>(
    key: ValueKey('task-more-${task.id}'),
    tooltip: context.t('更多任务操作', 'More task actions'),
    enabled: !isChanging,
    onSelected: (action) {
      switch (action) {
        case 'edit':
          onEdit();
        case 'subtask':
          onAddSubtask();
        case 'delete':
          onDelete();
      }
    },
    itemBuilder: (context) => [
      PopupMenuItem(
        value: 'edit',
        child: Row(
          children: [
            const Icon(Icons.edit_rounded, size: 18),
            const SizedBox(width: 10),
            Text(context.l10n.copyed035142dc),
          ],
        ),
      ),
      PopupMenuItem(
        value: 'subtask',
        child: Row(
          children: [
            const Icon(Icons.subdirectory_arrow_right_rounded, size: 18),
            const SizedBox(width: 10),
            Text(context.l10n.copyc9eb16c472),
          ],
        ),
      ),
      PopupMenuItem(
        value: 'delete',
        child: Row(
          children: [
            Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 10),
            Text(context.l10n.copy6cba6a2c08),
          ],
        ),
      ),
    ],
    icon: const Icon(Icons.more_horiz_rounded, size: 19),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      foregroundColor: context.muted,
      minimumSize: const Size(48, 48),
      padding: EdgeInsets.zero,
    ),
  );
}

class _MetaLabel extends StatelessWidget {
  const _MetaLabel({
    required this.icon,
    required this.label,
    this.primary = false,
    this.iconColor,
    this.color,
    this.maxLines = 2,
  });
  final IconData icon;
  final String label;
  final bool primary;
  final Color? iconColor;
  final Color? color;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? (primary ? context.fg : context.muted);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: primary ? 15 : 13, color: iconColor ?? foreground),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            label,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground,
              fontSize: primary ? 12 : 11,
              height: 1.35,
              fontWeight: primary ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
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
              color: context.accentText,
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

class _TaskEditorSheetState extends ConsumerState<_TaskEditorSheet>
    with LumenSaveState<_TaskEditorSheet> {
  late final String _draftId = newId();
  late final TextEditingController _title;
  late final TextEditingController _note;
  late int _estimate;
  late TaskPriority _priority;
  String? _projectId;
  DateTime? _dueAt;
  DateTime? _reminderAt;
  String _recurrence = '';
  bool _titleEdited = false;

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

  void _edit(VoidCallback change) {
    clearSaveError();
    setState(change);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final missingTitle = _title.text.trim().isEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              LumenSheetHeader(
                busy: saving,
                title: widget.task == null
                    ? (widget.parentId == null
                          ? context.l10n.copybf1ca1e28a
                          : context.l10n.copy5795ac949d)
                    : context.l10n.copyac200d12cb,
              ),
              const SizedBox(height: 15),
              TextField(
                controller: _title,
                enabled: !saving,
                onChanged: (_) => _edit(() => _titleEdited = true),
                autofocus: widget.task == null,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                maxLength: 120,
                decoration: InputDecoration(
                  hintText: context.l10n.copyfd08df6fc3,
                  labelText: context.l10n.copye7ded3bb51,
                  errorText: _titleEdited && missingTitle
                      ? context.t('请输入任务标题', 'Enter a task title')
                      : null,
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
                      onPressed: !saving && _estimate > 1
                          ? () => _edit(() => _estimate--)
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
                      onPressed: !saving && _estimate < 12
                          ? () => _edit(() => _estimate++)
                          : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _EditorSection(
                title: _priorityLabel(_priority, context),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    for (final priority in TaskPriority.values)
                      ChoiceChip(
                        tooltip: _priorityLabel(priority, context),
                        label: Icon(
                          switch (priority) {
                            TaskPriority.none => Icons.outlined_flag_rounded,
                            TaskPriority.low =>
                              Icons.keyboard_arrow_down_rounded,
                            TaskPriority.medium => Icons.drag_handle_rounded,
                            TaskPriority.high =>
                              Icons.keyboard_arrow_up_rounded,
                          },
                          size: 18,
                          semanticLabel: _priorityLabel(priority, context),
                          color: saving
                              ? null
                              : _priorityColor(priority, context),
                        ),
                        selected: priority == _priority,
                        onSelected: saving
                            ? null
                            : (_) => _edit(() => _priority = priority),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionLabel(context, context.l10n.copy7a05b0c011),
              const SizedBox(height: 8),
              _ProjectDropdown(
                projects: widget.projects,
                value: _projectId,
                onChanged: saving
                    ? null
                    : (value) => _edit(() => _projectId = value),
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
                  onTap: saving ? null : _pickDue,
                  onClear: _dueAt == null || saving
                      ? null
                      : () => _edit(() => _dueAt = null),
                ),
                const SizedBox(height: 8),
                _DateField(
                  icon: Icons.notifications_none_rounded,
                  title: context.l10n.copy05c588b193,
                  value: _reminderAt == null
                      ? null
                      : '${DateFormat.MMMd(Localizations.localeOf(context).languageCode).format(_reminderAt!)} · ${DateFormat.jm(Localizations.localeOf(context).languageCode).format(_reminderAt!)}',
                  onTap: saving ? null : _pickReminder,
                  onClear: _reminderAt == null || saving
                      ? null
                      : () => _edit(() => _reminderAt = null),
                ),
                const SizedBox(height: 14),
                _sectionLabel(context, context.l10n.copy62c7e53ca7),
                const SizedBox(height: 8),
                _RecurrencePicker(
                  value: _recurrence,
                  onChanged: saving
                      ? null
                      : (value) => _edit(() => _recurrence = value),
                ),
              ],
              const SizedBox(height: 15),
              _sectionLabel(context, context.l10n.copy5b9cf6ea35),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                enabled: !saving,
                onChanged: (_) => clearSaveError(),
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
              if (saveError != null) _EditorError(message: saveError!),
              LumenSaveButton(
                label: context.l10n.copy4d5762632b,
                saving: saving,
                onPressed: missingTitle ? null : _save,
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
      fontSize: 12,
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
    if (mounted && picked != null) _edit(() => _dueAt = picked);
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
    if (mounted && picked != null) _edit(() => _reminderAt = picked);
  }

  Future<DateTime?> _pickDateTimeSheet({
    required DateTime initial,
    required String title,
    required DateTime firstDate,
    required DateTime lastDate,
    bool includeTime = false,
  }) {
    final initialDay = _dateOnly(initial);
    var selectedDay = initialDay;
    var selectedTime = TimeOfDay.fromDateTime(initial);
    return showGlassSheet<DateTime>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            10,
            18,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LumenSheetHeader(title: title),
                const SizedBox(height: 8),
                CalendarDatePicker(
                  initialDate: selectedDay,
                  firstDate: initialDay.isBefore(firstDate)
                      ? initialDay
                      : firstDate,
                  lastDate: initialDay.isAfter(lastDate)
                      ? initialDay
                      : lastDate,
                  onDateChanged: (date) =>
                      setSheetState(() => selectedDay = _dateOnly(date)),
                ),
                if (includeTime) ...[
                  const SizedBox(height: 3),
                  Text(
                    context.l10n.copy5f5e151063,
                    style: TextStyle(
                      color: context.muted,
                      fontSize: 12,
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
    if (title.isEmpty || saving) return;
    final now = DateTime.now();
    final existing = widget.task;
    final task = existing == null
        ? FocusTask(
            id: _draftId,
            title: title,
            note: _note.text.trim(),
            projectId: _projectId,
            parentId: widget.parentId,
            priority: _priority,
            estimatedPomodoros: _estimate,
            dueAt: _dueAt,
            reminderAt: _reminderAt,
            recurrence: _recurrence,
            sortOrder: now.millisecondsSinceEpoch,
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
    await saveAndClose(
      () => ref.read(repositoryProvider).saveTask(task),
      errorMessage: context.l10n.copyf683661b87,
    );
  }
}

class _EditorError extends StatelessWidget {
  const _EditorError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(message, style: TextStyle(color: context.danger)),
    ),
  );
}

class _EditorSection extends StatelessWidget {
  const _EditorSection({required this.title, required this.trailing});
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      Text(
        title,
        style: TextStyle(
          color: context.fg,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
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
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String?>(
    initialValue: projects.any((project) => project.id == value) ? value : null,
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
                color: _projectIconColor(context, project.color),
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
  final VoidCallback? onTap;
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
            Icon(
              icon,
              color: onTap == null ? context.muted : context.accentText,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: onTap == null ? context.muted : context.fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (value != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      value!,
                      style: TextStyle(color: context.muted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            if (value != null)
              IconButton(
                tooltip: context.l10n.copy7164bdadb3,
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, size: 18),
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
  final ValueChanged<String>? onChanged;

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
      children: [
        for (final option in choices)
          ChoiceChip(
            label: Text(context.t(option.$2, option.$3)),
            selected: chosen == option.$1,
            onSelected: onChanged == null
                ? null
                : (_) => _select(context, option.$1),
          ),
      ],
    );
  }

  Future<void> _select(BuildContext context, String choice) async {
    switch (choice) {
      case 'daily':
        onChanged?.call(TaskRecurrence.daily);
      case 'weekdays':
        onChanged?.call(TaskRecurrence.weekdays);
      case 'weekly':
        final days = await _pickWeekdays(context);
        if (context.mounted && days != null) {
          onChanged?.call(TaskRecurrence.weekly(days));
        }
      case 'custom':
        final day = await _pickMonthDay(context);
        if (context.mounted && day != null) {
          onChanged?.call(TaskRecurrence.monthly([day]));
        }
      default:
        onChanged?.call(TaskRecurrence.none);
    }
  }

  Future<List<int>?> _pickWeekdays(BuildContext context) {
    final days = value.startsWith(TaskRecurrence.weeklyPrefix)
        ? value
              .substring(TaskRecurrence.weeklyPrefix.length)
              .split(',')
              .map(int.tryParse)
              .whereType<int>()
              .where((day) => day >= 1 && day <= 7)
              .toSet()
        : <int>{DateTime.now().weekday};
    final labels = DateFormat.E(Localizations.localeOf(context).languageCode)
        .dateSymbols
        .SHORTWEEKDAYS;
    return showGlassSheet<List<int>>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LumenSheetHeader(title: context.l10n.copy3cbc61cd2f),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                    FilterChip(
                      label: Text(labels[day % 7]),
                      selected: days.contains(day),
                      onSelected: (selected) => setSheetState(() {
                        if (selected) {
                          days.add(day);
                        } else {
                          days.remove(day);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (days.isEmpty)
                _EditorError(
                  message: context.t('请至少选择一天', 'Choose at least one day'),
                ),
              FilledButton(
                onPressed: days.isEmpty
                    ? null
                    : () =>
                          Navigator.of(sheetContext).pop(days.toList()..sort()),
                child: Text(context.l10n.copy9d4c15d038),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<int?> _pickMonthDay(BuildContext context) {
    final initialDay = value.startsWith(TaskRecurrence.monthlyPrefix)
        ? value.substring(TaskRecurrence.monthlyPrefix.length).split(',').first
        : DateTime.now().day.toString();
    var day = int.tryParse(initialDay);
    return showGlassSheet<int>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final selectedDay = day;
          final valid =
              selectedDay != null && selectedDay >= 1 && selectedDay <= 31;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LumenSheetHeader(title: context.l10n.copy9b2d8be23b),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: initialDay,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (text) =>
                        setSheetState(() => day = int.tryParse(text)),
                    decoration: InputDecoration(
                      labelText: context.l10n.copya54f77766f,
                      errorText: valid
                          ? null
                          : context.t(
                              '请输入 1 到 31 之间的日期',
                              'Enter a day from 1 to 31',
                            ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: valid
                        ? () => Navigator.of(sheetContext).pop(selectedDay)
                        : null,
                    child: Text(context.l10n.copy9d4c15d038),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProjectEditorSheet extends ConsumerStatefulWidget {
  const _ProjectEditorSheet({required this.sortOrder});
  final int sortOrder;

  @override
  ConsumerState<_ProjectEditorSheet> createState() =>
      _ProjectEditorSheetState();
}

class _ProjectEditorSheetState extends ConsumerState<_ProjectEditorSheet>
    with LumenSaveState<_ProjectEditorSheet> {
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

  final _name = TextEditingController();
  final _draftId = newId();
  int _color = _colors.first;
  bool _nameEdited = false;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (saving) return;
    if (name.isEmpty) {
      setState(() => _nameEdited = true);
      return;
    }
    final project = FocusProject(
      id: _draftId,
      name: name,
      color: _color,
      sortOrder: widget.sortOrder,
    );
    await saveAndClose(
      () => ref.read(repositoryProvider).saveProject(project),
      errorMessage: context.l10n.copyf683661b87,
    );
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
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LumenSheetHeader(title: context.l10n.copy2308993571, busy: saving),
          const SizedBox(height: 14),
          TextField(
            key: const Key('project-name-field'),
            controller: _name,
            enabled: !saving,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) {
              clearSaveError();
              setState(() => _nameEdited = true);
            },
            decoration: InputDecoration(
              labelText: context.l10n.copy84f28b852b,
              errorText: _nameEdited && _name.text.trim().isEmpty
                  ? context.t('请输入清单名称', 'Enter a project name')
                  : null,
              prefixIcon: const Icon(Icons.folder_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (index, value) in _colors.indexed)
                Semantics(
                  button: true,
                  enabled: !saving,
                  selected: _color == value,
                  label: context.t(
                    '清单颜色 ${index + 1}',
                    'Project color ${index + 1}',
                  ),
                  child: InkWell(
                    key: ValueKey('project-color-$value'),
                    onTap: saving
                        ? null
                        : () {
                            clearSaveError();
                            setState(() => _color = value);
                          },
                    customBorder: const CircleBorder(),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Container(
                        width: 34,
                        height: 34,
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
                        child: _color == value
                            ? const Icon(
                                Icons.check_rounded,
                                size: 22,
                                color: Colors.black87,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (saveError != null) _EditorError(message: saveError!),
          SizedBox(
            width: double.infinity,
            child: LumenSaveButton(
              key: const Key('project-save-button'),
              label: context.l10n.copy64f9f5f785,
              saving: saving,
              onPressed: _name.text.trim().isEmpty ? null : _save,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProjectsSheet extends ConsumerStatefulWidget {
  const _ProjectsSheet();

  @override
  ConsumerState<_ProjectsSheet> createState() => _ProjectsSheetState();
}

class _ProjectsSheetState extends ConsumerState<_ProjectsSheet> {
  FocusProject? _deleted;
  bool _updating = false;
  bool _updateFailed = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(projectsProvider);
    final projects = state.value ?? const <FocusProject>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumenSheetHeader(
            title: context.l10n.copy8da6f090ef,
            busy: _updating,
            trailing: FilledButton.icon(
              onPressed: _updating || !state.hasValue
                  ? null
                  : () => showGlassSheet<void>(
                      context,
                      builder: (context) => _ProjectEditorSheet(
                        sortOrder: (projects.lastOrNull?.sortOrder ?? -1) + 1,
                      ),
                    ),
              icon: MediaQuery.textScalerOf(context).scale(14) > 18
                  ? null
                  : const Icon(Icons.add_rounded),
              label: Text(context.l10n.copy891f3045c0),
            ),
          ),
          const SizedBox(height: 14),
          if (state.isLoading || _updating) const LinearProgressIndicator(),
          if (state.hasError)
            TextButton(
              onPressed: () => ref.invalidate(projectsProvider),
              child: Text(context.l10n.copyaacf717537),
            ),
          if (_updateFailed) _EditorError(message: context.l10n.copy786e9ed1db),
          if (_deleted case final project?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.copy66bb480038),
              subtitle: Text(
                project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(
                onPressed: _updating
                    ? null
                    : () => _updateProject(project, restore: true),
                child: Text(context.l10n.copy414c2063d5),
              ),
            ),
          if (projects.isEmpty && state.hasValue && _deleted == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                context.l10n.copyc0ed8d2b6e,
                style: TextStyle(color: context.muted),
              ),
            )
          else if (projects.isNotEmpty)
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: projects.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final project = projects[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: Color(project.color)
                          .withValues(alpha: 0.18),
                      child: Icon(
                        _projectIcon(project.icon),
                        color: _projectIconColor(context, project.color),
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
                      onPressed: _updating
                          ? null
                          : () => _updateProject(project),
                      color: context.danger,
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _updateProject(
    FocusProject project, {
    bool restore = false,
  }) async {
    if (_updating) return;
    setState(() {
      _updating = true;
      _updateFailed = false;
    });
    try {
      final repository = ref.read(repositoryProvider);
      if (restore) {
        await repository.saveProject(project);
      } else {
        await repository.deleteProject(project.id);
      }
      if (!mounted) return;
      context.haptics.mediumImpact();
      setState(() => _deleted = restore ? null : project);
    } on Object {
      if (mounted) setState(() => _updateFailed = true);
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

Color _priorityColor(TaskPriority priority, BuildContext context) =>
    switch (priority) {
      TaskPriority.none => context.muted,
      TaskPriority.low => context.restText,
      TaskPriority.medium => context.accentText,
      TaskPriority.high => context.danger,
    };

String _priorityLabel(TaskPriority priority, BuildContext context) =>
    switch (priority) {
      TaskPriority.none => context.l10n.copy15ea695c95,
      TaskPriority.low => context.l10n.copyf91dcfe05a,
      TaskPriority.medium => context.l10n.copy6257fd6f0f,
      TaskPriority.high => context.l10n.copyaea08b9581,
    };

Color _projectIconColor(BuildContext context, int value) {
  final color = Color(value);
  return ThemeData.estimateBrightnessForColor(color) ==
          Theme.of(context).brightness
      ? Color.lerp(color, context.fg, 0.5)!
      : color;
}

IconData _projectIcon(String name) => switch (name) {
  'school' => Icons.school_rounded,
  'work' => Icons.work_outline_rounded,
  'heart' => Icons.favorite_border_rounded,
  'book' => Icons.menu_book_rounded,
  'home' => Icons.home_outlined,
  'fitness' => Icons.fitness_center_rounded,
  _ => Icons.folder_rounded,
};
