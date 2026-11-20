import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/tasks/task_utils.dart';

void main() {
  final anchor = DateTime(2026, 11, 19); // Thursday.

  group('TaskRecurrence', () {
    test('supports daily and weekdays', () {
      expect(TaskRecurrence.occursOn(TaskRecurrence.daily, anchor), isTrue);
      expect(TaskRecurrence.occursOn(TaskRecurrence.weekdays, anchor), isTrue);
      expect(
        TaskRecurrence.occursOn(
          TaskRecurrence.weekdays,
          DateTime(2026, 11, 22),
        ),
        isFalse,
      );
    });

    test('keeps weekly custom days in a stable format', () {
      expect(TaskRecurrence.weekly([5, 1, 5, 2]), 'weekly:1,2,5');
      expect(TaskRecurrence.occursOn('weekly:1,2,5', anchor), isFalse);
      expect(TaskRecurrence.occursOn('weekly:1,2,4', anchor), isTrue);
    });

    test('finds the next occurrence without mutating history', () {
      final next = TaskRecurrence.nextOccurrence(
        'weekly:1,4',
        anchor.add(const Duration(days: 1)),
      );
      expect(next, DateTime(2026, 11, 23));
      expect(TaskRecurrence.nextOccurrence('', anchor), isNull);
    });
  });

  group('filterTasks', () {
    final task = FocusTask(
      id: 'a',
      title: 'Due today',
      dueAt: DateTime(2026, 11, 19, 14),
      createdAt: anchor,
    );
    final planned = FocusTask(
      id: 'b',
      title: 'Recurring',
      recurrence: 'daily',
      createdAt: anchor,
    );
    final completed = FocusTask(
      id: 'c',
      title: 'Done',
      isCompleted: true,
      completedAt: anchor,
      createdAt: anchor,
    );

    test('keeps unscheduled tasks in the current-day inbox', () {
      final unscheduled = FocusTask(
        id: 'inbox',
        title: 'Unscheduled',
        createdAt: DateTime.now(),
      );
      expect(filterTasks([unscheduled], TaskBucket.today, DateTime.now()), [
        unscheduled,
      ]);
      expect(
        filterTasks(
          [unscheduled],
          TaskBucket.today,
          DateTime.now().add(const Duration(days: 1)),
        ),
        isEmpty,
      );
    });

    test('partitions today, planned and completed', () {
      expect(
        filterTasks(
          [task, planned, completed],
          TaskBucket.today,
          anchor,
        ).map((t) => t.id),
        containsAll(<String>['a', 'b']),
      );
      expect(
        filterTasks(
          [task, planned, completed],
          TaskBucket.planned,
          anchor,
        ).map((t) => t.id),
        containsAll(<String>['a', 'b']),
      );
      expect(
        filterTasks(
          [task, planned, completed],
          TaskBucket.completed,
          anchor,
        ).map((t) => t.id),
        ['c'],
      );
    });
  });
}
