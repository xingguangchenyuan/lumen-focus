import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/tasks/task_utils.dart';

final today = DateTime(2026, 11, 27);
FocusTask task(
  String id, {
  String? parent,
  String? project,
  DateTime? due,
  DateTime? reminder,
  String recurrence = '',
  bool completed = false,
  DateTime? completedAt,
}) => FocusTask(
  id: id,
  title: 'Task $id',
  parentId: parent,
  projectId: project,
  createdAt: today,
  dueAt: due,
  reminderAt: reminder,
  recurrence: recurrence,
  isCompleted: completed,
  completedAt: completedAt,
);

void main() {
  late FocusDatabase database;
  late FocusRepository repository;
  Future<Map<String, FocusTask>> rows() async => {
    for (final row in await repository.watchTasks().first) row.id: row,
  };
  setUp(() {
    database = FocusDatabase(NativeDatabase.memory());
    repository = FocusRepository(database);
  });
  tearDown(() => database.close());

  test('bulk move includes descendants and preserves internal hierarchy and unrelated tasks', () async {
    await repository.saveProject(FocusProject(id: 'a', name: 'A'));
    await repository.saveProject(FocusProject(id: 'b', name: 'B'));
    await repository.saveTasks([
      task('root', project: 'a'),
      task('child', parent: 'root'),
      task('grandchild', parent: 'child', project: 'a'),
      task('other', project: 'a'),
    ]);
    expect(
      await repository.organizeTasks(
        ['root', 'child'],
        moveProject: true,
        projectId: 'b',
      ),
      3,
    );
    final updated = await rows();
    expect(updated['root']!.projectId, 'b');
    expect(updated['child']!.projectId, 'b');
    expect(updated['grandchild']!.projectId, 'b');
    expect(updated['child']!.parentId, 'root');
    expect(updated['grandchild']!.parentId, 'child');
    expect(updated['other']!.projectId, 'a');
  });

  test('moving a child to no list detaches it so project inheritance cannot undo the move', () async {
    await repository.saveProject(FocusProject(id: 'a', name: 'A'));
    await repository.saveTasks([
      task('root', project: 'a'),
      task('child', parent: 'root'),
      task('leaf', parent: 'child'),
    ]);
    expect(await repository.organizeTasks(['child'], moveProject: true), 2);
    final updated = await rows();
    expect(updated['child']!.parentId, isNull);
    expect(updated['leaf']!.parentId, 'child');
    expect(TaskHierarchy(updated.values).projectIdOf(updated['leaf']!), isNull);
    expect(updated['root']!.projectId, 'a');
  });

  test(
    'moving within the same inherited list does not detach a child',
    () async {
      await repository.saveProject(FocusProject(id: 'a', name: 'A'));
      await repository.saveTasks([
        task('root', project: 'a'),
        task('child', parent: 'root'),
      ]);
      await repository.organizeTasks(
        ['child'],
        moveProject: true,
        projectId: 'a',
      );
      expect((await rows())['child']!.parentId, 'root');
    },
  );

  test(
    'same explicit child list keeps its cross-list parent relationship',
    () async {
      await repository.saveProject(FocusProject(id: 'a', name: 'A'));
      await repository.saveProject(FocusProject(id: 'b', name: 'B'));
      await repository.saveTasks([
        task('root', project: 'a'),
        task('child', parent: 'root', project: 'b'),
        task('leaf', parent: 'child'),
      ]);
      await repository.organizeTasks(
        ['child'],
        moveProject: true,
        projectId: 'b',
      );
      final updated = await rows();
      expect(updated['child']!.parentId, 'root');
      expect(updated['leaf']!.parentId, 'child');
      expect(TaskHierarchy(updated.values).projectIdOf(updated['leaf']!), 'b');
      expect(updated['root']!.projectId, 'a');
    },
  );

  test('bulk dates preserve due clock, reminder advance days, missing reminders and completion', () async {
    final due = DateTime(2026, 11, 20, 9, 30);
    await repository.saveTasks([
      task('a', due: due, reminder: DateTime(2026, 11, 19, 18, 45)),
      task('b', due: due, completed: true, completedAt: DateTime(2026, 11, 21)),
      task('child', parent: 'a', due: due),
    ]);
    expect(
      await repository.organizeTasks(
        ['a', 'b'],
        changeDate: true,
        dueDay: today,
      ),
      2,
    );
    final updated = await rows();
    expect(updated['a']!.dueAt, DateTime(2026, 11, 27, 9, 30));
    expect(updated['a']!.reminderAt, DateTime(2026, 11, 26, 18, 45));
    expect(updated['b']!.reminderAt, isNull);
    expect(updated['b']!.isCompleted, isTrue);
    expect(updated['b']!.completedAt, DateTime(2026, 11, 21));
    expect(updated['child']!.dueAt, due);
  });

  test('clearing dates is explicit and removes the selected nonrecurring reminders', () async {
    await repository.saveTask(task('a', due: today, reminder: today));
    await repository.organizeTasks(['a'], changeDate: true);
    final updated = (await rows())['a']!;
    expect(updated.dueAt, isNull);
    expect(updated.reminderAt, isNull);
  });

  test('recurring date removal fails atomically and leaves all selected rows intact', () async {
    await repository.saveTasks([
      task('a', due: today),
      task('repeat', due: today, recurrence: 'daily'),
    ]);
    await expectLater(
      repository.organizeTasks(['a', 'repeat'], changeDate: true),
      throwsFormatException,
    );
    expect((await rows())['a']!.dueAt, today);
    expect((await rows())['repeat']!.dueAt, today);
  });

  test(
    'deleted IDs are not recreated and missing project validation is atomic',
    () async {
      await repository.saveTask(task('a', due: today));
      await expectLater(
        repository.organizeTasks(
          ['a'],
          moveProject: true,
          projectId: 'missing',
        ),
        throwsStateError,
      );
      expect((await rows())['a']!.projectId, isNull);
      await repository.deleteTask('a');
      expect(
        await repository.organizeTasks(['a'], changeDate: true, dueDay: today),
        0,
      );
      expect(await rows(), isEmpty);
    },
  );

  test('organization reads fresh task fields instead of overwriting concurrent edits', () async {
    await repository.saveProject(FocusProject(id: 'a', name: 'A'));
    await repository.saveTask(task('item', due: today));
    await repository.saveTask(
      (await rows())['item']!.copyWith(
        title: 'Newer title',
        note: 'Keep this note',
        completedPomodoros: 3,
      ),
    );
    await repository.setTaskCompleted('item', true, now: today);
    await repository.organizeTasks(['item'], moveProject: true, projectId: 'a');
    final updated = (await rows())['item']!;
    expect(updated.title, 'Newer title');
    expect(updated.note, 'Keep this note');
    expect(updated.isCompleted, isTrue);
    expect(updated.completedAt, today);
  });

  test(
    'search accepts Chinese, case-insensitive titles, notes and multiple terms',
    () {
      final item = task('one').copyWith(title: '阅读 Flutter', note: '整理学习笔记');
      expect(taskMatchesSearch(item, 'flutter 笔记'), isTrue);
      expect(taskMatchesSearch(item, ' 阅读 '), isTrue);
      expect(taskMatchesSearch(item, 'flutter missing'), isFalse);
      expect(taskMatchesSearch(item, '   '), isTrue);
    },
  );

  test('completion archive uses completion dates, not creation dates, and keeps unknown dates', () {
    final items = sortCompletedTasks([
      task('unknown', completed: true),
      task('older', completed: true, completedAt: DateTime(2026, 10, 31)),
      task('newer', completed: true, completedAt: today),
    ]);
    expect(items.map((t) => t.id), ['newer', 'older', 'unknown']);
    expect(taskCompletionMonth(items.first), '2026-11');
    expect(taskCompletionMonth(items.last), 'unknown');
  });

  test(
    'next rule date skips excluded occurrences and respects a disabled series',
    () {
      final item = task('daily', due: today, recurrence: 'daily');
      final series = RecurringSeries(
        seriesId: 'daily',
        template: item,
        enabled: true,
        excludedDates: ['2026-11-28'],
      );
      expect(
        nextTaskRuleDate(item, today, series: series),
        DateTime(2026, 11, 29),
      );
      expect(
        nextTaskRuleDate(
          item,
          today,
          series: RecurringSeries(
            seriesId: 'daily',
            template: item,
            enabled: false,
          ),
        ),
        isNull,
      );
      expect(nextTaskRuleDate(task('one-off'), today), isNull);
    },
  );

  test('future-dated recurring task starts its next rule after that future occurrence', () {
    expect(
      nextTaskRuleDate(
        task('daily', due: DateTime(2026, 12, 3), recurrence: 'daily'),
        today,
      ),
      DateTime(2026, 12, 4),
    );
  });
}
