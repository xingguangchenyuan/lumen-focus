import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';

class CompletionRepository extends FocusRepository {
  CompletionRepository(super.database);

  final completions = <({String id, bool completed})>[];
  Completer<void>? beforeCompletion;
  final deletions = <List<String>>[];
  Completer<void>? beforeDeletion;
  bool failDeletion = false;
  Future<void> Function(FocusProject)? beforeSaveProject;

  @override
  Future<void> saveProject(FocusProject project) async {
    await beforeSaveProject?.call(project);
    await super.saveProject(project);
  }

  @override
  Future<void> deleteTasks(List<String> ids) async {
    deletions.add(List.of(ids));
    final gate = beforeDeletion;
    beforeDeletion = null;
    if (gate != null) await gate.future;
    if (failDeletion) throw StateError('Simulated task deletion failure');
    await super.deleteTasks(ids);
  }

  @override
  Future<void> setTaskCompleted(
    String id,
    bool completed, {
    DateTime? now,
  }) async {
    completions.add((id: id, completed: completed));
    final gate = beforeCompletion;
    beforeCompletion = null;
    if (gate != null) await gate.future;
    await super.setTaskCompleted(id, completed, now: now);
  }
}

class TaskAuditHarness {
  TaskAuditHarness(this.container, this.database, this.repository);

  final ProviderContainer container;
  final FocusDatabase database;
  final CompletionRepository repository;

  Future<List<FocusTask>> tasks(WidgetTester tester) async =>
      (await tester.runAsync(() => repository.watchTasks().first))!;

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.runAsync(() async {
      container.dispose();
      await database.close().timeout(const Duration(seconds: 5));
    });
  }
}

Future<void> pumpTasks(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<TaskAuditHarness> openTasks(
  WidgetTester tester,
  List<FocusTask> tasks, {
  List<FocusProject> projects = const [],
  FocusSession? session,
  FocusSchedule? schedule,
  String locale = 'en',
}) async {
  final database = FocusDatabase(NativeDatabase.memory());
  final repository = CompletionRepository(database);
  await tester.runAsync(() async {
    for (final project in projects) {
      await repository.saveProject(project);
    }
    await repository.saveTasks(tasks);
    if (session != null) await repository.saveSession(session);
    if (schedule != null) await repository.saveSchedule(schedule);
  });
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(database),
      repositoryProvider.overrideWithValue(repository),
    ],
  );
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('zh')],
        theme: ThemeData(colorSchemeSeed: const Color(0xffb8bef7)),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const TasksPage(),
      ),
    ),
  );
  await pumpTasks(tester);
  return TaskAuditHarness(container, database, repository);
}

