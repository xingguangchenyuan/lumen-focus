import 'package:intl/date_symbol_data_local.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('en');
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
    await tester.enterText(find.byType(TextField).first, 'Write project brief');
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
