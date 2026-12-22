import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/data/models.dart';

import '../tasks/task_audit_interactions_test.dart' as fixture;

FocusTask task(
  String id,
  String title, {
  DateTime? due,
  bool completed = false,
  DateTime? completedAt,
  String? project,
  String? parent,
  String note = '',
}) => FocusTask(
  id: id,
  title: title,
  createdAt: fixture.currentCivilDay,
  dueAt: due,
  isCompleted: completed,
  completedAt: completedAt,
  projectId: project,
  parentId: parent,
  note: note,
);
Future<void> search(WidgetTester tester, String query) async {
  await tester.tap(find.byKey(const ValueKey('task-search-toggle')));
  await fixture.pumpTasks(tester);
  await tester.enterText(
    find.byKey(const ValueKey('task-search-field')),
    query,
  );
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await fixture.pumpTasks(tester);
}

void main() {
  setUpAll(() => initializeDateFormatting());

  testWidgets(
    'search finds future and completed tasks as well as notes, across date buckets',
    (tester) async {
      final day = fixture.currentCivilDay;
      final h = await fixture.openTasks(tester, [
        task(
          'future',
          'Read Needle',
          due: DateTime(day.year, day.month, day.day + 10),
        ),
        task(
          'done',
          'Archived chapter',
          completed: true,
          completedAt: day,
          note: 'NEEDLE note',
        ),
        task('other', 'Unrelated item'),
      ]);
      try {
        await search(tester, 'needle');
        expect(find.text('Read Needle'), findsOneWidget);
        expect(find.text('Archived chapter'), findsOneWidget);
        expect(find.text('Unrelated item'), findsNothing);
        expect(find.text('Search results'), findsOneWidget);
        expect(
          find.text('Swipe actions · Drag handles to reorder'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('task-search-clear')));
        await fixture.pumpTasks(tester);
        expect(find.text('Unrelated item'), findsOneWidget);
        expect(find.text('Read Needle'), findsNothing);
      } finally {
        await h.close(tester);
      }
    },
  );

  testWidgets(
    'search respects inherited project filtering and has a clear empty state',
    (tester) async {
      final h = await fixture.openTasks(
        tester,
        [
          task('parent', 'Parent', project: 'a'),
          task('child', 'Needle child', parent: 'parent'),
          task('other', 'Needle other', project: 'b'),
        ],
        projects: [
          FocusProject(id: 'a', name: 'Study'),
          FocusProject(id: 'b', name: 'Work'),
        ],
      );
      try {
        await tester.tap(find.widgetWithText(ChoiceChip, 'Study'));
        await fixture.pumpTasks(tester);
        await search(tester, 'needle');
        expect(find.text('Needle child'), findsOneWidget);
        expect(find.text('Needle other'), findsNothing);
        await tester.enterText(
          find.byKey(const ValueKey('task-search-field')),
          'no matches',
        );
        await fixture.pumpTasks(tester);
        expect(
          find.text('No matching tasks. Try another search or list.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await h.close(tester);
      }
    },
  );

  testWidgets(
    'batch selection never completes a task and dates change transactionally',
    (tester) async {
      final day = fixture.currentCivilDay;
      final h = await fixture.openTasks(tester, [
        task('a', 'First'),
        task('b', 'Second'),
      ]);
      try {
        await tester.tap(find.byKey(const ValueKey('task-bulk-toggle')));
        await fixture.pumpTasks(tester);
        await tester.tap(find.text('Organize'));
        await fixture.pumpTasks(tester);
        await tester.tap(find.byKey(const ValueKey('task-select-all')));
        await fixture.pumpTasks(tester);
        expect(find.text('2 selected'), findsOneWidget);
        expect(
          tester
              .widget<Slidable>(find.byKey(const ValueKey('slide-a')))
              .enabled,
          isFalse,
        );
        expect(h.repository.completions, isEmpty);
        expect(find.byType(AlertDialog), findsNothing);
        await tester.tap(find.byKey(const ValueKey('task-bulk-date')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('task-bulk-date-tomorrow')));
        await fixture.pumpTasks(tester);
        final tasks = await h.tasks(tester);
        expect(tasks, hasLength(2));
        expect(
          tasks.every(
            (t) => t.dueAt == DateTime(day.year, day.month, day.day + 1),
          ),
          isTrue,
        );
        expect(
          tasks.every((t) => !t.isCompleted && t.reminderAt == null),
          isTrue,
        );
        expect(h.repository.completions, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await h.close(tester);
      }
    },
  );

  testWidgets(
    'moving a selected child explains descendants and detaches from an unselected parent',
    (tester) async {
      final day = fixture.currentCivilDay;
      final later = DateTime(day.year, day.month, day.day + 2);
      final h = await fixture.openTasks(
        tester,
        [
          task('root', 'Root', project: 'a', due: later),
          task('child', 'Child', parent: 'root'),
          task('leaf', 'Leaf', parent: 'child', due: later),
        ],
        projects: [
          FocusProject(id: 'a', name: 'Study'),
          FocusProject(id: 'b', name: 'Work'),
        ],
      );
      try {
        await tester.tap(find.byKey(const ValueKey('task-bulk-toggle')));
        await fixture.pumpTasks(tester);
        await tester.tap(find.text('Organize'));
        await fixture.pumpTasks(tester);
        await tester.tap(find.byKey(const ValueKey('task-toggle-child')));
        await fixture.pumpTasks(tester);
        await tester.tap(find.byKey(const ValueKey('task-bulk-project')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Moves 2 tasks'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('task-bulk-project-b')));
        await fixture.pumpTasks(tester);
        final rows = {for (final row in await h.tasks(tester)) row.id: row};
        expect(rows['root']!.projectId, 'a');
        expect(rows['child']!.parentId, isNull);
        expect(rows['child']!.projectId, 'b');
        expect(rows['leaf']!.parentId, 'child');
        expect(rows['leaf']!.projectId, 'b');
        expect(tester.takeException(), isNull);
      } finally {
        await h.close(tester);
      }
    },
  );

  testWidgets(
    'completed tasks are grouped by completion month including unknown dates',
    (tester) async {
      final h = await fixture.openTasks(tester, [
        task(
          'new',
          'Newest',
          completed: true,
          completedAt: DateTime(2026, 11, 25),
        ),
        task(
          'old',
          'Older',
          completed: true,
          completedAt: DateTime(2026, 10, 10),
        ),
        task('unknown', 'Historical', completed: true),
      ]);
      try {
        await tester.tap(find.text('Done').first);
        await fixture.pumpTasks(tester);
        expect(
          find.byKey(const ValueKey('task-archive-2026-11')),
          findsOneWidget,
        );
        final scrollable = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('task-archive-unknown')),
          180,
          scrollable: scrollable,
        );
        expect(find.text('Completion date not recorded'), findsOneWidget);
        expect(await h.tasks(tester), hasLength(3));
        expect(tester.takeException(), isNull);
      } finally {
        await h.close(tester);
      }
    },
  );

  testWidgets(
    'completed history loads in batches without deleting older records',
    (tester) async {
      final day = fixture.currentCivilDay;
      final h = await fixture.openTasks(tester, [
        for (var i = 0; i < 105; i++)
          task(
            'history-$i',
            'History $i',
            completed: true,
            completedAt: DateTime(day.year, day.month, day.day - i),
          ),
      ]);
      try {
        await tester.tap(find.text('Done').first);
        await fixture.pumpTasks(tester);
        final scrollable = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        final more = find.byKey(const ValueKey('task-history-more'));
        await tester.scrollUntilVisible(
          more,
          600,
          scrollable: scrollable,
          maxScrolls: 40,
        );
        expect(find.text('Showing 100/105; load more'), findsOneWidget);
        await tester.pump();
        await tester.tap(more);
        await fixture.pumpTasks(tester);
        expect(more, findsNothing);
        expect(await h.tasks(tester), hasLength(105));
        expect(tester.takeException(), isNull);
      } finally {
        await h.close(tester);
      }
    },
  );
}
