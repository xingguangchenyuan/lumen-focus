import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/repository.dart';

void main() {
  late FocusDatabase database;
  late FocusRepository repository;
  final now = DateTime(2026, 11, 19, 12);

  FocusTask task(String id) => FocusTask(id: id, title: id, createdAt: now);
  FocusSession session(String id, {String? taskId}) => FocusSession(
    id: id,
    taskId: taskId,
    phase: TimerPhase.focus,
    startedAt: now,
    endedAt: now.add(const Duration(minutes: 25)),
    plannedSeconds: 1500,
    actualSeconds: 1500,
  );

  setUp(() {
    database = FocusDatabase(NativeDatabase.memory());
    repository = FocusRepository(database);
  });
  tearDown(() => database.close());

  test(
    'replaying a completion in parallel inserts and counts it once',
    () async {
      final original = task('task');
      await repository.saveTask(original);
      final finished = session('timer-session', taskId: original.id);
      await Future.wait([
        repository.completeSession(finished),
        repository.completeSession(finished),
      ]);
      await repository.saveTask(
        original.copyWith(title: 'Updated'),
      ); // opened before completion
      final targets = await repository.watchTasks().first;
      final records = await repository.watchSessions().first;
      expect(targets.single.completedPomodoros, 1);
      expect(records.single.id, finished.id);
      expect(records.single.countedForTask, isTrue);
    },
  );

  test(
    'editing and undoing a timer record preserve its contribution',
    () async {
      await repository.saveTasks([task('a'), task('b')]);
      await repository.completeSession(session('running', taskId: 'a'));
      final original = (await repository.watchSessions().first).single;
      await repository.saveSession(
        original.copyWith(taskId: 'b', note: 'After the pause', rating: 4),
      );
      final updated = (await repository.watchSessions().first).single;
      expect(updated.note, 'After the pause');
      expect(
        (await repository.watchTasks().first).map(
          (row) => row.completedPomodoros,
        ),
        [0, 1],
      );
      await repository.deleteSession(updated.id);
      expect(
        (await repository.watchTasks().first).map(
          (row) => row.completedPomodoros,
        ),
        [0, 0],
      );
      await repository.restoreSession(updated);
      expect(
        (await repository.watchTasks().first).map(
          (row) => row.completedPomodoros,
        ),
        [0, 1],
      );
    },
  );

  test(
    'rejects duplicate records before replacement and preserves all data',
    () async {
      await repository.saveTask(task('stays'));
      final backup = await repository.exportSnapshot();
      final invalid = {
        ...backup,
        'tasks': [task('duplicate').toJson(), task('duplicate').toJson()],
      };
      expect(() => repository.replaceSnapshot(invalid), throwsFormatException);
      expect((await repository.watchTasks().first).single.id, 'stays');
      await repository.clearAll();
      await repository.replaceSnapshot(backup);
      expect((await repository.watchTasks().first).single.id, 'stays');
    },
  );

  test(
    'reorder keeps hidden task slots and ignores deleted selections',
    () async {
      await repository.saveTasks([
        task('red').copyWith(sortOrder: 0),
        task('hidden').copyWith(sortOrder: 1),
        task('blue').copyWith(sortOrder: 2),
      ]);
      await repository.reorderTasks(['blue', 'deleted', 'red']);
      expect((await repository.watchTasks().first).map((row) => row.id), [
        'blue',
        'hidden',
        'red',
      ]);
    },
  );
}
