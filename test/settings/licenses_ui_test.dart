import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/features/settings/view/licenses_sheet.dart';

import 'settings_ui_test.dart' show smallViewport, testApp, testContainer;

const _mit =
    'MIT License\n\nPermission is hereby granted, free of charge, '
    'to any person obtaining a copy of this software.';

/// The same license as [_mit], re-wrapped and re-indented by another package.
const _mitRewrapped =
    'MIT License\r\n\r\n  Permission is hereby granted,  free of charge,\n'
    'to any person obtaining a copy of this software.\n';

void main() {
  tearDown(LicenseRegistry.reset);

  test('a license that only differs in whitespace is listed once', () {
    final merged = mergeLicenseEntries([
      LicenseEntryWithLineBreaks(['alpha'], _mit),
      LicenseEntryWithLineBreaks(['beta'], _mitRewrapped),
      LicenseEntryWithLineBreaks(['gamma'], 'BSD 3-Clause'),
    ]);

    expect(merged, hasLength(2));
    expect(merged.first.packages, ['alpha', 'beta']);
    // The original formatting of the first occurrence is kept for display.
    expect(merged.first.text, _mit);
    expect(merged.last.packages, ['gamma']);
  });

  test('one package can still carry several distinct licenses', () {
    final merged = mergeLicenseEntries([
      LicenseEntryWithLineBreaks(['alpha'], _mit),
      LicenseEntryWithLineBreaks(['alpha'], 'Apache License 2.0'),
    ]);

    expect(merged, hasLength(2));
    expect(merged.every((entry) => entry.packages.single == 'alpha'), isTrue);
    expect(
      merged.map((entry) => entry.text),
      containsAll(<String>[_mit, 'Apache License 2.0']),
    );
  });

  test('rows stay in a stable alphabetical order by first package', () {
    final merged = mergeLicenseEntries([
      LicenseEntryWithLineBreaks(['zeta'], 'Z'),
      LicenseEntryWithLineBreaks(['alpha'], 'A'),
    ]);
    expect(merged.map((entry) => entry.packages.single), ['alpha', 'zeta']);
  });

  testWidgets(
    'shared licenses collapse to one row and every row reveals its own text',
    (tester) async {
      smallViewport(tester);
      LicenseRegistry.reset();
      LicenseRegistry.addLicense(
        () => Stream.fromIterable([
          LicenseEntryWithLineBreaks(['alpha_plugin'], _mit),
          LicenseEntryWithLineBreaks(['beta_plugin'], _mit),
          LicenseEntryWithLineBreaks(['gamma_plugin'], _mit),
          LicenseEntryWithLineBreaks([
            'alpha_plugin',
          ], 'Apache License\n\nVersion 2.0, January 2004.'),
          LicenseEntryWithLineBreaks(
            ['delta_plugin'],
            'BSD 3-Clause\n\nRedistribution and use in source and binary forms.',
          ),
        ]),
      );
      final container = await testContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(testApp(container, const LicensesSheet()));
      await tester.pumpAndSettle();

      // Three shared MIT packages are one row, not three identical rows.
      expect(find.text('alpha_plugin'), findsNWidgets(2));
      expect(find.text('Used by 2 other packages'), findsOneWidget);
      expect(find.text('delta_plugin'), findsOneWidget);
      expect(find.text('beta_plugin'), findsNothing);
      expect(find.text('gamma_plugin'), findsNothing);

      // Opening a row reveals its paragraph instead of an empty panel.
      await tester.tap(find.byKey(const ValueKey<String>('license-row-0')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Permission is hereby granted'),
        findsOneWidget,
      );
      expect(find.textContaining('alpha_plugin, beta_plugin'), findsOneWidget);

      // The same package with a different license keeps its own row and text.
      await tester.tap(find.byKey(const ValueKey<String>('license-row-1')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Version 2.0, January 2004'), findsOneWidget);
      expect(
        find.textContaining('Permission is hereby granted'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'every row opens and closes in place at 360 px without a blank body',
    (tester) async {
      smallViewport(tester);
      LicenseRegistry.reset();
      LicenseRegistry.addLicense(
        () => Stream.fromIterable([
          for (var i = 0; i < 5; i++)
            LicenseEntryWithLineBreaks([
              'package_$i',
            ], 'License $i\n\n${'Body line for package $i.\n' * 6}'),
        ]),
      );
      final container = await testContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(testApp(container, const LicensesSheet()));
      await tester.pumpAndSettle();

      for (var i = 0; i < 5; i++) {
        // The toggle is the row header; the expanded panel stays selectable.
        final toggle = find
            .descendant(
              of: find.byKey(ValueKey<String>('license-row-$i')),
              matching: find.byType(InkWell),
            )
            .first;
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Body line for package $i.'),
          findsOneWidget,
          reason: 'row $i opened blank',
        );
        expect(tester.takeException(), isNull, reason: 'row $i');
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Body line for package $i.'),
          findsNothing,
          reason: 'row $i did not close',
        );
      }
    },
  );
}
