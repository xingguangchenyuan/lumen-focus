import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';

/// A civil-calendar rule owned by Android, independently of materialized task
/// rows and the lifetime of the Flutter engine.
@immutable
class RecurringReminderRule {
  const RecurringReminderRule({
    required this.seriesId,
    required this.recurrence,
    required this.startDate,
    required this.hour,
    required this.minute,
    required this.excludedDates,
    required this.title,
    required this.body,
  });

  final String seriesId, recurrence, startDate, title, body;
  final int hour, minute;
  final Set<String> excludedDates;

  Map<String, Object> toJson() => {
    'seriesId': seriesId,
    'recurrence': recurrence,
    'startDate': startDate,
    'hour': hour,
    'minute': minute,
    'excludedDates': excludedDates.toList()..sort(),
    'title': title,
    'body': body,
  };
}

/// Projects the most recent definition of each series. Completed and deleted
/// civil occurrences suppress only their own date; they do not turn off the rule.
List<RecurringReminderRule> buildRecurringReminderRules({
  required List<FocusTask> tasks,
  List<FocusTask> recurringTemplates = const [],
  Map<String, Set<String>> excludedOccurrences = const {},
  Set<String> disabledSeries = const {},
  required String body,
}) {
  final latest = <String, FocusTask>{};
  final excluded = <String, Set<String>>{
    for (final entry in excludedOccurrences.entries)
      entry.key: {...entry.value},
  };
  for (final task in tasks) {
    final seriesId =
        task.seriesId ?? (task.recurrence.trim().isEmpty ? null : task.id);
    if (seriesId == null) continue;
    final key =
        task.occurrenceKey ??
        civilReminderDate(task.dueAt ?? task.reminderAt ?? task.createdAt);
    if (task.isCompleted) {
      excluded.putIfAbsent(seriesId, () => <String>{}).add(key);
    }
    final previous = latest[seriesId];
    // A real materialized row wins a tie against a retained deletion template.
    if (previous == null ||
        _definitionDate(task).compareTo(_definitionDate(previous)) >= 0) {
      latest[seriesId] = task;
    }
  }
  // A durable series definition is authoritative, even when an older row or
  // an already generated future occurrence still carries the previous rule.
  for (final template in recurringTemplates) {
    final seriesId = template.seriesId ?? template.id;
    latest[seriesId] = template;
  }
  final result = <RecurringReminderRule>[];
  for (final entry in latest.entries) {
    final task = entry.value;
    final reminder = task.reminderAt;
    if (disabledSeries.contains(entry.key) ||
        task.recurrence.trim().isEmpty ||
        reminder == null) {
      continue;
    }
    final definitionDate = _definitionDate(task);
    final reminderDate = civilReminderDate(reminder);
    result.add(
      RecurringReminderRule(
        seriesId: entry.key,
        recurrence: task.recurrence.trim().toLowerCase(),
        startDate: definitionDate.compareTo(reminderDate) > 0
            ? definitionDate
            : reminderDate,
        hour: reminder.hour,
        minute: reminder.minute,
        excludedDates: excluded[entry.key] ?? const {},
        title: task.title,
        body: body,
      ),
    );
  }
  result.sort((a, b) => a.seriesId.compareTo(b.seriesId));
  return result;
}

String _definitionDate(FocusTask task) =>
    task.occurrenceKey ??
    civilReminderDate(task.dueAt ?? task.reminderAt ?? task.createdAt);

String civilReminderDate(DateTime value) {
  final date = value.toLocal();
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

abstract interface class RecurringReminderPlatform {
  bool get supported;

  /// Replaces the entire durable desired set. Removed rules must be cancelled;
  /// an empty set also cancels rules from a previous application process.
  Future<void> sync({
    required List<RecurringReminderRule> rules,
    required bool enabled,
  });
}

class AndroidRecurringReminderPlatform implements RecurringReminderPlatform {
  const AndroidRecurringReminderPlatform();

  static const channel = MethodChannel('app.lumenfocus/recurring_reminders');

  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> sync({
    required List<RecurringReminderRule> rules,
    required bool enabled,
  }) async {
    if (!supported) return;
    await channel.invokeMethod<void>('sync', {
      'rules': rules.map((rule) => rule.toJson()).toList(),
      'enabled': enabled,
    });
  }
}
