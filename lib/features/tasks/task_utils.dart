import 'package:flutter/foundation.dart';

import '../../data/models.dart';
import '../../data/recurrence.dart';

export '../../data/recurrence.dart' show TaskRecurrence;
export 'task_hierarchy.dart' show TaskHierarchy;

/// The three views exposed by the task segmented control.
enum TaskBucket { today, planned, completed }

bool isSameDay(DateTime? left, DateTime right) {
  if (left == null) return false;
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

List<FocusTask> filterTasks(
  Iterable<FocusTask> source,
  TaskBucket bucket,
  DateTime day, {
  DateTime? now,
}) {
  final tasks = source.toList(growable: false);
  final currentDay = now ?? DateTime.now();
  return switch (bucket) {
    TaskBucket.completed => tasks.where((task) => task.isCompleted).toList(),
    TaskBucket.planned =>
      tasks
          .where(
            (task) =>
                !task.isCompleted &&
                (task.dueAt != null ||
                    task.occurrenceKey != null ||
                    task.recurrence.trim().isNotEmpty),
          )
          .toList(),
    TaskBucket.today => tasks.where((task) {
      if (task.isCompleted) return false;
      // A recurrence describes the series. A dated instance belongs only to
      // its own civil day, even when the series also matches another day.
      if (task.dueAt != null) return isSameDay(task.dueAt, day);
      final occurrence = _occurrenceDay(task.occurrenceKey);
      if (occurrence != null) return isSameDay(occurrence, day);
      // Keep legacy v1 undated recurring originals useful without interpreting
      // generated instance metadata as another repeating template.
      if (task.seriesId == null &&
          task.generatedFromTaskId == null &&
          task.recurrence.trim().isNotEmpty) {
        return TaskRecurrence.occursOn(task.recurrence, day);
      }
      return isSameDay(day, currentDay);
    }).toList(),
  };
}

DateTime? _occurrenceDay(String? key) {
  if (key == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) {
    return null;
  }
  final parsed = DateTime.tryParse(key);
  if (parsed == null ||
      parsed.year.toString().padLeft(4, '0') != key.substring(0, 4) ||
      parsed.month.toString().padLeft(2, '0') != key.substring(5, 7) ||
      parsed.day.toString().padLeft(2, '0') != key.substring(8, 10)) {
    return null;
  }
  return parsed;
}

List<FocusTask> sortForDisplay(Iterable<FocusTask> tasks) {
  final sorted = tasks.toList()
    ..sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      final order = a.sortOrder.compareTo(b.sortOrder);
      if (order != 0) return order;
      final priority = b.priority.index.compareTo(a.priority.index);
      if (priority != 0) return priority;
      final aDue = a.dueAt ?? DateTime(9999);
      final bDue = b.dueAt ?? DateTime(9999);
      return aDue.compareTo(bDue);
    });
  return sorted;
}

String recurrenceLabel(String recurrence, String Function(String, String) t) {
  final value = recurrence.trim().toLowerCase();
  if (value == TaskRecurrence.daily) return t('每天', 'Daily');
  if (value == TaskRecurrence.weekdays) return t('工作日', 'Weekdays');
  if (value.startsWith(TaskRecurrence.weeklyPrefix)) return t('每周', 'Weekly');
  if (value.startsWith(TaskRecurrence.monthlyPrefix)) return t('自定义', 'Custom');
  return t('不重复', 'Does not repeat');
}

@visibleForTesting
String describeTaskRecurrence(String value) => value;

/// Whitespace-separated terms all match the title or note, independent of case.
bool taskMatchesSearch(FocusTask task, String query) {
  final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
  final text = '${task.title}\n${task.note}'.toLowerCase();
  return terms.every(text.contains);
}

String taskCompletionMonth(FocusTask task) {
  final at = task.completedAt?.toLocal();
  return at == null
      ? 'unknown'
      : '${at.year}-${at.month.toString().padLeft(2, '0')}';
}

List<FocusTask> sortCompletedTasks(Iterable<FocusTask> tasks) =>
    tasks.toList()..sort((a, b) {
      final left = a.completedAt, right = b.completedAt;
      if (left == null && right != null) return 1;
      if (right == null && left != null) return -1;
      final date = left == null ? 0 : right!.compareTo(left);
      return date == 0 ? a.id.compareTo(b.id) : date;
    });

/// This is the next *rule date*, not a promise that a notification is enabled.
DateTime? nextTaskRuleDate(
  FocusTask task,
  DateTime now, {
  RecurringSeries? series,
}) {
  if (series != null && !series.enabled) return null;
  final recurrence = series?.template.recurrence ?? task.recurrence;
  if (recurrence.trim().isEmpty) return null;
  var base = DateTime(now.year, now.month, now.day);
  for (final candidate in [
    task.dueAt,
    DateTime.tryParse(task.occurrenceKey ?? ''),
  ]) {
    if (candidate != null) {
      final day = DateTime(candidate.year, candidate.month, candidate.day);
      if (day.isAfter(base)) base = day;
    }
  }
  var next = TaskRecurrence.nextOccurrence(
    recurrence,
    DateTime(base.year, base.month, base.day + 1),
  );
  final excluded = series?.excludedDates.toSet() ?? const <String>{};
  for (var attempt = 0; next != null && attempt < 370; attempt++) {
    final key =
        '${next.year}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
    if (!excluded.contains(key)) return next;
    next = TaskRecurrence.nextOccurrence(
      recurrence,
      DateTime(next.year, next.month, next.day + 1),
    );
  }
  return null;
}
