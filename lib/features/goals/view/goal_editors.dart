import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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

abstract class _EditorState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T>
    with LumenSaveState<T> {
  late final String _newId = newId();

  void _edit([VoidCallback? change]) {
    clearSaveError();
    setState(() => change?.call());
  }

  Widget _saveButton({
    required String label,
    required VoidCallback? onPressed,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (saveError case final error?)
        Semantics(
          liveRegion: true,
          child: Text(error, style: TextStyle(color: context.danger)),
        ),
      const SizedBox(height: 16),
      LumenSaveButton(label: label, saving: saving, onPressed: onPressed),
    ],
  );
}

class _GoalEditor extends ConsumerStatefulWidget {
  const _GoalEditor({this.goal});
  final FocusGoal? goal;
  @override
  ConsumerState<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends _EditorState<_GoalEditor> {
  late GoalKind _kind;
  late final TextEditingController _target;
  String? _projectId;
  bool _enabled = true;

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

  int? get _targetValue {
    final target = int.tryParse(_target.text);
    final limit = _kind == GoalKind.dailyPomodoros ? 100 : 10080;
    if (target == null || target <= 0 || target > limit) return null;
    return target;
  }

  void _save() {
    final target = _targetValue;
    if (target == null) return;
    final goal = FocusGoal(
      id: widget.goal?.id ?? _newId,
      kind: _kind,
      target: target,
      projectId: _kind == GoalKind.projectMinutes ? _projectId : null,
      enabled: _enabled,
    );
    saveAndClose(
      () => ref.read(repositoryProvider).saveGoal(goal),
      errorMessage: context.l10n.copyf683661b87,
    );
  }

  void _selectKind(GoalKind? value) {
    if (value == null || value == _kind) return;
    _edit(() {
      _kind = value;
      if (widget.goal == null) {
        _target.text = switch (value) {
          GoalKind.dailyPomodoros => '8',
          GoalKind.dailyMinutes => '120',
          _ => '300',
        };
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final projectState = ref.watch(projectsProvider);
    final projects = projectState.value ?? const <FocusProject>[];
    final projectExists = projects.any((project) => project.id == _projectId);
    final needsProject = _kind == GoalKind.projectMinutes && !projectExists;
    final target = _targetValue;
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
          LumenSheetHeader(
            busy: saving,
            title: context.t(
              widget.goal == null ? '设一个小目标' : '编辑目标',
              widget.goal == null ? 'Set a small goal' : 'Edit goal',
            ),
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
            onChanged: saving ? null : _selectKind,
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
              onChanged: saving || projects.isEmpty
                  ? null
                  : (value) => _edit(() => _projectId = value),
            ),
            if (projectState.isLoading && projects.isEmpty)
              const LinearProgressIndicator()
            else if (projectState.hasError && projects.isEmpty)
              TextButton(
                onPressed: () => ref.invalidate(projectsProvider),
                child: Text(context.l10n.copyaacf717537),
              )
            else if (needsProject)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  projects.isEmpty
                      ? context.l10n.copy49059a3fa2
                      : context.l10n.copyd82c9400d0,
                  style: TextStyle(color: context.muted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 20),
          ],
          TextField(
            controller: _target,
            enabled: !saving,
            onChanged: (_) => _edit(),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: context.l10n.copy353baceb03,
              errorText: target == null ? context.l10n.copy7bf433ccff : null,
              errorMaxLines: 4,
              suffixText: _kind == GoalKind.dailyPomodoros
                  ? context.l10n.copyc71285163b
                  : context.l10n.copy5062d0dde2,
            ),
          ),
          if (_kind != GoalKind.dailyPomodoros) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final minutes in [60, 120, 300])
                  ChoiceChip(
                    label: Text(context.l10n.messagea2451258('$minutes')),
                    selected: target == minutes,
                    onSelected: saving
                        ? null
                        : (_) => _edit(() => _target.text = '$minutes'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.copy7b3b996d11),
            value: _enabled,
            onChanged: saving ? null : (value) => _edit(() => _enabled = value),
          ),
          _saveButton(
            label: context.t('保存目标', 'Save goal'),
            onPressed: target == null || needsProject ? null : _save,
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

class _ScheduleEditorState extends _EditorState<_ScheduleEditor> {
  late TimeOfDay _time;
  late Set<int> _weekdays;
  String? _taskId;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final schedule = widget.schedule;
    _time = TimeOfDay(hour: schedule?.hour ?? 9, minute: schedule?.minute ?? 0);
    _weekdays = (schedule?.weekdays ?? [1, 2, 3, 4, 5, 6, 7]).toSet();
    _taskId = schedule?.taskId;
    _enabled = schedule?.enabled ?? true;
  }

  bool get _needsDay => _enabled && _weekdays.isEmpty;

  void _save() {
    if (_needsDay) return;
    final schedule = FocusSchedule(
      id: widget.schedule?.id ?? _newId,
      hour: _time.hour,
      minute: _time.minute,
      weekdays: _weekdays.toList()..sort(),
      taskId: _taskId,
      enabled: _enabled,
    );
    saveAndClose(
      () => ref.read(repositoryProvider).saveSchedule(schedule),
      errorMessage: context.l10n.copy8e1c2e4dea,
    );
  }

  Future<void> _selectTime() async {
    final selected = await pickFocusTime(context, _time);
    if (selected != null && mounted) _edit(() => _time = selected);
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).asData?.value ?? <FocusTask>[];
    final presets = {
      context.l10n.copy06ab31f865: {1, 2, 3, 4, 5, 6, 7},
      context.l10n.copyfa76475351: {1, 2, 3, 4, 5},
      context.l10n.copy63c56a21d5: {6, 7},
    };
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
          LumenSheetHeader(
            busy: saving,
            title: context.t(
              widget.schedule == null ? '给专注留个时间' : '编辑定时计划',
              widget.schedule == null
                  ? 'Make time for focus'
                  : 'Edit focus schedule',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.copy98946fe29b,
            style: TextStyle(color: context.muted, height: 1.5),
          ),
          const SizedBox(height: 22),
          GlassCard(
            onTap: saving ? null : _selectTime,
            child: Row(
              children: [
                Icon(
                  Icons.alarm_rounded,
                  color: saving ? context.muted : context.accentText,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FittedBox(
                    alignment: AlignmentDirectional.centerStart,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(fontWeight: FontWeight.w300),
                    ),
                  ),
                ),
                if (!saving) const Icon(Icons.unfold_more_rounded),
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
                onSelected: saving
                    ? null
                    : (selected) => _edit(() {
                        if (selected) {
                          _weekdays.add(index + 1);
                        } else {
                          _weekdays.remove(index + 1);
                        }
                      }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final preset in presets.entries)
                ChoiceChip(
                  label: Text(preset.key),
                  selected: setEquals(_weekdays, preset.value),
                  onSelected: saving
                      ? null
                      : (_) => _edit(() => _weekdays = preset.value),
                ),
            ],
          ),
          if (_needsDay)
            Semantics(
              liveRegion: true,
              child: Text(
                context.l10n.copy6cdb720e47,
                style: TextStyle(color: context.danger),
              ),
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
            onChanged: saving || tasks.isEmpty
                ? null
                : (value) => _edit(() => _taskId = value == '' ? null : value),
          ),
          const SizedBox(height: 16),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            title: Text(context.l10n.copy41d48cad57),
            onChanged: saving ? null : (value) => _edit(() => _enabled = value),
          ),
          Text(
            context.l10n.copyc3ea0ed2a7,
            style: TextStyle(color: context.muted, fontSize: 12, height: 1.6),
          ),
          _saveButton(
            label: context.t('保存计划', 'Save schedule'),
            onPressed: _needsDay ? null : _save,
          ),
        ],
      ),
    );
  }
}
