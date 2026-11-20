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
