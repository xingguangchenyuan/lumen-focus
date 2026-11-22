import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/features/settings/view/settings_page.dart';

LicenseEntry _entry(String text, List<String> packages) =>
    LicenseEntryWithLineBreaks(packages, text);

void main() {
  test(
    'identical license text is listed once with every package that shares it',
    () {
      final merged = mergeLicenseEntries([
        _entry('BSD-style', ['angle', 'flutter_engine']),
        _entry('BSD-style', ['vector_math']),
        _entry('MIT', ['intl']),
      ]);

      expect(merged, hasLength(2));
      expect(merged.first.packages, ['angle', 'flutter_engine', 'vector_math']);
      expect(merged.first.text, 'BSD-style');
      expect(merged.last.packages, ['intl']);
    },
  );

  test('blank license paragraphs are skipped', () {
    expect(
      mergeLicenseEntries([
        _entry('   ', ['empty']),
      ]),
      isEmpty,
    );
  });

  test('merged rows keep a stable alphabetical order for lazy building', () {
    final merged = mergeLicenseEntries([
      _entry('Z', ['zeta']),
      _entry('A', ['alpha']),
    ]);
    expect(merged.map((entry) => entry.packages.single), ['alpha', 'zeta']);
  });
}
