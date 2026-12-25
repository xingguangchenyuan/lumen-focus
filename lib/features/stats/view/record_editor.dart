import 'package:cupertino_ui/cupertino_ui.dart';
// table_calendar 3.x still builds the SDK's legacy Material ink controls.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../providers/stats_calculations.dart';

String clockLabel(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

String durationLabel(BuildContext context, int seconds) {
  if (seconds > 0 && seconds < 60) return context.t('$seconds 秒', '$seconds s');
  final minutes = (seconds / 60).floor();
  if (minutes < 60) return context.l10n.messagea2451258((minutes).toString());
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0
      ? context.l10n.messagee44fbca4((hours).toString())
      : context.l10n.message4bd64055((hours).toString(), (rest).toString());
}

Future<void> showRecordEditor(
  BuildContext context, {
  FocusSession? session,
  DateTime? initialDate,
}) => showGlassSheet<void>(
  context,
  builder: (_) => RecordEditor(session: session, initialDate: initialDate),
);

Future<TimeOfDay?> pickFocusTime(BuildContext context, TimeOfDay initial) =>
    showGlassSheet<TimeOfDay>(
      context,
      builder: (sheetContext) {
        var selected = initial;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LumenSheetHeader(title: sheetContext.l10n.copy2638457f97),
              SizedBox(
                height: 200,
                child: CupertinoTheme(
                  data: CupertinoThemeData(
                    brightness: Theme.of(context).brightness,
                  ),
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: DateTime(
                      2026,
                      1,
                      1,
                      initial.hour,
                      initial.minute,
                    ),
                    onDateTimeChanged: (date) =>
                        selected = TimeOfDay.fromDateTime(date),
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, selected),
                  child: Text(context.l10n.copyd258904abf),
                ),
              ),
            ],
          ),
        );
      },
    );

class RecordEditor extends ConsumerStatefulWidget {
  const RecordEditor({super.key, this.session, this.initialDate});
  final FocusSession? session;
  final DateTime? initialDate;

  @override
  ConsumerState<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends ConsumerState<RecordEditor>
    with LumenSaveState<RecordEditor> {
  late DateTime _date;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late final TextEditingController _note;
  late final TextEditingController _minutes;
  String? _taskId;
  int? _rating;
  bool _completed = true;
  bool _calendarOpen = false;
  late final String _newId = newId();
  bool _timeChanged = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.session;
    final end = existing?.endedAt ?? DateTime.now();
    final start =
        existing?.startedAt ?? end.subtract(const Duration(minutes: 25));
    _date = dayStart(widget.initialDate ?? start);
    _start = TimeOfDay.fromDateTime(start);
    _end = TimeOfDay.fromDateTime(end);
    _note = TextEditingController(text: existing?.note ?? '');
    _minutes = TextEditingController(
      text: ((existing?.actualSeconds ?? 1500) / 60)
          .toStringAsFixed(3)
          .replaceAll(RegExp(r'\.?0+$'), ''),
    );
    _taskId = existing?.taskId;
    _rating = existing?.rating;
    _completed = existing?.completed ?? true;
  }

  @override
  void dispose() {
    _note.dispose();
    _minutes.dispose();
    super.dispose();
  }

  DateTime get _startedAt {
    final original = widget.session;
    if (!_timeChanged && original != null) {
      final start = original.startedAt;
      return DateTime(
        _date.year,
        _date.month,
        _date.day,
        start.hour,
        start.minute,
        start.second,
        start.millisecond,
        start.microsecond,
      );
    }
    return DateTime(
      _date.year,
      _date.month,
      _date.day,
      _start.hour,
      _start.minute,
    );
  }

