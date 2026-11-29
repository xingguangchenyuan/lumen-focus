import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/core/ui.dart';
import 'package:lumen_focus/features/settings/widgets/settings_controls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <Object?>[];
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments);
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  test(
    'all feedback levels read the current preference at event time',
    () async {
      var enabled = false;
      final haptics = AppHaptics(() => enabled);
      await haptics.selectionClick();
      await haptics.lightImpact();
      await haptics.mediumImpact();
      await haptics.heavyImpact();
      await haptics.vibrate();
      expect(calls, isEmpty);
      enabled = true;
      await haptics.selectionClick();
      await haptics.lightImpact();
      await haptics.mediumImpact();
      await haptics.heavyImpact();
      await haptics.vibrate();
      expect(calls, hasLength(5));
      enabled = false;
      await haptics.vibrate();
      expect(calls, hasLength(5));
    },
  );

  testWidgets(
    'turning feedback off is silent immediately; common cards respect it',
    (tester) async {
      var enabled = true;
      final haptics = AppHaptics(() => enabled);
      await tester.pumpWidget(
        AppHapticsScope(
          haptics: haptics,
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => Column(
                  children: [
                    SettingsToggle(
                      title: 'Vibration',
                      value: enabled,
                      onChanged: (value) => setState(() => enabled = value),
                    ),
                    GlassCard(onTap: () {}, child: const Text('Open card')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(enabled, isFalse);
      expect(calls, isEmpty);
      await tester.tap(find.text('Open card'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(enabled, isTrue);
      expect(calls, hasLength(1));
      await tester.tap(find.text('Open card'));
      await tester.pumpAndSettle();
      expect(calls, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  test('feature widgets cannot bypass the shared haptic service', () {
    final direct = RegExp(r'HapticFeedback\.');
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') ||
          file.path.replaceAll('\\', '/').endsWith('/core/haptics.dart')) {
        continue;
      }
      expect(
        direct.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });
}
