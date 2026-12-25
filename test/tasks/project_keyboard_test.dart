import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'task_audit_interactions_test.dart' show openTasks, pumpTasks;

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('project saves once and retains the draft on failure', (
    tester,
  ) async {
    final harness = await openTasks(tester, []);
    final pending = Completer<void>();
    final ids = <String>[];
    harness.repository.beforeSaveProject = (project) async {
      ids.add(project.id);
      if (ids.length == 1) {
        await pending.future;
        throw StateError('Save failed');
      }
    };
    try {
      await tester.tap(find.byKey(const ValueKey('task-bulk-toggle')));
      await pumpTasks(tester);
      await tester.tap(find.text('Manage projects'));
      await pumpTasks(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'New'));
      await pumpTasks(tester);

      final name = find.byKey(const Key('project-name-field'));
      final swatch = find.byKey(const ValueKey('project-color-4286171579'));
      final save = find.byKey(const Key('project-save-button'));
      final button = find.descendant(
        of: save,
        matching: find.byType(FilledButton),
      );
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(tester.getSize(swatch), const Size.square(48));
      await tester.enterText(name, 'Study');
      await tester.tap(swatch);
      await tester.pump();
      final check = find.descendant(
        of: swatch,
        matching: find.byIcon(Icons.check_rounded),
      );
      expect(check, findsOneWidget);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      expect(ids, hasLength(1));
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(tester.widget<TextField>(name).enabled, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);

      pending.complete();
      await pumpTasks(tester);
      expect(find.text('Could not save. Try again.'), findsOneWidget);
      expect(tester.widget<TextField>(name).controller!.text, 'Study');
      expect(check, findsOneWidget);
      await tester.enterText(name, 'Study notes');
      await tester.pump();
      expect(find.text('Could not save. Try again.'), findsNothing);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await pumpTasks(tester);
      expect(ids, hasLength(2));
      expect(ids.first, ids.last);
      expect(name, findsNothing);
      expect(find.widgetWithText(ListTile, 'Study notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await harness.close(tester);
    }
  });

  testWidgets(
    'new project moves above the keyboard and returns after dismissal',
    (tester) async {
      final harness = await openTasks(tester, []);
      addTearDown(tester.view.resetViewInsets);
      try {
        await tester.tap(find.byKey(const ValueKey('task-bulk-toggle')));
        await pumpTasks(tester);
        await tester.tap(find.text('Manage projects'));
        await pumpTasks(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'New'));
        await pumpTasks(tester);

        final name = find.byKey(const Key('project-name-field'));
        final save = find.byKey(const Key('project-save-button'));
        final originalBottom = tester.getBottomRight(save).dy;
        await tester.enterText(name, 'Morning reading');
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await pumpTasks(tester);

        expect(tester.getBottomRight(name).dy, lessThanOrEqualTo(480));
        expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(480));
        expect(tester.getTopLeft(save).dy, greaterThan(0));
        expect(tester.takeException(), isNull);
        final keyboardBottom = tester.getBottomRight(save).dy;

        tester.view.viewInsets = FakeViewPadding.zero;
        await pumpTasks(tester);
        expect(tester.getBottomRight(save).dy, closeTo(originalBottom, 1));
        expect(
          tester.getBottomRight(save).dy,
          greaterThan(keyboardBottom + 250),
        );
        expect(
          tester.widget<TextField>(name).controller!.text,
          'Morning reading',
        );

        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await pumpTasks(tester);
        await tester.tap(
          find.byKey(const ValueKey('project-color-4286171579')),
        );
        await tester.tap(save);
        await pumpTasks(tester);
        final projects = await tester.runAsync(
          () => harness.repository.watchProjects().first,
        );
        expect(projects!.single.name, 'Morning reading');
        expect(projects.single.color, 0xff79c9bb);
        tester.view.viewInsets = FakeViewPadding.zero;
        await pumpTasks(tester);
        await tester.tap(find.byTooltip('Delete project'));
        await pumpTasks(tester);
        expect(find.byTooltip('Delete project'), findsNothing);
        await tester.tap(find.widgetWithText(TextButton, 'Undo'));
        await pumpTasks(tester);
        expect(find.byTooltip('Delete project'), findsOneWidget);
        expect(
          find.widgetWithText(ListTile, 'Morning reading'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'project controls remain scrollable on a short keyboard viewport',
    (tester) async {
      final harness = await openTasks(tester, []);
      addTearDown(tester.view.resetViewInsets);
      try {
        tester.view.physicalSize = const Size(320, 640);
        await pumpTasks(tester);
        await tester.tap(find.byKey(const ValueKey('task-bulk-toggle')));
        await pumpTasks(tester);
        await tester.tap(find.text('Manage projects'));
        await pumpTasks(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'New'));
        await pumpTasks(tester);
        tester.view.viewInsets = const FakeViewPadding(bottom: 340);
        await pumpTasks(tester);
        await tester.enterText(
          find.byKey(const Key('project-name-field')),
          'Evening notes',
        );
        final save = find.byKey(const Key('project-save-button'));
        await tester.ensureVisible(save);
        await pumpTasks(tester);
        expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(300));
        expect(tester.getTopLeft(save).dy, greaterThan(0));
        expect(tester.takeException(), isNull);
        await tester.tap(save);
        await pumpTasks(tester);
        final projects = await tester.runAsync(
          () => harness.repository.watchProjects().first,
        );
        expect(projects!.single.name, 'Evening notes');
        expect(tester.takeException(), isNull);
      } finally {
        await harness.close(tester);
      }
    },
  );
}
