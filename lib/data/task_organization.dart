import 'models.dart';

/// Move a civil deadline and its reminder together, preserving their local
/// clock times and calendar-day offset (also across daylight-saving changes).
FocusTask taskWithDueDay(FocusTask task, DateTime? day) {
  if (day == null) {
    if (task.recurrence.trim().isNotEmpty) {
      throw const FormatException('recurring_date_required');
    }
    return task.copyWith(dueAt: null, reminderAt: null);
  }
  final due = task.dueAt;
  final anchor = due ?? task.reminderAt ?? day;
  final oldCivil = DateTime.utc(anchor.year, anchor.month, anchor.day);
  final newCivil = DateTime.utc(day.year, day.month, day.day);
  final offset = newCivil.difference(oldCivil).inDays;
  final reminder = task.reminderAt;
  return task.copyWith(
    dueAt: DateTime(
      day.year,
      day.month,
      day.day,
      due?.hour ?? 0,
      due?.minute ?? 0,
      due?.second ?? 0,
      due?.millisecond ?? 0,
      due?.microsecond ?? 0,
    ),
    reminderAt: reminder == null
        ? null
        : DateTime(
            reminder.year,
            reminder.month,
            reminder.day + offset,
            reminder.hour,
            reminder.minute,
            reminder.second,
            reminder.millisecond,
            reminder.microsecond,
          ),
  );
}
