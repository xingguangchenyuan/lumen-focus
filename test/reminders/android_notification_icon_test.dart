import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/core/reminders.dart';

void main() {
  test('Android notification icon is a retained drawable resource', () {
    final icon = File(
      'android/app/src/main/res/drawable/$androidNotificationIconResource.xml',
    );
    final keep = File('android/app/src/main/res/raw/keep.xml');

    expect(icon.existsSync(), isTrue);
    expect(icon.readAsStringSync(), contains('<vector'));
    expect(
      keep.readAsStringSync(),
      contains('@drawable/$androidNotificationIconResource'),
    );
  });
}