  DateTime get _endedAt {
    final original = widget.session;
    if (!_timeChanged && original != null) {
      return _startedAt.add(original.endedAt.difference(original.startedAt));
    }
    var end = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _end.hour,
      _end.minute,
    );
    if (end.isBefore(_startedAt)) {
      end = DateTime(
        _date.year,
        _date.month,
        _date.day + 1,
        _end.hour,
        _end.minute,
      );
    }
    return end;
  }

  Future<void> _changeTime(bool start) async {
    final result = await pickFocusTime(context, start ? _start : _end);
    if (result == null || !mounted) return;
    setState(() {
      _timeChanged = true;
      if (start) {
        _start = result;
      } else {
        _end = result;
      }
      _minutes.text = (_endedAt.difference(_startedAt).inMinutes).toString();
      _error = null;
    });
  }

  Future<void> _save(List<FocusTask> tasks) async {
    final actualMinutes = double.tryParse(_minutes.text.trim());
    final actualSeconds =
        actualMinutes == null || !actualMinutes.isFinite || actualMinutes > 1440
        ? 0
        : (actualMinutes * 60).round();
    if (actualSeconds < 1 || !_endedAt.isAfter(_startedAt)) {
      setState(() => _error = context.l10n.copy9422756344);
      return;
    }
    if (actualSeconds > _endedAt.difference(_startedAt).inSeconds) {
      setState(() => _error = context.l10n.copyf184dc45da);
      return;
    }
    if (_endedAt.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
      setState(() => _error = context.l10n.copy84df688dbc);
      return;
    }
    _error = null;
    await saveAndClose(() async {
      final selected = tasks.where((task) => task.id == _taskId).firstOrNull;
      final original = widget.session;
      final timingChanged =
          original == null ||
          _startedAt != original.startedAt ||
          _endedAt != original.endedAt ||
          actualSeconds != original.actualSeconds;
      // Explicit manual times describe continuous focus beginning at the selected
      // start. Any unfilled tail remains outside the focus interval. Note-only
      // edits retain original microsecond segments (or null legacy uncertainty).
      final intervals = timingChanged
          ? <FocusInterval>[
              FocusInterval(
                startedAt: _startedAt,
                endedAt: _startedAt.add(Duration(seconds: actualSeconds)),
              ),
            ]
          : original.intervals;
      final record = original == null
          ? FocusSession(
              id: _newId,
              phase: TimerPhase.focus,
              startedAt: _startedAt,
              endedAt: _endedAt,
              plannedSeconds: actualSeconds,
              actualSeconds: actualSeconds,
              taskId: _taskId,
              taskTitle: selected?.title,
              projectId: selected?.projectId,
              completed: _completed,
              note: _note.text.trim(),
              rating: _rating,
              intervals: intervals,
            )
          : original.copyWith(
              startedAt: _startedAt,
              endedAt: _endedAt,
              actualSeconds: actualSeconds,
              taskId: _taskId,
              taskTitle:
                  selected?.title ??
                  (_taskId == original.taskId ? original.taskTitle : null),
              projectId: selected != null
                  ? selected.projectId
                  : (_taskId == original.taskId ? original.projectId : null),
              completed: _completed,
              note: _note.text.trim(),
              rating: _rating,
              intervals: intervals,
            );
      await ref.read(repositoryProvider).saveSession(record);
    }, errorMessage: context.l10n.copy873de788bb);
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).asData?.value ?? <FocusTask>[];
    final validTask = tasks.any((task) => task.id == _taskId) ? _taskId : null;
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
              widget.session == null ? '补记一次专注' : '编辑专注记录',
              widget.session == null
                  ? 'Add a focus record'
                  : 'Edit focus record',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.copy705005f2d5,
            style: TextStyle(color: context.muted),
          ),
          const SizedBox(height: 22),
          GlassCard(
            onTap: saving
                ? null
                : () => setState(() => _calendarOpen = !_calendarOpen),
            child: Row(
              children: [
                Icon(Icons.calendar_month_rounded, color: context.accentText),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${_date.year}.${_date.month.toString().padLeft(2, '0')}.${_date.day.toString().padLeft(2, '0')}',
                  ),
                ),
                Icon(_calendarOpen ? Icons.expand_less : Icons.expand_more),
              ],
            ),
          ),
          if (_calendarOpen)
            // table_calendar has not migrated its legacy Material subtree.
            // ignore: deprecated_member_use
            MaterialUiCompatibilityBridge(
              child: legacy.Material(
                type: legacy.MaterialType.transparency,
                child: TableCalendar<void>(
                  locale: context.chinese ? 'zh_CN' : 'en_US',
                  firstDay: DateTime(2000),
                  lastDay: dayStart(DateTime.now()),
                  focusedDay: _date.isAfter(DateTime.now())
                      ? DateTime.now()
                      : _date,
                  selectedDayPredicate: (day) => sameDay(day, _date),
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  availableCalendarFormats: const {CalendarFormat.month: ''},
                  headerStyle: HeaderStyle(
                    formatButtonVisible: false,
                    titleCentered: true,
                    titleTextStyle: TextStyle(color: context.fg, fontSize: 15),
                    leftChevronIcon: Icon(
                      Icons.chevron_left_rounded,
                      color: context.fg,
                    ),
                    rightChevronIcon: Icon(
                      Icons.chevron_right_rounded,
                      color: context.fg,
                    ),
                  ),
                  daysOfWeekHeight: 28,
                  daysOfWeekStyle: DaysOfWeekStyle(
                    dowTextFormatter:
                        MediaQuery.textScalerOf(context).scale(12) > 16
                        ? (day, _) =>
                              MaterialLocalizations.of(context)
                                  .narrowWeekdays[day.weekday % 7]
                        : null,
                    weekdayStyle: TextStyle(color: context.muted, fontSize: 12),
                    weekendStyle: TextStyle(color: context.muted, fontSize: 12),
                  ),
                  calendarStyle: CalendarStyle(
                    cellMargin: const EdgeInsets.all(3),
                    selectedDecoration: BoxDecoration(
                      color: context.accent,
                      shape: BoxShape.circle,
                    ),
                    todayTextStyle: TextStyle(
                      color: context.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                    todayDecoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    selectedTextStyle: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                    defaultTextStyle: TextStyle(color: context.fg),
                    weekendTextStyle: TextStyle(color: context.muted),
                    outsideTextStyle: TextStyle(color: context.muted),
                    disabledTextStyle: TextStyle(
                      color: context.muted,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  onDaySelected: saving
                      ? null
                      : (day, _) => setState(() {
                          _date = dayStart(day);
                          _calendarOpen = false;
                        }),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _timeCard(
                  context.l10n.copy4371da783e,
                  _start,
                  () => _changeTime(true),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.arrow_right_alt_rounded),
              ),
              Expanded(
                child: _timeCard(
                  context.l10n.copy6d5eacb5a4,
                  _end,
                  () => _changeTime(false),
                ),
              ),
            ],
          ),
          if (!sameDay(_startedAt, _endedAt))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.l10n.copy053ac992d8,
                style: TextStyle(color: context.accentText),
              ),
            ),
          const SizedBox(height: 18),
          TextField(
            controller: _minutes,
            enabled: !saving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: InputDecoration(
              labelText: context.l10n.copyb9e60916cf,
              helperMaxLines: 3,
              helperText: context.t(
                '新增或改时间/时长将从开始时间连续补记；仅改备注保留原时段。',
                'Time edits create continuous focus from the start. Note edits keep recorded intervals.',
              ),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: validTask ?? '',
            isExpanded: true,
            decoration: InputDecoration(labelText: context.l10n.copyea28351f9d),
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
            onChanged: saving
                ? null
                : (value) =>
                      setState(() => _taskId = value == '' ? null : value),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            enabled: !saving,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: context.l10n.copyb1eff7f06e,
              hintText: context.l10n.copy422046635c,
            ),
          ),
          Row(
            children: [
              Expanded(child: Text(context.l10n.copy9a62c6f9c2)),
              ...List.generate(
                5,
                (index) => IconButton(
                  tooltip: context.l10n.message73557fc5((index + 1).toString()),
                  onPressed: saving
                      ? null
                      : () => setState(
                          () =>
                              _rating = _rating == index + 1 ? null : index + 1,
                        ),
                  icon: Icon(
                    index < (_rating ?? 0)
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: saving ? context.muted : context.accentText,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 42,
                    minHeight: 48,
                  ),
                ),
              ),
            ],
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _completed,
            title: Text(context.l10n.copy9e4fa82b3d),
            onChanged: saving
                ? null
                : (value) => setState(() => _completed = value),
          ),
          if ((_error ?? saveError) case final error?)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(error, style: TextStyle(color: context.danger)),
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: LumenSaveButton(
              saving: saving,
              onPressed: () => _save(tasks),
              label: context.l10n.copy72b4dcfce6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeCard(
    String label,
    TimeOfDay value,
    VoidCallback onTap,
  ) => GlassCard(
    onTap: saving ? null : onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: context.muted, fontSize: 12)),
        const SizedBox(height: 6),
        Text(
          '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    ),
  );
}
