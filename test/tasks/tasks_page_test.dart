import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  testWidgets('empty tasks page fits a narrow 1.3x text viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksProvider.overrideWith(
            (ref) => Stream<List<FocusTask>>.value(const []),
          ),
          projectsProvider.overrideWith(
            (ref) => Stream<List<FocusProject>>.value(const []),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: const TasksPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Make room for what matters.'), findsOneWidget);
    expect(find.text('Create your first task'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
