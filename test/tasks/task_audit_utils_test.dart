import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/features/tasks/task_utils.dart';

void main() {
  final today = DateTime(2026, 11, 19);
  final tomorrow = DateTime(2026, 11, 20);

  FocusTask task(
    String id, {
    String? parentId,
    String? projectId,
    DateTime? dueAt,
    String recurrence = '',
    String? seriesId,
    String? occurrenceKey,
    String? generatedFromTaskId,
    bool completed = false,
    int order = 0,
  }) => FocusTask(
    id: id,
    title: id,
    createdAt: today,
    parentId: parentId,
    projectId: projectId,
    dueAt: dueAt,
    recurrence: recurrence,
    seriesId: seriesId,
    occurrenceKey: occurrenceKey,
    generatedFromTaskId: generatedFromTaskId,
    isCompleted: completed,
    sortOrder: order,
  );

  List<String> ids(Iterable<FocusTask> tasks) =>
      tasks.map((task) => task.id).toList();

  group('R2 occurrence date filtering', () {
    test('daily next instance appears only on its own due date', () {
      final next = task(
        'next',
        dueAt: tomorrow,
        recurrence: 'daily',
        seriesId: 'series',
        occurrenceKey: '2026-11-20',
        generatedFromTaskId: 'previous',
      );
      expect(filterTasks([next], TaskBucket.today, today, now: today), isEmpty);
      expect(ids(filterTasks([next], TaskBucket.today, tomorrow, now: today)), [
        'next',
      ]);
      expect(
        filterTasks(
          [next],
          TaskBucket.today,
          DateTime(2026, 11, 21),
          now: today,
        ),
        isEmpty,
      );
    });

    test('v1 dated recurring originals also respect their explicit date', () {
      final original = task('legacy', dueAt: tomorrow, recurrence: 'daily');
      expect(
        filterTasks([original], TaskBucket.today, today, now: today),
        isEmpty,
      );
      expect(
        ids(filterTasks([original], TaskBucket.today, tomorrow, now: today)),
        ['legacy'],
      );
    });

    test('civil occurrence key is a date fallback, not another template', () {
      final next = task(
        'keyed',
        recurrence: 'daily',
        seriesId: 'series',
        occurrenceKey: '2026-11-20',
        generatedFromTaskId: 'previous',
      );
      expect(filterTasks([next], TaskBucket.today, today, now: today), isEmpty);
      expect(ids(filterTasks([next], TaskBucket.today, tomorrow, now: today)), [
        'keyed',
      ]);
      expect(ids(filterTasks([next], TaskBucket.planned, today)), ['keyed']);
    });

    test('nonrecurring due dates are exact; overdue remains in Planned', () {
      final past = task('past', dueAt: DateTime(2026, 11, 18));
      final current = task('current', dueAt: DateTime(2026, 11, 19, 14));
      final future = task('future', dueAt: tomorrow);
      final all = [past, current, future];
      expect(ids(filterTasks(all, TaskBucket.today, today, now: today)), [
        'current',
      ]);
      expect(ids(filterTasks(all, TaskBucket.planned, today, now: today)), [
        'past',
        'current',
        'future',
      ]);
      expect(
        ids(
          filterTasks(
            all,
            TaskBucket.today,
            DateTime(2026, 11, 18),
            now: today,
          ),
        ),
        ['past'],
      );
    });

    test('undated inbox and legacy rule templates preserve v1 behavior', () {
      final inbox = task('inbox');
      final dailyOriginal = task('legacy', recurrence: 'daily');
      expect(ids(filterTasks([inbox], TaskBucket.today, today, now: today)), [
        'inbox',
      ]);
      expect(filterTasks([inbox], TaskBucket.planned, today), isEmpty);
      expect(
        filterTasks([inbox], TaskBucket.today, tomorrow, now: today),
        isEmpty,
      );
      expect(
        ids(
          filterTasks([dailyOriginal], TaskBucket.today, tomorrow, now: today),
        ),
        ['legacy'],
      );
    });

    test('completed instances are excluded from Today and Planned', () {
      final done = task(
        'done',
        dueAt: today,
        recurrence: 'daily',
        completed: true,
      );
      expect(filterTasks([done], TaskBucket.today, today), isEmpty);
      expect(filterTasks([done], TaskBucket.planned, today), isEmpty);
      expect(ids(filterTasks([done], TaskBucket.completed, tomorrow)), [
        'done',
      ]);
    });
  });

  group('R1 arbitrary task hierarchy', () {
    test('inheritance and preorder do not depend on input topology', () {
      final root = task('root', projectId: 'study', order: 4);
      final child = task('child', parentId: 'root', order: 3);
      final grandchild = task('grandchild', parentId: 'child', order: 2);
      final leaf = task('leaf', parentId: 'grandchild', order: 1);
      final tree = TaskHierarchy([leaf, grandchild, root, child]);
      expect(tree.projectIdOf(leaf), 'study');
      expect(tree.depthOf(leaf), 3);
      expect(tree.parentOf(leaf), same(grandchild));
      expect(
        ids(tree.orderVisible(sortForDisplay([leaf, grandchild, root, child]))),
        ['root', 'child', 'grandchild', 'leaf'],
      );
    });

    test('an explicit descendant project overrides inherited assignment', () {
      final root = task('root', projectId: 'study');
      final child = task('child', parentId: 'root', projectId: 'work');
      final leaf = task('leaf', parentId: 'child');
      final tree = TaskHierarchy([leaf, child, root]);
      expect(tree.projectIdOf(root), 'study');
      expect(tree.projectIdOf(child), 'work');
      expect(tree.projectIdOf(leaf), 'work');
    });

    test(
      'subtree deletion selects every descendant and no unrelated orphan',
      () {
        final root = task('root');
        final child = task('child', parentId: root.id);
        final grandchild = task('grandchild', parentId: child.id);
        final leaf = task('leaf', parentId: grandchild.id);
        final orphan = task(
          'orphan',
          parentId: 'deleted-history',
          projectId: 'past',
        );
        final tree = TaskHierarchy([leaf, orphan, grandchild, child, root]);
        expect(ids(tree.subtreeOf(root.id)), [
          'root',
          'child',
          'grandchild',
          'leaf',
        ]);
        expect(tree.parentOf(orphan), isNull);
        expect(tree.depthOf(orphan), 0);
        expect(tree.projectIdOf(orphan), 'past');
        expect(ids(tree.orderVisible([orphan])), ['orphan']);
        expect(
          tree.subtreeOf('deleted-history'),
          isEmpty,
          reason:
              'A missing historical parent is not a selected task to delete.',
        );
      },
    );

    test('filtered-out ancestors do not hide visible deeper descendants', () {
      final root = task('root');
      final middle = task('middle', parentId: 'root');
      final leaf = task('leaf', parentId: 'middle');
      final tree = TaskHierarchy([leaf, root, middle]);
      expect(ids(tree.orderVisible([leaf, root])), ['root', 'leaf']);
      expect(ids(tree.orderVisible([leaf])), ['leaf']);
      expect(tree.depthOf(leaf), 2);
    });

    test('raw cycles and self references are finite and emitted once', () {
      final a = task('a', parentId: 'c');
      final b = task('b', parentId: 'a');
      final c = task('c', parentId: 'b');
      final self = task('self', parentId: 'self');
      final tree = TaskHierarchy([a, b, c, self]);
      expect(ids(tree.ancestorsOf(a)), ['c', 'b']);
      expect(ids(tree.subtreeOf('a')), ['a', 'b', 'c']);
      expect(tree.depthOf(self), 0);
      expect(tree.projectIdOf(a), isNull);
      final visible = ids(tree.orderVisible([a, b, c, self]));
      expect(visible.toSet(), {'a', 'b', 'c', 'self'});
      expect(visible, hasLength(4));
      expect(ids(tree.subtreeOf('self')), ['self']);
    });

    test(
      'deep trees use bounded iterative traversals rather than recursion',
      () {
        final all = List.generate(
          1800,
          (index) =>
              task('$index', parentId: index == 0 ? null : '${index - 1}'),
        );
        final tree = TaskHierarchy(all.reversed);
        expect(tree.depthOf(all.last), 1799);
        expect(tree.subtreeOf('0'), hasLength(1800));
        expect(ids(tree.orderVisible([all.last, all.first])), ['0', '1799']);
      },
    );
  });
}
