/// Human-readable recurrence grammar shared by task UI and reminder scheduling.
///
/// Values are intentionally inspectable in backups: `daily`, `weekdays`,
/// `weekly:1,3,5` (ISO weekday numbers), or `custom:1,15` (days of month).
class TaskRecurrence {
  const TaskRecurrence._();

  static const none = '';
  static const daily = 'daily';
  static const weekdays = 'weekdays';
  static const weeklyPrefix = 'weekly:';
  static const monthlyPrefix = 'custom:';

  static String weekly(Iterable<int> days) {
    final normalized =
        days
            .where((day) => day >= DateTime.monday && day <= DateTime.sunday)
            .toSet()
            .toList()
          ..sort();
    return normalized.isEmpty ? none : '$weeklyPrefix${normalized.join(',')}';
  }

  static String monthly(Iterable<int> days) {
    final normalized =
        days.where((day) => day >= 1 && day <= 31).toSet().toList()..sort();
    return normalized.isEmpty ? none : '$monthlyPrefix${normalized.join(',')}';
  }

  static bool occursOn(String recurrence, DateTime date) {
    final value = recurrence.trim().toLowerCase();
    if (value.isEmpty) return false;
    if (value == daily) return true;
    if (value == weekdays) return date.weekday <= DateTime.friday;
    if (value.startsWith(weeklyPrefix)) {
      return _parse(value.substring(weeklyPrefix.length))
          .contains(date.weekday);
    }
    if (value.startsWith(monthlyPrefix)) {
      return _parse(value.substring(monthlyPrefix.length)).contains(date.day);
    }
    // Future-compatible fallback for comma-separated ISO weekdays.
    return _parse(value).contains(date.weekday);
  }

  static DateTime? nextOccurrence(String recurrence, DateTime from) {
    if (recurrence.trim().isEmpty) return null;
    final start = DateTime(from.year, from.month, from.day);
    for (var offset = 0; offset < 370; offset++) {
      final candidate = DateTime(start.year, start.month, start.day + offset);
      if (occursOn(recurrence, candidate)) return candidate;
    }
    return null;
  }

  static Set<int> _parse(String value) =>
      value.split(',').map(int.tryParse).whereType<int>().toSet();
}
