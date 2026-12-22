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

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _selecting ? null : _buildAddButton(context),
      bottomNavigationBar: _selecting
          ? Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Align(
                heightFactor: 1,
                child: _buildBulkActions(projects, selected, allTasks, shown),
              ),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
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
                        onProjectAction: () => _showProjects(projects),
                        searching: _searchOpen,
                        selecting: _selecting,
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
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                sliver: SliverToBoxAdapter(
                  child: _DateStrip(
                    selectedDay: _selectedDay,
                    onChanged: (day) => _changeView(() => _selectedDay = day),
                  ),
                ),
              ),
            if (showTodayOverview)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                sliver: SliverToBoxAdapter(
                  child: _TodayLoadSummary(
                    openTasks: todayTasks.length,
                    estimatedPomodoros: estimatedPomodoros,
                    completedPomodoros: completedToday,
                    dailyTarget: dailyTarget,
                  ),
                ),
              ),
            if (!_selecting && !_searchOpen)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 7),
                sliver: SliverToBoxAdapter(
                  child: _BucketSelector(
                    value: _bucket,
                    onChanged: (bucket) => _changeView(() => _bucket = bucket),
                  ),
                ),
              ),
            if (!_selecting)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
                sliver: SliverToBoxAdapter(
                  child: _ProjectFilters(
                    projects: projects,
                    selectedId: _projectFilter,
                    onChanged: (id) => _changeView(() => _projectFilter = id),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_searchOpen && !_selecting)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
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
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 7, 22, 8),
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
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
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
            if (history && shown.length < filtered.length)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 130),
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
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (monthStart)
            Padding(
              key: ValueKey('task-archive-$month'),
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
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
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.drag_indicator_rounded,
                        size: 20,
                        color: context.muted.withValues(alpha: .48),
                      ),
                    ),
                  )
                : const SizedBox(width: 40, height: 40),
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
              Text(
                context.l10n.taskMoveProject,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.taskMoveProjectHelp(affected.length),
                style: TextStyle(color: context.muted),
              ),
              const SizedBox(height: 12),
              ListTile(
                key: const ValueKey('task-bulk-no-project'),
                title: Text(context.l10n.taskNoProject),
                onTap: () => Navigator.pop(context, (projectId: null)),
              ),
              for (final project in projects)
                ListTile(
                  key: ValueKey('task-bulk-project-${project.id}'),
                  title: Text(project.name),
                  onTap: () => Navigator.pop(context, (projectId: project.id)),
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
              Text(
                context.l10n.taskChangeDate,
                style: Theme.of(context).textTheme.titleLarge,
              ),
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
      foregroundColor: Theme.of(context).colorScheme.onPrimary,
      elevation: 2,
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
    required this.title,
    required this.onProjectAction,
    required this.onSearch,
    required this.onSelect,
    required this.searching,
    required this.selecting,
  });

  final bool searching, selecting;
  final VoidCallback? onSearch, onSelect;
  final int openCount;
  final int completedCount;
  final String title;
  final VoidCallback onProjectAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  title.isEmpty || title == defaultTaskTitle
                      ? context.t('光阴之外，宇宙之中', 'Beyond time · in stars')
                      : title,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: context.fg,
                    fontFamily: 'LumenSerif',
                    fontFamilyFallback: const [
                      'Noto Serif CJK SC',
                      'Noto Serif SC',
                      'Source Han Serif SC',
                      'SimSun',
                      'serif',
                    ],
                    fontSize: 31,
                    height: 1.12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.65,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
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
                    Icon(
                      selecting ? Icons.close_rounded : Icons.checklist_rounded,
                      size: 19,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        selecting
                            ? context.l10n.copyd94a8eaf28
                            : context.l10n.taskBulkAction,
                      ),
                    ),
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
      const SizedBox(height: 4),
      Text(
        context.l10n.message446ea1de(
          openCount.toString(),
          completedCount.toString(),
        ),
        style: TextStyle(color: context.muted, fontSize: 12),
      ),
    ],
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
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.wb_sunny_outlined, size: 17, color: context.accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  context.t('今日一览', 'Today at a glance'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                context.t('今日目标', 'Daily goal'),
                style: TextStyle(color: context.muted, fontSize: 10),
              ),
              const SizedBox(width: 5),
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
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: context.accent.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation(context.accent),
            ),
          ),
          const SizedBox(height: 10),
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
      const SizedBox(height: 3),
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.muted, fontSize: 10),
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
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      borderRadius: 18,
      opacity: 1,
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
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: selected ? context.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                    border: isToday && !selected
                        ? Border.all(
                            color: context.accent.withValues(alpha: 0.45),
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
                          color: selected
                              ? Theme.of(context).colorScheme.onPrimary
                                    .withValues(alpha: 0.72)
                              : context.muted,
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
                          color: selected
                              ? Theme.of(context).colorScheme.onPrimary
                              : context.fg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isToday
                              ? (selected
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : context.accent)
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
            label: Text(
              context.t(option.$2, option.$3),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      value: value,
      onChanged: onChanged,
      selectedForegroundColor: context.fg,
      foregroundColor: context.muted,
      indicatorColor: Theme.of(context).colorScheme.surface,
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
    height: 38,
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
    backgroundColor: context.fg.withValues(alpha: 0.035),
    selectedColor: context.accent.withValues(alpha: 0.13),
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
                selecting ? Icons.checklist_rounded : Icons.swipe_rounded,
                size: 15,
                color: context.muted.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  selecting
                      ? context.l10n.taskSelectionHint
                      : (searching || bucket == TaskBucket.completed)
                      ? context.l10n.taskBrowseHint
                      : context.l10n.taskReorderHint,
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
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) {
    final due = task.dueAt;
    final isOverdue =
        due != null && due.isBefore(DateTime.now()) && !task.isCompleted;
    final priorityColor = _priorityColor(task.priority, context);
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
            backgroundColor: context.muted,
            foregroundColor: Theme.of(context).colorScheme.surface,
            icon: Icons.edit_rounded,
            label: context.l10n.copyed035142dc,
            borderRadius: BorderRadius.circular(18),
          ),
          SlidableAction(
            onPressed: isChanging ? null : (_) => onDelete(),
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
            icon: Icons.delete_outline_rounded,
            label: context.l10n.copy6cba6a2c08,
            borderRadius: BorderRadius.circular(18),
          ),
        ],
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        borderRadius: 18,
        opacity: 1,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: isChanging ? null : onEdit,
            onLongPress: isChanging ? null : onLongPress,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                (12 + (depth.clamp(0, 3) * 12)).toDouble(),
                10,
                12,
                10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GestureDetector(
                    key: ValueKey('task-toggle-${task.id}'),
                    onTap: isChanging ? null : onCircleTap,
                    child: Semantics(
                      button: true,
                      enabled: !isChanging,
                      checked: selectionMode ? selected : task.isCompleted,
                      label: selectionMode
                          ? context.l10n.taskSelectTask(task.title)
                          : (selectionMode ? selected : task.isCompleted)
                          ? context.l10n.copy7cfc7a384d
                          : context.l10n.copyfd4448459f,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: (selectionMode ? selected : task.isCompleted)
                              ? context.accent
                              : Colors.transparent,
                          border: Border.all(
                            color: (selectionMode ? selected : task.isCompleted)
                                ? context.accent
                                : context.muted.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                        ),
                        child: (selectionMode ? selected : task.isCompleted)
                            ? Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Theme.of(context).colorScheme.onPrimary,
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
                                    ? Theme.of(context).colorScheme.error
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
                            if (nextRuleDate != null)
                              _MetaLabel(
                                icon: Icons.event_repeat_rounded,
                                label: context.l10n.taskNextRuleDate(
                                  DateFormat.MMMd(
                                    Localizations.localeOf(context)
                                        .languageCode,
                                  ).format(nextRuleDate!),
                                ),
                                color: context.muted,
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
                  if (!selectionMode) ...[
                    const SizedBox(width: 5),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: context.l10n.copy04cbb1900b,
                          child: IconButton(
                            onPressed: isChanging || selectionMode
                                ? null
                                : onStart,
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
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PopupMenuButton<String>(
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
                                      const Icon(
                                        Icons.subdirectory_arrow_right_rounded,
                                        size: 18,
                                      ),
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
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(context.l10n.copy6cba6a2c08),
                                    ],
                                  ),
                                ),
                              ],
                              icon: Icon(
                                Icons.more_horiz_rounded,
                                size: 19,
                                color: context.muted.withValues(alpha: 0.78),
                              ),
                              padding: EdgeInsets.zero,
                              style: IconButton.styleFrom(
                                foregroundColor: context.muted,
                                minimumSize: const Size(48, 48),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                            dragHandle,
                          ],
                        ),
                      ],
                    ),
                  ],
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
      Flexible(
        child: Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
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
      context.haptics.selectionClick();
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
      TaskPriority.low => Color.lerp(context.muted, context.accent, .62)!,
      TaskPriority.medium => context.accent,
      TaskPriority.high => Theme.of(context).colorScheme.error,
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
