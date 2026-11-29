import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../stats/view/record_editor.dart';

Future<void> showGoalEditor(BuildContext context, {FocusGoal? goal}) =>
    showGlassSheet<void>(context, builder: (_) => _GoalEditor(goal: goal));
Future<void> showScheduleEditor(
  BuildContext context, {
  FocusSchedule? schedule,
}) => showGlassSheet<void>(
  context,
  builder: (_) => _ScheduleEditor(schedule: schedule),
);

class _GoalEditor extends ConsumerStatefulWidget {
  const _GoalEditor({this.goal});
  final FocusGoal? goal;
  @override
  ConsumerState<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<_GoalEditor> {
  late GoalKind _kind;
  late final TextEditingController _target;
  String? _projectId;
  bool _enabled = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _kind = widget.goal?.kind ?? GoalKind.dailyPomodoros;
    _target = TextEditingController(text: '${widget.goal?.target ?? 8}');
    _projectId = widget.goal?.projectId;
    _enabled = widget.goal?.enabled ?? true;
  }

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final target = int.tryParse(_target.text);
    if (target == null ||
        target <= 0 ||
        target > (_kind == GoalKind.dailyPomodoros ? 100 : 10080)) {
      setState(() => _error = context.l10n.copy7bf433ccff);
      return;
    }
    if (_kind == GoalKind.projectMinutes && _projectId == null) {
      setState(() => _error = context.l10n.copyd82c9400d0);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .saveGoal(
            FocusGoal(
              id: widget.goal?.id ?? newId(),
              kind: _kind,
              target: target,
              projectId: _kind == GoalKind.projectMinutes ? _projectId : null,
              enabled: _enabled,
            ),
          );
      if (mounted) {
        context.haptics.mediumImpact();
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copyf683661b87);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(projectsProvider).asData?.value ?? <FocusProject>[];
    final projectExists = projects.any((project) => project.id == _projectId);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.t(
              widget.goal == null ? '设一个小目标' : '编辑目标',
              widget.goal == null ? 'Set a small goal' : 'Edit goal',
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.copy73d1505ab3,
            style: TextStyle(color: context.muted, height: 1.5),
          ),
          const SizedBox(height: 24),
          DropdownButtonFormField<GoalKind>(
            initialValue: _kind,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.l10n.copy5620083895),
            items: [
              DropdownMenuItem(
                value: GoalKind.dailyPomodoros,
                child: Text(context.l10n.copy983da1874c),
              ),
              DropdownMenuItem(
                value: GoalKind.dailyMinutes,
                child: Text(context.l10n.copy3564d3dd46),
              ),
              DropdownMenuItem(
                value: GoalKind.weeklyMinutes,
                child: Text(context.l10n.copy87be5e1325),
              ),
              DropdownMenuItem(
                value: GoalKind.projectMinutes,
                child: Text(context.l10n.copy7a1f325345),
              ),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _kind = value;
                if (widget.goal == null) {
                  _target.text = value == GoalKind.dailyPomodoros
                      ? '8'
                      : value == GoalKind.dailyMinutes
                      ? '120'
                      : '300';
                }
                _error = null;
              });
            },
          ),
          const SizedBox(height: 20),
          if (_kind == GoalKind.projectMinutes) ...[
            DropdownButtonFormField<String>(
              initialValue: projectExists ? _projectId : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.l10n.copyf9a7c7e952,
              ),
              items: projects
                  .map(
                    (project) => DropdownMenuItem(
                      value: project.id,
                      child: Text(
                        project.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _projectId = value),
            ),
            if (projects.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.l10n.copy49059a3fa2,
                  style: TextStyle(color: context.muted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 20),
          ],
          TextField(
            controller: _target,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: context.l10n.copy353baceb03,
              suffixText: _kind == GoalKind.dailyPomodoros
                  ? context.l10n.copyc71285163b
                  : context.l10n.copy5062d0dde2,
            ),
          ),
          if (_kind != GoalKind.dailyPomodoros) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [60, 120, 300]
                  .map(
                    (minutes) => ActionChip(
                      label: Text(context.l10n.messagea2451258((minutes).toString())),
                      onPressed: () =>
                          setState(() => _target.text = '$minutes'),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.copy7b3b996d11),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(
                context.t(
                  _saving ? '正在保存…' : '保存目标',
                  _saving ? 'Saving…' : 'Save goal',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleEditor extends ConsumerStatefulWidget {
  const _ScheduleEditor({this.schedule});
  final FocusSchedule? schedule;
  @override
  ConsumerState<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends ConsumerState<_ScheduleEditor> {
  late TimeOfDay _time;
  late Set<int> _weekdays;
  String? _taskId;
  bool _enabled = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final schedule = widget.schedule;
    _time = TimeOfDay(hour: schedule?.hour ?? 9, minute: schedule?.minute ?? 0);
    _weekdays = (schedule?.weekdays ?? [1, 2, 3, 4, 5, 6, 7]).toSet();
    _taskId = schedule?.taskId;
    _enabled = schedule?.enabled ?? true;
  }

  Future<void> _save() async {
    if (_enabled && _weekdays.isEmpty) {
      setState(() => _error = context.l10n.copy6cdb720e47);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .saveSchedule(
            FocusSchedule(
              id: widget.schedule?.id ?? newId(),
              hour: _time.hour,
              minute: _time.minute,
              weekdays: _weekdays.toList()..sort(),
              taskId: _taskId,
              enabled: _enabled,
            ),
          );
      if (mounted) {
        context.haptics.mediumImpact();
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy8e1c2e4dea);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).asData?.value ?? <FocusTask>[];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.t(
              widget.schedule == null ? '给专注留个时间' : '编辑定时计划',
              widget.schedule == null
                  ? 'Make time for focus'
                  : 'Edit focus schedule',
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.copy98946fe29b,
            style: TextStyle(color: context.muted, height: 1.5),
          ),
          const SizedBox(height: 22),
          GlassCard(
            onTap: () async {
              final selected = await pickFocusTime(context, _time);
              if (selected != null && mounted) setState(() => _time = selected);
            },
            child: Row(
              children: [
                Icon(Icons.alarm_rounded, color: context.accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                    style: Theme.of(context).textTheme.displaySmall
                        ?.copyWith(fontWeight: FontWeight.w300),
                  ),
                ),
                const Icon(Icons.unfold_more_rounded),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            context.l10n.copy260ab59a90,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: List.generate(
              7,
              (index) => FilterChip(
                label: Text(
                  context.t(
                    const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][index],
                    const [
                      'Mon',
                      'Tue',
                      'Wed',
                      'Thu',
                      'Fri',
                      'Sat',
                      'Sun',
                    ][index],
                  ),
                ),
                selected: _weekdays.contains(index + 1),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _weekdays.add(index + 1);
                  } else {
                    _weekdays.remove(index + 1);
                  }
                  _error = null;
                }),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () =>
                    setState(() => _weekdays = {1, 2, 3, 4, 5, 6, 7}),
                child: Text(context.l10n.copy06ab31f865),
              ),
              TextButton(
                onPressed: () => setState(() => _weekdays = {1, 2, 3, 4, 5}),
                child: Text(context.l10n.copyfa76475351),
              ),
              TextButton(
                onPressed: () => setState(() => _weekdays = {6, 7}),
                child: Text(context.l10n.copy63c56a21d5),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: tasks.any((task) => task.id == _taskId)
                ? _taskId
                : '',
            isExpanded: true,
            decoration: InputDecoration(labelText: context.l10n.copy1f179c3655),
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(context.l10n.copy7eb94f2df2),
              ),
              ...tasks.map(
                (task) => DropdownMenuItem(
                  value: task.id,
                  child: Text(task.title, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (value) =>
                setState(() => _taskId = value == '' ? null : value),
          ),
          const SizedBox(height: 16),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            title: Text(context.l10n.copy41d48cad57),
            onChanged: (value) => setState(() => _enabled = value),
          ),
          Text(
            context.l10n.copyc3ea0ed2a7,
            style: TextStyle(color: context.muted, fontSize: 11, height: 1.6),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.alarm_add_rounded),
              label: Text(
                context.t(
                  _saving ? '正在保存…' : '保存计划',
                  _saving ? 'Saving…' : 'Save schedule',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
