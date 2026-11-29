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

  test('component groups retain every notice and every shared package', () {
    final entries = mergeLicenseEntries([
      LicenseEntryWithLineBreaks(['engine'], 'Copyright 2020 A. MIT body'),
      LicenseEntryWithLineBreaks(['engine'], 'Copyright 2021 B. MIT body'),
      LicenseEntryWithLineBreaks(['engine', 'plugin'], 'Shared notice'),
    ]);
    final groups = groupLicensesByComponent(entries);
    expect(groups.map((g) => g.name), ['engine', 'plugin']);
    expect(groups.first.notices, hasLength(3));
    expect(groups.last.notices, hasLength(1));
    expect(groups.first.matches('2021 B'), isTrue);
    expect(groups.last.matches('engine'), isFalse);
  });

  test('notices without a usable package name are retained safely', () {
    final merged = mergeLicenseEntries([
      LicenseEntryWithLineBreaks(['  '], 'Keep this notice'),
    ]);
    expect(merged.single.text, 'Keep this notice');
    expect(groupLicensesByComponent(merged).single.name, isNotEmpty);
  });

  testWidgets(
    'one component row opens all of its distinct notices with full copyright',
    (tester) async {
      smallViewport(tester);
      LicenseRegistry.reset();
      LicenseRegistry.addLicense(
        () => Stream.fromIterable([
          LicenseEntryWithLineBreaks(['alpha_plugin', 'beta_plugin'], _mit),
          LicenseEntryWithLineBreaks(['gamma_plugin'], _mitRewrapped),
          LicenseEntryWithLineBreaks([
            'alpha_plugin',
          ], 'Apache License\n\nVersion 2.0, January 2004.'),
        ]),
      );
      final container = await testContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(testApp(container, const LicensesSheet()));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('license-component-alpha_plugin')),
        findsOneWidget,
      );
      expect(find.text('alpha_plugin'), findsOneWidget);
      expect(find.text('3 components · 2 distinct notices'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('license-component-alpha_plugin')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('license-row-0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('license-row-1')));
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const ValueKey('license-row-1')),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Permission is hereby granted'),
        findsOneWidget,
      );
      expect(find.textContaining('Version 2.0, January 2004'), findsOneWidget);
      expect(find.textContaining('alpha_plugin, beta_plugin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'component and license-content search keeps matching notices accessible',
    (tester) async {
      smallViewport(tester);
      LicenseRegistry.reset();
      LicenseRegistry.addLicense(
        () => Stream.fromIterable([
          LicenseEntryWithLineBreaks([
            'alpha',
          ], 'Copyright original author. UniqueMarker'),
          LicenseEntryWithLineBreaks(['beta'], 'Other notice'),
        ]),
      );
      final container = await testContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(testApp(container, const LicensesSheet()));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('license-search-field')),
        'uniquemarker',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('license-component-alpha')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('license-component-beta')),
        findsNothing,
      );
      await tester.enterText(
        find.byKey(const ValueKey('license-search-field')),
        'no match',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching license notices'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('exact component names rank above incidental license text', (
    tester,
  ) async {
    smallViewport(tester);
    LicenseRegistry.reset();
    LicenseRegistry.addLicense(
      () => Stream.fromIterable([
        LicenseEntryWithLineBreaks(['a_first'], 'For a particular purpose.'),
        LicenseEntryWithLineBreaks(['icu'], 'Unicode copyright and license.'),
        LicenseEntryWithLineBreaks(['icu_extension'], 'A different copyright.'),
      ]),
    );
    final container = await testContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(testApp(container, const LicensesSheet()));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('license-search-field')),
      'icu',
    );
    await tester.pumpAndSettle();
    final names = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(names.take(2), ['icu', 'icu_extension']);
    // Full text still matches; the lazy list need not build that row yet.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('license-component-a_first')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('license-component-a_first')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('license-component-a_first')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('license-row-0')));
    await tester.pumpAndSettle();
    expect(find.text('For a particular purpose.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'each component notice opens and closes without blank text at large font',
    (tester) async {
      smallViewport(tester);
      LicenseRegistry.reset();
      LicenseRegistry.addLicense(
        () => Stream.fromIterable([
          for (var i = 0; i < 5; i++)
            LicenseEntryWithLineBreaks([
              'engine',
            ], 'Notice $i\n\n${'Body for author $i.\n' * 6}'),
        ]),
      );
      final container = await testContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(testApp(container, const LicensesSheet()));
      await tester.pumpAndSettle();
      expect(find.text('engine'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('license-component-engine')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        final row = find.byKey(ValueKey('license-row-$i'));
        await tester.ensureVisible(row);
        final toggle = find
            .descendant(of: row, matching: find.byType(InkWell))
            .first;
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(find.textContaining('Body for author $i.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(find.textContaining('Body for author $i.'), findsNothing);
      }
    },
  );
}
