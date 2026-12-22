import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';

import '../app/app_smoke_test.dart' as app;

void main() {
  setUpAll(() => initializeDateFormatting());

  for (final locale in ['zh', 'en']) {
    testWidgets(
      'bulk actions remain reachable above the real navigation at 360px, 1.3x, $locale',
      (tester) async {
        final h = await app.openApp(tester, locale: locale);
        try {
          final now = DateTime.now();
          final day = DateTime(now.year, now.month, now.day);
          final repository = h.container.read(repositoryProvider);
          await tester.runAsync(
            () => repository.saveTasks([
              for (var i = 0; i < 6; i++)
                FocusTask(id: 'shell-$i', title: 'Task $i', createdAt: day),
            ]),
          );
          await app.navigateTab(tester, locale == 'zh' ? '任务' : 'Tasks');
          await tester.tap(find.byKey(const ValueKey('task-bulk-toggle')));
          await app.pumpApp(tester);
          await tester.tap(find.text(locale == 'zh' ? '批量整理' : 'Organize'));
          await app.pumpApp(tester);
          final circle = find.byKey(const ValueKey('task-toggle-shell-0'));
          expect(circle.hitTestable(), findsOneWidget);
          await tester.tap(circle);
          await app.pumpApp(tester);
          expect(find.byType(AlertDialog), findsNothing);
          final date = find.byKey(const ValueKey('task-bulk-date'));
          final list = find.byKey(const ValueKey('task-bulk-project'));
          expect(date.hitTestable(), findsOneWidget);
          expect(list.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(circle).bottom,
            lessThan(tester.getRect(list).top),
          );
          expect(
            find
                .bySemanticsLabel(locale == 'zh' ? '任务' : 'Tasks')
                .hitTestable(),
            findsOneWidget,
          );
          await tester.tap(date);
          await app.pumpApp(tester);
          await tester.tap(
            find.byKey(const ValueKey('task-bulk-date-tomorrow')),
          );
          await app.pumpApp(tester);
          final rows = (await tester.runAsync(
            () => repository.watchTasks().first,
          ))!;
          expect(rows, hasLength(6));
          expect(
            rows.firstWhere((row) => row.id == 'shell-0').dueAt,
            DateTime(day.year, day.month, day.day + 1),
          );
          expect(rows.every((row) => !row.isCompleted), isTrue);
          expect(rows.where((row) => row.dueAt != null), hasLength(1));
          expect(tester.takeException(), isNull);
        } finally {
          await h.close(tester);
        }
      },
    );
  }
}
