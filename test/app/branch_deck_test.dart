import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/router.dart';
import 'package:prism_ui/liquid_glass.dart' show LiquidGlassFade;

Widget _deck(
  int index, {
  bool reduceMotion = false,
  List<Widget> children = const [
    Text('Focus'),
    Text('Tasks'),
    Text('Stats'),
    Text('Settings'),
  ],
}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: BranchDeck(index: index, children: children),
  ),
);

List<double> _opacities(WidgetTester tester) => [
  for (final fade in tester.widgetList<LiquidGlassFade>(
    find.byType(LiquidGlassFade, skipOffstage: false),
  ))
    fade.opacity.value,
];

void main() {
  testWidgets('direct jumps and interrupted fades preserve the current blend', (
    tester,
  ) async {
    await tester.pumpWidget(_deck(0));
    final focus = tester.element(find.text('Focus'));
    await tester.pumpWidget(_deck(3));
    expect(_opacities(tester), [1, 0, 0, 0]);
    await tester.pump(const Duration(milliseconds: 55));
    final blend = _opacities(tester);
    expect(blend.first, inExclusiveRange(0, 1));
    expect(blend.last, closeTo(1 - blend.first, .001));
    expect(find.text('Tasks'), findsNothing);
    expect(find.text('Stats'), findsNothing);

    await tester.pumpWidget(_deck(1));
    expect(_opacities(tester), blend);
    await tester.pump(const Duration(milliseconds: 55));
    final interrupted = _opacities(tester);
    expect(interrupted[1], inExclusiveRange(0, 1));
    expect(interrupted[2], 0);
    expect(interrupted.reduce((a, b) => a + b), closeTo(1, .001));

    await tester.pumpWidget(_deck(0));
    expect(_opacities(tester), interrupted);
    await tester.pump(const Duration(milliseconds: 221));
    expect(_opacities(tester), [1, 0, 0, 0]);
    expect(tester.element(find.text('Focus')), same(focus));
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Tasks'), findsNothing);
  });

  testWidgets('only the destination accepts input and ticks during the fade', (
    tester,
  ) async {
    final outgoingFocus = FocusNode();
    addTearDown(outgoingFocus.dispose);
    final taps = <int>[];
    final pages = [
      for (var i = 0; i < 2; i++)
        Focus(
          focusNode: i == 1 ? outgoingFocus : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps.add(i),
            child: Text('Page $i'),
          ),
        ),
    ];
    await tester.pumpWidget(_deck(1, children: pages));
    outgoingFocus.requestFocus();
    await tester.pump();
    expect(outgoingFocus.hasFocus, isTrue);

    await tester.pumpWidget(_deck(0, children: pages));
    await tester.pump(const Duration(milliseconds: 55));
    expect(outgoingFocus.hasFocus, isFalse);
    expect(outgoingFocus.canRequestFocus, isFalse);
    expect(find.semantics.byLabel('Page 1'), findsNothing);
    expect(find.semantics.byLabel('Page 0'), findsOne);
    for (var i = 0; i < 2; i++) {
      final page = tester.element(find.text('Page $i'));
      expect(TickerMode.valuesOf(page).enabled, i == 0);
    }
    await tester.tap(find.text('Page 0'));
    expect(taps, [0]);
  });

  testWidgets('reduced motion also finishes a fade already in progress', (
    tester,
  ) async {
    await tester.pumpWidget(_deck(0));
    await tester.pumpWidget(_deck(2));
    await tester.pump(const Duration(milliseconds: 55));
    expect(_opacities(tester)[2], inExclusiveRange(0, 1));

    await tester.pumpWidget(_deck(2, reduceMotion: true));
    expect(_opacities(tester), [0, 0, 1, 0]);
    await tester.pumpWidget(_deck(3, reduceMotion: true));
    expect(_opacities(tester), [0, 0, 0, 1]);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
