import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';

import 'task_audit_interactions_test.dart' as fixture;

FocusTask task(
  String id,
  int order, {
  String? projectId,
  DateTime? dueAt,
  bool completed = false,
}) => FocusTask(
  id: id,
  title: 'Reorder $id',
  createdAt: fixture.currentCivilDay,
  sortOrder: order,
  projectId: projectId,
  dueAt: dueAt,
  isCompleted: completed,
);

List<FocusTask> initialTasks({bool sparseOrder = false}) => [
  for (var i = 0; i < 3; i++)
    task(['A', 'B', 'C'][i], sparseOrder ? i * 10 : i),
];

Future<void> reorder(WidgetTester tester, int oldIndex, int newIndex) async {
  final list = tester.widget<SliverReorderableList>(
    find.byType(SliverReorderableList),
  );
  // Exercise the page callback with the final index supplied by Flutter.
  list.onReorderItem!(oldIndex, newIndex);
  await fixture.pumpTasks(tester);
}

void expectRenderedOrder(WidgetTester tester, List<String> ids) {
  for (var i = 1; i < ids.length; i++) {
    expect(
      tester.getTopLeft(find.byKey(ValueKey(ids[i - 1]))).dy,
      lessThan(tester.getTopLeft(find.byKey(ValueKey(ids[i]))).dy),
      reason: '${ids[i - 1]} should appear before ${ids[i]}.',
    );
  }
  expect(tester.takeException(), isNull);
}

