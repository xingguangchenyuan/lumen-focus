import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/core/glass_backdrop.dart';
import 'package:lumen_focus/core/ui.dart';

const _gradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xffffcc44), Color(0xff2266dd), Color(0xffdd4488)],
);

Future<List<int>> _pixel(WidgetTester tester, Key key, int x, int y) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return Uint8List.fromList(rgba!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
  final offset = (y * boundary.size.width.round() + x) * 4;
  return bytes!.sublist(offset, offset + 4);
}

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(colorScheme: const ColorScheme.dark(surface: Colors.black)),
  home: child,
);

void main() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(300, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('recycled cards and overlapping navigation sample the fixed wallpaper on the first scroll frame', (tester) async {
    phone(tester);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    const capture = ValueKey('wallpaper-capture');
    await tester.pumpWidget(_app(
      RepaintBoundary(
        key: capture,
        child: GlassSurfaceScope(
          opacity: .2,
          child: GlassBackdrop(
            gradient: _gradient,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(decoration: BoxDecoration(gradient: _gradient)),
                ListView.builder(
                  controller: scroll,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                  padding: EdgeInsets.zero,
                  itemExtent: 120,
                  itemCount: 30,
                  itemBuilder: (_, index) => GlassCard(
                    key: ValueKey('row-$index'),
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: const SizedBox.expand(),
                  ),
                ),
                const Positioned(
                  left: 16,
                  right: 16,
                  bottom: 8,
                  height: 88,
                  child: GlassCard(child: SizedBox.expand()),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final upper = await _pixel(tester, capture, 150, 180);
    final entering = await _pixel(tester, capture, 150, 480);
    final navigation = await _pixel(tester, capture, 150, 550);
    scroll.jumpTo(600);
    await tester.pump();
    expect(find.byKey(const ValueKey('row-0')), findsNothing);
    expect(find.byKey(const ValueKey('row-9')), findsOneWidget);
    expect(await _pixel(tester, capture, 150, 180), upper);
    expect(await _pixel(tester, capture, 150, 480), entering);
    expect(await _pixel(tester, capture, 150, 550), navigation);
    await tester.pump(const Duration(milliseconds: 300));
    expect(await _pixel(tester, capture, 150, 480), entering);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('minimum middle and maximum panel opacity have visibly different output', (tester) async {
    phone(tester);
    const capture = ValueKey('opacity-capture');
    await tester.pumpWidget(_app(
      RepaintBoundary(
        key: capture,
        child: const GlassBackdrop(
          color: Colors.white,
          child: ColoredBox(
            color: Colors.white,
            child: Column(
              children: [
                Expanded(child: GlassCard(opacity: .2, child: SizedBox.expand())),
                Expanded(child: GlassCard(opacity: .6, child: SizedBox.expand())),
                Expanded(child: GlassCard(opacity: 1, child: SizedBox.expand())),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final low = await _pixel(tester, capture, 150, 100);
    final middle = await _pixel(tester, capture, 150, 300);
    final high = await _pixel(tester, capture, 150, 500);
    expect(low.first - middle.first, greaterThan(90));
    expect(middle.first - high.first, greaterThan(90));
    expect(high.take(3), everyElement(0));
    expect(tester.takeException(), isNull);
  });
}