DateTime get currentCivilDay {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

FocusTask dailyTask(String id) => FocusTask(
  id: id,
  title: 'Daily chapter',
  createdAt: currentCivilDay,
  dueAt: currentCivilDay,
  recurrence: 'daily',
);

Future<void> tapUndo(WidgetTester tester) async {
  final undo = find.widgetWithText(SnackBarAction, 'Undo');
  expect(undo, findsOneWidget);
  await tester.tap(undo);
  await pumpTasks(tester);
}

Future<void> confirmCompletion(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('task-complete-confirm')));
  await tester.pump();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('zh');
  });

  testWidgets(
    'confirmed circle completion and snackbar undo use one lifecycle',
    (tester) async {
      final harness = await openTasks(tester, [dailyTask('today')]);
      try {
        final gate = Completer<void>();
        harness.repository.beforeCompletion = gate;
        final checkbox = find.byKey(const ValueKey('task-toggle-today'));
        await tester.tap(checkbox);
        // A second physical tap is caught by the modal barrier, not the row.
        await tester.tapAt(tester.getCenter(checkbox));
        expect(harness.repository.completions, isEmpty);
        await confirmCompletion(tester);
        expect(harness.repository.completions, [
          (id: 'today', completed: true),
        ]);
        gate.complete();
        await pumpTasks(tester);
        final completed = await harness.tasks(tester);
        expect(completed, hasLength(2));
        expect(
          completed.singleWhere((task) => task.id == 'today').isCompleted,
          isTrue,
        );
        final next = completed.singleWhere((task) => task.id != 'today');
        expect(
          next.reminderAt,
          isNull,
          reason: 'No UI path may create a midnight reminder.',
        );
        expect(next.generatedFromTaskId, 'today');
        expect(
          find.text('Daily chapter'),
          findsNothing,
          reason: 'Tomorrow is not another item in today\'s recurrence bucket.',
        );

        await tapUndo(tester);
        final restored = await harness.tasks(tester);
        expect(restored, hasLength(1));
        expect(restored.single.id, 'today');
        expect(restored.single.isCompleted, isFalse);
        expect(harness.repository.completions, [
          (id: 'today', completed: true),
          (id: 'today', completed: false),
        ]);
        expect(find.text('Daily chapter'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('task-toggle-today')));
        await confirmCompletion(tester);
        await pumpTasks(tester);
        final again = await harness.tasks(tester);
        expect(again, hasLength(2));
        expect(again.where((task) => !task.isCompleted), hasLength(1));
        expect(again.every((task) => task.reminderAt == null), isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'cancel and dismiss circle confirmation leave the task unchanged',
    (tester) async {
      final harness = await openTasks(tester, [dailyTask('cancel')]);
      try {
        final circle = find.byKey(const ValueKey('task-toggle-cancel'));
        await tester.tap(circle);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.textContaining('not be deleted'), findsOneWidget);
        expect(find.textContaining('Daily chapter'), findsNWidgets(2));
        expect(harness.repository.completions, isEmpty);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await pumpTasks(tester);
        expect((await harness.tasks(tester)).single.isCompleted, isFalse);
        await tester.tap(circle);
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(5, 5));
        await pumpTasks(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(harness.repository.completions, isEmpty);
        expect((await harness.tasks(tester)).single.isCompleted, isFalse);
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets('confirmed task remains in Done and can be reopened', (
    tester,
  ) async {
    final harness = await openTasks(tester, [dailyTask('reopen')]);
    try {
      await tester.tap(find.byKey(const ValueKey('task-toggle-reopen')));
      await confirmCompletion(tester);
      await pumpTasks(tester);
      await tester.tap(find.text('Done').first);
      await pumpTasks(tester);
      expect(find.text('Daily chapter'), findsOneWidget);
      // Action snackbars persist in this Flutter version. They must expose a
      // dismiss control so the archive row remains reachable without Undo.
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).showCloseIcon,
        isTrue,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('task-toggle-reopen')));
      await pumpTasks(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect((await harness.tasks(tester)).single.isCompleted, isFalse);
      expect(harness.repository.completions, [
        (id: 'reopen', completed: true),
        (id: 'reopen', completed: false),
      ]);
      expect(tester.takeException(), isNull);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets(
    'long task details stay clear of actions on a narrow screen at 1.3x',
    (tester) async {
      const project = FocusProject(id: 'study', name: '高等数学与线性代数期末复习计划');
      final task = dailyTask('narrow').copyWith(
        title: List.filled(10, '阅读并整理本章学习笔记').join(),
        projectId: project.id,
        priority: TaskPriority.high,
        reminderAt: currentCivilDay.add(const Duration(hours: 9)),
        note: '整理易错题',
        completedPomodoros: 12,
        estimatedPomodoros: 24,
      );
      final harness = await openTasks(
        tester,
        [task],
        projects: [project],
        locale: 'zh',
      );
      try {
        tester.view.physicalSize = const Size(320, 640);
        await pumpTasks(tester);
        final card = find.byKey(const ValueKey('slide-narrow'));
        await tester.ensureVisible(card);
        await pumpTasks(tester);
        Finder withinCard(Finder finder) =>
            find.descendant(of: card, matching: finder);
        final title = withinCard(find.text(task.title));
        final due = withinCard(
          find.text(DateFormat.MMMd('zh').format(task.dueAt!)),
        );
        final projectName = withinCard(find.text(project.name));
        final recurrence = withinCard(find.text('每天'));
        final start = withinCard(find.byTooltip('开始此任务的专注'));
        final more = find.byKey(const ValueKey('task-more-narrow'));
        final handle = withinCard(find.byType(ReorderableDragStartListener));

        expect(tester.widget<Text>(title).maxLines, 2);
        expect(tester.getRect(title).bottom, lessThan(tester.getRect(due).top));
        expect(
          tester.getRect(projectName).bottom,
          lessThan(tester.getRect(recurrence).top),
        );
        expect(withinCard(find.textContaining('下次')), findsOneWidget);
        expect(
          withinCard(find.byIcon(Icons.notifications_none_rounded)),
          findsOneWidget,
        );
        expect(withinCard(find.byIcon(Icons.notes_rounded)), findsOneWidget);
        expect(withinCard(find.text('12/24')), findsOneWidget);
        expect(
          tester.getRect(card).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(FloatingActionButton)).top),
        );
        for (final action in [start, more, handle]) {
          expect(action.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(action).left,
            greaterThan(tester.getRect(title).right),
          );
        }
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'Chinese completion confirmation fits a long title at large text',
    (tester) async {
      final task = dailyTask('long-title')
          .copyWith(title: List.filled(12, '阅读并整理本章学习笔记').join());
      final harness = await openTasks(tester, [task], locale: 'zh');
      try {
        await tester.tap(find.byKey(const ValueKey('task-toggle-long-title')));
        await tester.pumpAndSettle();
        expect(find.text('完成这项任务？'), findsOneWidget);
        expect(find.textContaining('不会被删除'), findsOneWidget);
        expect(find.text('确认完成'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(harness.repository.completions, isEmpty);
        await tester.tap(find.text('取消'));
        await pumpTasks(tester);
        expect((await harness.tasks(tester)).single.isCompleted, isFalse);
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'R2 swipe completion and undo reuse an edited generated instance',
    (tester) async {
      final harness = await openTasks(tester, [dailyTask('swipe')]);
      try {
        final card = find.byKey(const ValueKey('slide-swipe'));
        await tester.drag(card, const Offset(240, 0));
        await pumpTasks(tester);
        final complete = find.descendant(
          of: card,
          matching: find.widgetWithText(SlidableAction, 'Done'),
        );
        expect(complete, findsOneWidget);
        await tester.tap(complete);
        await pumpTasks(tester);
        final next = (await harness.tasks(tester))
            .singleWhere((task) => task.id != 'swipe');
        await tester.runAsync(
          () => harness.repository.saveTask(
            next.copyWith(title: 'Edited next instance'),
          ),
        );
        await pumpTasks(tester);
        await tapUndo(tester);
        final undone = await harness.tasks(tester);
        expect(undone, hasLength(2));
        expect(
          undone.singleWhere((task) => task.id == next.id).title,
          'Edited next instance',
        );
        expect(
          undone.singleWhere((task) => task.id == 'swipe').isCompleted,
          isFalse,
        );
        await tester.tap(find.byKey(const ValueKey('task-toggle-swipe')));
        await confirmCompletion(tester);
        await pumpTasks(tester);
        final repeated = await harness.tasks(tester);
        expect(repeated, hasLength(2));
        expect(repeated.singleWhere((task) => !task.isCompleted).id, next.id);
        expect(harness.repository.completions, [
          (id: 'swipe', completed: true),
          (id: 'swipe', completed: false),
          (id: 'swipe', completed: true),
        ]);
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'R1 deep project descendants delete and undo atomically, retaining history',
    (tester) async {
      final day = currentCivilDay;
      FocusTask node(
        String id,
        String? parent,
        int order, {
        String? project,
        DateTime? due,
      }) => FocusTask(
        id: id,
        title: id,
        parentId: parent,
        projectId: project,
        dueAt: due ?? day,
        sortOrder: order,
        createdAt: day,
      );
      final original = [
        node('Deep', 'Grandchild', 1),
        node('Orphan', 'deleted-history', 2),
        node('Grandchild', 'Child', 3),
        node(
          'Future',
          'Deep',
          4,
          due: DateTime(day.year, day.month, day.day + 1),
        ),
        node('Child', 'Root', 5),
        node('Root', null, 6, project: 'study'),
      ];
      final harness = await openTasks(
        tester,
        original,
        projects: const [FocusProject(id: 'study', name: 'Study')],
        session: FocusSession(
          id: 'history',
          taskId: 'Grandchild',
          phase: TimerPhase.focus,
          startedAt: day,
          endedAt: day.add(const Duration(minutes: 1)),
          plannedSeconds: 60,
          actualSeconds: 60,
        ),
        schedule: FocusSchedule(
          id: 'plan',
          hour: 9,
          minute: 0,
          weekdays: [day.weekday],
          taskId: 'Future',
        ),
      );
      try {
        await tester.tap(find.widgetWithText(ChoiceChip, 'Study'));
        await pumpTasks(tester);
        expect(find.text('Orphan'), findsNothing);
        expect(find.text('Future'), findsNothing);
        expect(find.text('Root'), findsOneWidget);
        final scrollable = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Deep'),
          180,
          scrollable: scrollable,
        );
        await pumpTasks(tester);
        expect(find.text('Deep'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Root'),
          -180,
          scrollable: scrollable,
        );
        await pumpTasks(tester);
        final rootCard = find.byKey(const ValueKey('slide-Root'));
        await tester.drag(rootCard, const Offset(-240, 0));
        await pumpTasks(tester);
        final delete = find.descendant(
          of: rootCard,
          matching: find.widgetWithText(SlidableAction, 'Delete'),
        );
        await tester.tap(delete);
        await pumpTasks(tester);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.textContaining('descendant tasks (4)'), findsOneWidget);
        expect(harness.repository.deletions, isEmpty);
        expect(await harness.tasks(tester), hasLength(original.length));
        await tester.tap(find.byKey(const ValueKey('task-delete-confirm')));
        await pumpTasks(tester);
        expect((await harness.tasks(tester)).map((task) => task.id), [
          'Orphan',
        ]);
        final history = (await tester.runAsync(
          () => harness.repository.watchSessions().first,
        ))!;
        final plans = (await tester.runAsync(
          () => harness.repository.watchSchedules().first,
        ))!;
        expect(history.single.taskId, 'Grandchild');
        expect(plans.single.taskId, 'Future');
        await tapUndo(tester);
        final restored = await harness.tasks(tester);
        expect(
          restored.map((task) => task.id).toSet(),
          original.map((task) => task.id).toSet(),
        );
        expect(
          {for (final task in restored) task.id: task.parentId},
          {for (final task in original) task.id: task.parentId},
        );
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );
}
