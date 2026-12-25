import 'package:intl/date_symbol_data_local.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';

import 'task_audit_interactions_test.dart' show openTasks, pumpTasks;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  testWidgets('repeat pickers validate input and cancel only their own sheet', (
    tester,
  ) async {
    final harness = await openTasks(tester, []);
    addTearDown(tester.view.resetViewInsets);
    try {
      tester.view.physicalSize = const Size(320, 640);
      await pumpTasks(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await pumpTasks(tester);
      await tester.enterText(find.byType(TextField).first, 'Read');
      await tester.pump();
      final custom = find.widgetWithText(ChoiceChip, 'Custom');
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await pumpTasks(tester);
      final apply = find.widgetWithText(FilledButton, 'Apply');
      await tester.enterText(find.byType(TextFormField), '32');
      await tester.pump();
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tester.enterText(find.byType(TextFormField), '31');
      await pumpTasks(tester);
      await tester.ensureVisible(apply);
      expect(tester.getBottomRight(apply).dy, lessThanOrEqualTo(300));
      await tester.tap(apply);
      tester.view.viewInsets = FakeViewPadding.zero;
      await pumpTasks(tester);
      expect(tester.widget<ChoiceChip>(custom).selected, isTrue);

      final weekly = find.widgetWithText(ChoiceChip, 'Weekly');
      await tester.ensureVisible(weekly);
      await tester.tap(weekly);
      await pumpTasks(tester);
      final selected = find.byWidgetPredicate(
        (w) => w is FilterChip && w.selected,
      );
      await tester.tap(selected);
      await tester.pump();
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tester.tap(find.byTooltip('Close').hitTestable().last);
      await pumpTasks(tester);
      expect(tester.widget<ChoiceChip>(custom).selected, isTrue);
      expect(find.text('Read'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets('creates a task from the bottom-sheet editor', (tester) async {
    final database = FocusDatabase(NativeDatabase.memory());
    await tester.runAsync(
      () => database
          .select(database.tasks)
          .get()
          .timeout(const Duration(seconds: 5)),
    );
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(database)],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() async {
        container.dispose();
        await database.close().timeout(const Duration(seconds: 5));
      });
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: TasksPage()),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.text('New task'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final saveButton = find.widgetWithText(FilledButton, 'Save task');
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'Write project brief');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    final save = find.text('Save task');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 350));

    final rows = (await tester.runAsync(
      () => database
          .select(database.tasks)
          .get()
          .timeout(const Duration(seconds: 5)),
    ))!;
    expect(rows, hasLength(1));
    expect(rows.single.title, 'Write project brief');
    expect(rows.single.estimatedPomodoros, 1);
    await tester.pump();
    expect(find.text('Write project brief'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
