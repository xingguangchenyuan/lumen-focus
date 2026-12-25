import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/theme.dart';
import 'package:lumen_focus/core/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/liquid_glass.dart';

void expectReadable(Color text, Color background) {
  final a = Color.alphaBlend(text, background).computeLuminance();
  final b = background.computeLuminance();
  final ratio = (math.max(a, b) + .05) / (math.min(a, b) + .05);
  expect(ratio, greaterThanOrEqualTo(4.5), reason: '$text on $background');
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final theme = lumenTheme(null, false, mode);
    final tokens = theme.extension<LumenTokens>()!;
    final scheme = theme.colorScheme;

    test('$mode dates, statuses and control labels meet 4.5:1', () {
      for (final background in [
        tokens.canvas,
        tokens.surface,
        tokens.surfaceMuted,
        tokens.accentSoft,
        tokens.restSoft,
        tokens.dangerSoft,
        tokens.ambientMist,
        tokens.ambientPeach,
        tokens.ambientSand,
        tokens.ambientLilac,
        tokens.ambientSage,
        Color.alphaBlend(tokens.glass, Colors.black),
        Color.alphaBlend(tokens.glass, Colors.white),
      ]) {
        for (final color in [
          tokens.ink,
          tokens.muted,
          tokens.accentText,
          tokens.restText,
          tokens.danger,
        ]) {
          expectReadable(color, background);
        }
      }
      expectReadable(scheme.onPrimary, scheme.primary);
      expectReadable(scheme.onSecondary, scheme.secondary);
      expectReadable(scheme.onError, scheme.error);
      expectReadable(scheme.inversePrimary, scheme.inverseSurface);
      const selected = {WidgetState.selected};
      final picker = theme.datePickerTheme;
      expectReadable(picker.todayForegroundColor!.resolve({})!, tokens.surface);
      expectReadable(
        picker.todayForegroundColor!.resolve(selected)!,
        scheme.primary,
      );
      final chip = theme.chipTheme;
      expectReadable(
        WidgetStateProperty.resolveAs(chip.labelStyle!.color!, selected),
        chip.selectedColor!,
      );
      final style = theme.filledButtonTheme.style!;
      const disabled = {WidgetState.disabled};
      expectReadable(
        style.foregroundColor!.resolve(disabled)!,
        style.backgroundColor!.resolve(disabled)!,
      );
    });

    testWidgets('$mode minimum glass strength protects labels on photos', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const LiquidGlassScope(
            enabled: true,
            strength: .2,
            child: Column(
              children: [
                LumenGlass(child: Text('Today')),
                LumenGlass(sheet: true, child: Text('Status')),
              ],
            ),
          ),
        ),
      );
      final panes = tester.widgetList<LiquidGlass>(find.byType(LiquidGlass));
      expect(panes, hasLength(2));
      for (final pane in panes) {
        for (final photo in [Colors.black, Colors.white]) {
          final surface = Color.alphaBlend(pane.style.tint, photo);
          expectReadable(tokens.muted, surface);
          expectReadable(tokens.accentText, surface);
        }
      }
    });
  }
}
