import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/ui.dart';
import 'package:lumen_focus/features/wallpaper/view/wallpaper_sheet.dart';

void main() {
  testWidgets('opacity preview uses the real card material at every level and fits large text', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      for (final opacity in [.2, .6, 1.0]) {
        await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 258,
                  child: WallpaperFocusPreview(
                    choice: const WallpaperChoice(kind: WallpaperKind.solid, colors: [0xff344668]),
                    glassOpacity: opacity,
                    themeMode: mode,
                  ),
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('wallpaper-glass-preview'));
        expect(tester.widget<GlassCard>(card).opacity, opacity);
        final material = tester.widget<Material>(find.descendant(of: card, matching: find.byType(Material)).first);
        expect(material.color!.a, closeTo(opacity, .005));
        expect(find.text('${(opacity * 100).round()}%'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$mode / $opacity');
      }
    }
  });
}
