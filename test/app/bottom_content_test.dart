import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lumen_focus/features/settings/view/settings_page.dart';
import 'package:lumen_focus/features/timer/view/focus_page.dart';
import 'package:lumen_focus/features/timer/widgets/focus_reflection.dart';

import 'app_smoke_test.dart' show navigateTab, openApp, pumpApp;

void main() {
  setUpAll(() => initializeDateFormatting());

  for (final locale in ['zh', 'en']) {
    testWidgets(
      'focus footer has readable attribution and a compact end ($locale)',
      (tester) async {
        final harness = await openApp(tester, locale: locale);
        try {
          tester.view.physicalSize = const Size(320, 640);
          tester.platformDispatcher.textScaleFactorTestValue = 1.6;
          await pumpApp(tester);
          final page = find.byType(FocusPage);
          final scroll = find.descendant(
            of: page,
            matching: find.byType(SingleChildScrollView),
          );
          await tester.drag(scroll.first, const Offset(0, -1600));
          await pumpApp(tester);
          final reflection = find.byType(FocusReflection);
          expect(reflection, findsOneWidget);
          expect(
            find.text(
              locale == 'zh' ? '—— 荀子《劝学》' : '— Xunzi, Encouraging Learning',
            ),
            findsOneWidget,
          );
          final footer = tester.getRect(reflection);
          final pageBounds = tester.getRect(page);
          expect(footer.top, greaterThanOrEqualTo(pageBounds.top));
          expect(pageBounds.bottom - footer.bottom, closeTo(24, 1));
          expect(tester.takeException(), isNull);
        } finally {
          await harness.close(tester);
        }
      },
    );
  }

  testWidgets('profile content ends close to the navigation capsule', (
    tester,
  ) async {
    final harness = await openApp(tester, locale: 'zh');
    try {
      await navigateTab(tester, '我的');
      final page = find.byType(SettingsPage);
      final scroll = find.descendant(
        of: page,
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(scroll, const Offset(0, -1800));
      await pumpApp(tester);
      final footer = tester.getRect(find.text('一段专注，一段留白。'));
      expect(tester.getRect(page).bottom - footer.bottom, closeTo(24, 1));
      expect(tester.takeException(), isNull);
    } finally {
      await harness.close(tester);
    }
  });
}