Future<fixture.TaskAuditHarness> openFileTasks(
  WidgetTester tester,
  File file, {
  List<FocusTask> tasks = const [],
}) async {
  final database = FocusDatabase(NativeDatabase(file));
  final repository = fixture.CompletionRepository(database);
  if (tasks.isNotEmpty) {
    await tester.runAsync(() => repository.saveTasks(tasks));
  }
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(database),
      repositoryProvider.overrideWithValue(repository),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('en'), Locale('zh')],
        home: TasksPage(),
      ),
    ),
  );
  await fixture.pumpTasks(tester);
  return fixture.TaskAuditHarness(container, database, repository);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('en'));

  for (final scenario
      in <({String name, int oldIndex, int newIndex, List<String> expected})>[
        (
          name: 'moves down one row',
          oldIndex: 0,
          newIndex: 1,
          expected: ['B', 'A', 'C'],
        ),
        (
          name: 'moves up one row',
          oldIndex: 1,
          newIndex: 0,
          expected: ['B', 'A', 'C'],
        ),
        (
          name: 'moves the first row to the last row',
          oldIndex: 0,
          newIndex: 2,
          expected: ['B', 'C', 'A'],
        ),
        (
          name: 'moves the last row to the first row',
          oldIndex: 2,
          newIndex: 0,
          expected: ['C', 'A', 'B'],
        ),
        (
          name: 'keeps an unchanged row and its stored order intact',
          oldIndex: 1,
          newIndex: 1,
          expected: ['A', 'B', 'C'],
        ),
      ]) {
    testWidgets('A1 reorder callback ${scenario.name}', (tester) async {
      final noMove = scenario.oldIndex == scenario.newIndex;
      final original = initialTasks(sparseOrder: noMove);
      final harness = await fixture.openTasks(tester, original);
      try {
        final before = await harness.tasks(tester);
        await reorder(tester, scenario.oldIndex, scenario.newIndex);
        final saved = await harness.tasks(tester);
        expect(saved.map((item) => item.id), scenario.expected);
        expect(
          saved.map((item) => item.sortOrder),
          noMove ? [0, 10, 20] : [0, 1, 2],
        );
        if (noMove) {
          expect(
            saved.map((item) => item.toJson()).toList(),
            before.map((item) => item.toJson()).toList(),
          );
        }
        expectRenderedOrder(tester, scenario.expected);
      } finally {
        await harness.close(tester);
      }
    });
  }

  testWidgets('A1 project-filtered reorder preserves hidden task slots', (
    tester,
  ) async {
    final day = fixture.currentCivilDay;
    final harness = await fixture.openTasks(
      tester,
      [
        task('A', 0, projectId: 'work'),
        task('B', 1, projectId: 'home'),
        task('C', 2, projectId: 'work'),
        task(
          'D',
          3,
          projectId: 'work',
          dueAt: day.add(const Duration(days: 1)),
        ),
        task('E', 4, projectId: 'work'),
        task('F', 5, projectId: 'work', completed: true),
      ],
      projects: const [
        FocusProject(id: 'work', name: 'Work'),
        FocusProject(id: 'home', name: 'Home'),
      ],
    );
    try {
      tester.view.physicalSize = const Size(360, 1200);
      await tester.pump();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Work'));
      await fixture.pumpTasks(tester);
      expect(
        tester
            .widget<SliverReorderableList>(find.byType(SliverReorderableList))
            .itemCount,
        3,
      );
      for (final id in ['B', 'D', 'F']) {
        expect(find.byKey(ValueKey(id)), findsNothing);
      }
      final before = await harness.tasks(tester);
      await reorder(tester, 0, 2);
      final saved = await harness.tasks(tester);
      expect(saved.map((item) => item.id), ['C', 'B', 'E', 'D', 'A', 'F']);
      for (final id in ['B', 'D', 'F']) {
        expect(
          saved.singleWhere((item) => item.id == id).toJson(),
          before.singleWhere((item) => item.id == id).toJson(),
        );
      }
      expectRenderedOrder(tester, ['C', 'E', 'A']);
      await tester.tap(find.widgetWithText(ChoiceChip, 'All projects'));
      await fixture.pumpTasks(tester);
      expectRenderedOrder(tester, ['C', 'B', 'E', 'A']);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets('A1 date-filtered reorder preserves future and completed rows', (
    tester,
  ) async {
    final day = fixture.currentCivilDay;
    final harness = await fixture.openTasks(tester, [
      task('A', 0, dueAt: day),
      task('B', 1, dueAt: day.add(const Duration(days: 1))),
      task('C', 2, dueAt: day),
      task('D', 3, completed: true),
      task('E', 4, dueAt: day),
    ]);
    try {
      final before = await harness.tasks(tester);
      await reorder(tester, 2, 0);
      final saved = await harness.tasks(tester);
      expect(saved.map((item) => item.id), ['E', 'B', 'A', 'D', 'C']);
      for (final id in ['B', 'D']) {
        expect(find.byKey(ValueKey(id)), findsNothing);
        expect(
          saved.singleWhere((item) => item.id == id).toJson(),
          before.singleWhere((item) => item.id == id).toJson(),
        );
      }
      expectRenderedOrder(tester, ['E', 'A', 'C']);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets('A1 dragging the real handle down one row saves the drop order', (
    tester,
  ) async {
    final harness = await fixture.openTasks(tester, initialTasks());
    try {
      tester.view.physicalSize = const Size(360, 1200);
      await tester.pump();
      final firstRow = find.byKey(const ValueKey('A'));
      final handle = find.descendant(
        of: firstRow,
        matching: find.byType(ReorderableDragStartListener),
      );
      expect(handle, findsOneWidget);
      final start = tester.getCenter(handle);
      final target = tester.getCenter(find.byKey(const ValueKey('B')));
      // Move past the neighbouring row's centre in small steps: the reorderable
      // list only commits a position change after the pointer crosses a
      // neighbour's midpoint, and a single jump can be coalesced by the
      // platform gesture arena.
      final distance = (target.dy - start.dy) + 24;
      final drag = await tester.startGesture(start);
      await tester.pump();
      for (var step = 1; step <= 10; step++) {
        await drag.moveTo(Offset(start.dx, start.dy + distance * step / 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await drag.up();
      await fixture.pumpTasks(tester);
      expect((await harness.tasks(tester)).map((item) => item.id), [
        'B',
        'A',
        'C',
      ]);
      expectRenderedOrder(tester, ['B', 'A', 'C']);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets(
    'A1 reordered task page survives closing and reopening its database',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('lumen-reorder-'),
      ))!;
      final file = File(
        '${directory.path}${Platform.pathSeparator}tasks.sqlite',
      );
      try {
        final first = await openFileTasks(tester, file, tasks: initialTasks());
        try {
          await reorder(tester, 0, 2);
          expect((await first.tasks(tester)).map((item) => item.id), [
            'B',
            'C',
            'A',
          ]);
        } finally {
          await first.close(tester);
        }
        final reopened = await openFileTasks(tester, file);
        try {
          final saved = await reopened.tasks(tester);
          expect(saved.map((item) => item.id), ['B', 'C', 'A']);
          expect(saved.map((item) => item.sortOrder), [0, 1, 2]);
          expectRenderedOrder(tester, ['B', 'C', 'A']);
        } finally {
          await reopened.close(tester);
        }
      } finally {
        await tester.runAsync(() => directory.delete(recursive: true));
      }
    },
  );
}
