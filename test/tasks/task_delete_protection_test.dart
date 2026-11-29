import 'dart:async';

import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/data/models.dart';

import 'task_audit_interactions_test.dart' as fixture;

FocusTask task(String id, {String? parent, String? title}) => FocusTask(
  id: id,
  title: title ?? id,
  parentId: parent,
  createdAt: fixture.currentCivilDay,
);

Future<void> requestDelete(
  WidgetTester tester,
  String id, {
  String label = 'Delete',
}) async {
  final card = find.byKey(ValueKey('slide-$id'));
  await tester.ensureVisible(card);
  await tester.drag(card, const Offset(-240, 0));
  await fixture.pumpTasks(tester);
  await tester.tap(
    find.descendant(
      of: card,
      matching: find.widgetWithText(SlidableAction, label),
    ),
  );
  await fixture.pumpTasks(tester);
}

Future<void> confirmDelete(WidgetTester tester) async {
  expect(find.byType(AlertDialog), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('task-delete-confirm')));
  await fixture.pumpTasks(tester);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('zh');
  });

  testWidgets('cancel and dismiss never delete the task', (tester) async {
    final harness = await fixture.openTasks(tester, [task('Keep me')]);
    try {
      for (final method in ['cancel', 'outside', 'back']) {
        await requestDelete(tester, 'Keep me');
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Delete task?'), findsOneWidget);
        expect(find.textContaining('“Keep me”'), findsOneWidget);
        expect(harness.repository.deletions, isEmpty);
        expect(await harness.tasks(tester), hasLength(1));
        switch (method) {
          case 'cancel':
            await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
          case 'outside':
            await tester.tapAt(const Offset(5, 5));
          case 'back':
            await tester.binding.handlePopRoute();
        }
        await fixture.pumpTasks(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(harness.repository.deletions, isEmpty);
        expect(await harness.tasks(tester), hasLength(1));
        expect(find.byType(SnackBar), findsNothing);
      }
      expect(tester.takeException(), isNull);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets(
    'confirmed deletion runs once and Undo restores exact task data',
    (tester) async {
      final original = task('Read').copyWith(
        note: 'Keep this note',
        dueAt: fixture.currentCivilDay,
        reminderAt: fixture.currentCivilDay.add(const Duration(hours: 12)),
      );
      final harness = await fixture.openTasks(tester, [original]);
      final gate = Completer<void>();
      try {
        await requestDelete(tester, 'Read');
        expect(find.textContaining('not marking it complete'), findsOneWidget);
        harness.repository.beforeDeletion = gate;
        final button = tester.widget<FilledButton>(
          find.byKey(const ValueKey('task-delete-confirm')),
        );
        button.onPressed!();
        button.onPressed!();
        await fixture.pumpTasks(tester);
        expect(harness.repository.deletions, [
          ['Read'],
        ]);
        expect(await harness.tasks(tester), hasLength(1));
        gate.complete();
        await fixture.pumpTasks(tester);
        expect(await harness.tasks(tester), isEmpty);
        expect(harness.repository.completions, isEmpty);
        await fixture.tapUndo(tester);
        expect(
          (await harness.tasks(tester)).single.toJson(),
          original.toJson(),
        );
        expect(tester.takeException(), isNull);
      } finally {
        if (!gate.isCompleted) gate.complete();
        await harness.close(tester);
      }
    },
  );

  testWidgets('completed task deletion also requires confirmation', (
    tester,
  ) async {
    final original = task('Done item')
        .copyWith(isCompleted: true, completedAt: fixture.currentCivilDay);
    final harness = await fixture.openTasks(tester, [original]);
    try {
      await tester.tap(find.text('Done').first);
      await fixture.pumpTasks(tester);
      await requestDelete(tester, 'Done item');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(harness.repository.deletions, isEmpty);
      await confirmDelete(tester);
      expect(await harness.tasks(tester), isEmpty);
      await fixture.tapUndo(tester);
      expect((await harness.tasks(tester)).single.isCompleted, isTrue);
    } finally {
      await harness.close(tester);
    }
  });

  for (final change in ['new descendant', 'edited task']) {
    testWidgets('$change while confirming aborts without deleting newer data', (
      tester,
    ) async {
      final original = task('Root');
      final harness = await fixture.openTasks(tester, [original]);
      try {
        await requestDelete(tester, 'Root');
        final changed = change == 'new descendant'
            ? task('New child', parent: 'Root')
            : original.copyWith(note: 'Newer note');
        await tester.runAsync(() => harness.repository.saveTask(changed));
        await fixture.pumpTasks(tester);
        await confirmDelete(tester);
        expect(harness.repository.deletions, isEmpty);
        final tasks = await harness.tasks(tester);
        expect(tasks, hasLength(change == 'new descendant' ? 2 : 1));
        expect(
          find.text('Tasks changed. Please review and confirm deletion again.'),
          findsOneWidget,
        );
        await requestDelete(tester, 'Root');
        if (change == 'new descendant') {
          expect(find.textContaining('descendant tasks (1)'), findsOneWidget);
        }
        await confirmDelete(tester);
        expect(await harness.tasks(tester), isEmpty);
        await fixture.tapUndo(tester);
        final restored = await harness.tasks(tester);
        expect(
          restored.singleWhere((item) => item.id == changed.id).toJson(),
          changed.toJson(),
        );
      } finally {
        await harness.close(tester);
      }
    });
  }

  testWidgets(
    'task removed while confirming is not deleted again or recreated',
    (tester) async {
      final harness = await fixture.openTasks(tester, [task('Gone')]);
      try {
        await requestDelete(tester, 'Gone');
        await tester.runAsync(() => harness.repository.deleteTask('Gone'));
        await fixture.pumpTasks(tester);
        await confirmDelete(tester);
        expect(harness.repository.deletions, [
          ['Gone'],
        ]);
        expect(await harness.tasks(tester), isEmpty);
        expect(find.byType(SnackBarAction), findsNothing);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'failed deletion keeps data and permits a newly confirmed retry',
    (tester) async {
      final harness = await fixture.openTasks(tester, [task('Retry')]);
      try {
        harness.repository.failDeletion = true;
        await requestDelete(tester, 'Retry');
        await confirmDelete(tester);
        expect(await harness.tasks(tester), hasLength(1));
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.byType(SnackBarAction), findsNothing);
        harness.repository.failDeletion = false;
        await requestDelete(tester, 'Retry');
        expect(harness.repository.deletions, hasLength(1));
        await confirmDelete(tester);
        expect(harness.repository.deletions, hasLength(2));
        expect(await harness.tasks(tester), isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'recurring deletion explains occurrence scope and Undo clears exclusion',
    (tester) async {
      final original = fixture.dailyTask('daily');
      final harness = await fixture.openTasks(tester, [original]);
      try {
        await requestDelete(tester, 'daily');
        expect(
          find.textContaining('does not disable the repeat rule'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await fixture.pumpTasks(tester);
        expect(harness.repository.deletions, isEmpty);
        await requestDelete(tester, 'daily');
        await confirmDelete(tester);
        expect(await harness.tasks(tester), isEmpty);
        final deletedState = (await tester.runAsync(
          () => harness.repository.readPlanState(),
        ))!;
        expect(deletedState.recurringSeries.single.enabled, isTrue);
        expect(deletedState.recurrenceExceptions, hasLength(1));
        await fixture.tapUndo(tester);
        final restoredState = (await tester.runAsync(
          () => harness.repository.readPlanState(),
        ))!;
        expect(restoredState.tasks, hasLength(1));
        expect(restoredState.recurrenceExceptions, isEmpty);
        expect(restoredState.recurringSeries.single.enabled, isTrue);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'Chinese search deletion shows hidden descendant count with long title at 1.3x',
    (tester) async {
      final title = List.filled(12, '需要仔细确认的任务').join();
      final root = task('root', title: title);
      final hidden = task('hidden', parent: 'root').copyWith(
        dueAt: fixture.currentCivilDay.add(const Duration(days: 1)),
        recurrence: 'daily',
      );
      final harness = await fixture.openTasks(tester, [
        root,
        hidden,
      ], locale: 'zh');
      try {
        await tester.tap(find.byKey(const ValueKey('task-search-toggle')));
        await fixture.pumpTasks(tester);
        await tester.enterText(
          find.byKey(const ValueKey('task-search-field')),
          '需要仔细',
        );
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await fixture.pumpTasks(tester);
        expect(find.byKey(const ValueKey('slide-hidden')), findsNothing);
        await requestDelete(tester, 'root', label: '删除');
        expect(find.text('删除任务？'), findsOneWidget);
        expect(find.textContaining('全部 1 个下级任务'), findsOneWidget);
        expect(find.textContaining('不会停用重复规则'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('task-delete-confirm')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(harness.repository.deletions, isEmpty);
        await confirmDelete(tester);
        expect(await harness.tasks(tester), isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );
}
