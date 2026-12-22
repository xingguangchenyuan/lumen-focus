import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../app/lumen_tokens.dart';
import '../../../core/glass_backdrop.dart';
import '../providers/wallpaper_catalog.dart';
import '../providers/wallpaper_provider.dart';

export '../providers/wallpaper_provider.dart'
    show WallpaperPalette, wallpaperPaletteProvider;

/// Supplies a fixed wallpaper crop to the panels, including newly built rows.
class WallpaperSurfaceHost extends ConsumerWidget {
  const WallpaperSurfaceHost({
    super.key,
    required this.isBreak,
    required this.child,
  });

  final bool isBreak;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(
      settingsProvider.select(
        (s) => (
          choice: isBreak ? s.restWallpaper : s.focusWallpaper,
          blur: s.wallpaperBlur,
          shade: s.wallpaperShade,
        ),
      ),
    );
    return WallpaperGlassBackdrop(
      choice: settings.choice,
      blur: settings.blur,
      shade: settings.shade,
      palette: ref.watch(wallpaperPaletteProvider(isBreak)).value,
      child: child,
    );
  }
}

/// Also used by the wallpaper preview, with the same material and blur source.
class WallpaperGlassBackdrop extends ConsumerWidget {
  const WallpaperGlassBackdrop({
    super.key,
    required this.choice,
    required this.child,
    this.blur = 0,
    this.shade = .18,
    this.palette,
    this.decodeWidth,
  });

  final WallpaperChoice choice;
  final Widget child;
  final double blur, shade;
  final WallpaperPalette? palette;
  final int? decodeWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ImageProvider? image;
    Color? color;
    Gradient? gradient;
    switch (choice.kind) {
      case WallpaperKind.solid:
        color = Color(choice.colors.firstOrNull ?? 0xff202746);
      case WallpaperKind.gradient:
        gradient = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              (choice.colors.length < 2 ? gradientPresets.first : choice.colors)
                  .map(Color.new)
                  .toList(),
        );
      case WallpaperKind.builtin:
      case WallpaperKind.photo:
        final media = MediaQuery.of(context);
        final width =
            decodeWidth ??
            (media.size.width * media.devicePixelRatio).round().clamp(
              360,
              1440,
            );
        image = ref
            .watch(
              preparedWallpaperProvider((
                choice: choice,
                width: width,
                blur: math.max(blur.round(), 14),
              )),
            )
            .value
            ?.image;
    }
    return GlassBackdrop(
      image: image,
      color: color,
      gradient: gradient,
      shade: palette?.effectiveShade ?? shade,
      lighten: palette?.effectiveLighten ?? 0,
      child: child,
    );
  }
}

class WallpaperLayer extends ConsumerWidget {
  const WallpaperLayer({
    super.key,
    required this.isBreak,
    this.monetOnly = false,
  });
  final bool isBreak;
  final bool monetOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(
      settingsProvider.select(
        (s) => (
          choice: isBreak ? s.restWallpaper : s.focusWallpaper,
          mode: isBreak ? s.backgroundRestMode : s.backgroundFocusMode,
          visibility: isBreak
              ? s.backgroundVisibilityRest
              : s.backgroundVisibilityFocus,
          blur: isBreak ? s.backgroundBlurRest : s.backgroundBlurFocus,
          dim: isBreak ? s.backgroundDimRest : s.backgroundDimFocus,
          flow: s.monetFlow,
        ),
      ),
    );
    if (settings.mode != 'photo' ||
        settings.visibility <= 0 ||
        settings.choice.kind != WallpaperKind.photo) {
      return MonetBackground(flow: settings.flow);
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          MonetBackground(flow: settings.flow),
          AnimatedOpacity(
            opacity: monetOnly ? 0 : settings.visibility.clamp(0.0, 1.0),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WallpaperImage(
                  key: ValueKey(
                    '${settings.choice.hashCode}_${settings.blur.round()}',
                  ),
                  choice: settings.choice,
                  blur: settings.blur + (1 - settings.visibility) * 12,
                ),
                ColoredBox(
                  color: Colors.black.withValues(
                    alpha: (settings.dim + (1 - settings.visibility) * .16)
                        .clamp(0.0, .6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MonetBackground extends StatefulWidget {
  const MonetBackground({super.key, this.flow = true});
  final bool flow;

  @override
  State<MonetBackground> createState() => _MonetBackgroundState();
}

class _MonetBackgroundState extends State<MonetBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    if (widget.flow) _flow.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion == reduce) return;
    _reducedMotion = reduce;
    if (reduce || !widget.flow) {
      _flow.stop();
      _flow.value = 0;
    } else {
      _flow.repeat();
    }
  }

  @override
  void didUpdateWidget(MonetBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flow == widget.flow) return;
    if (!widget.flow || _reducedMotion) {
      _flow.stop();
      _flow.value = 0;
    } else {
      _flow.repeat();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _flow,
      builder: (context, _) => CustomPaint(
        painter: _MonetPainter(
          tokens: context.lumen,
          progress: _reducedMotion || !widget.flow ? 0 : _flow.value,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _MonetPainter extends CustomPainter {
  const _MonetPainter({
    required this.tokens,
    required this.progress,
    required this.dark,
  });

  final LumenTokens tokens;
  final double progress;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(tokens.canvas, BlendMode.src);
    final colors = [
      tokens.ambientPeach,
      tokens.ambientSand,
      tokens.ambientMist,
      tokens.ambientLilac,
      tokens.ambientSage,
    ];
    const centers = [
      Offset(.14, .22),
      Offset(.85, .28),
      Offset(.32, .70),
      Offset(.78, .82),
      Offset(.52, .44),
    ];
    const phases = [0.1, 1.7, 2.9, 4.1, 5.3];
    final extent = math.max(size.width, size.height) * .72;
    for (var index = 0; index < colors.length; index++) {
      final angle = progress * math.pi * 2 + phases[index];
      final center = Offset(
        (centers[index].dx + math.cos(angle) * .045) * size.width,
        (centers[index].dy + math.sin(angle * .83) * .04) * size.height,
      );
      final radius = extent * (index.isEven ? .58 : .50);
      final rect = Rect.fromCircle(center: center, radius: radius);
      final alpha = dark ? .38 : .48;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            colors[index].withValues(alpha: alpha),
            colors[index].withValues(alpha: alpha * .45),
            colors[index].withValues(alpha: 0),
          ],
          stops: const [0, .42, 1],
        ).createShader(rect);
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_MonetPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.tokens != tokens ||
      oldDelegate.dark != dark;
}

class WallpaperImage extends ConsumerWidget {
  const WallpaperImage({
    super.key,
    required this.choice,
    this.blur = 0,
    this.decodeWidth,
  });
  final WallpaperChoice choice;
  final double blur;
  final int? decodeWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (choice.kind == WallpaperKind.solid) {
      return ColoredBox(color: Color(choice.colors.firstOrNull ?? 0xff202746));
    }
    if (choice.kind == WallpaperKind.gradient) {
      final colors = choice.colors.length < 2
          ? gradientPresets.first
          : choice.colors;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors.map(Color.new).toList(),
          ),
        ),
      );
    }
    final media = MediaQuery.of(context);
    final width =
        decodeWidth ??
        (media.size.width * media.devicePixelRatio).round().clamp(360, 1440);
    final image = ref.watch(
      preparedWallpaperProvider((
        choice: choice,
        width: width,
        blur: blur.round(),
      )),
    );
    return image.when(
      data: (prepared) => Image(
        image: prepared.image,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      ),
      loading: () => Image.asset(
        builtinWallpaper(choice.value).thumbnail,
        fit: BoxFit.cover,
        cacheWidth: 360,
        excludeFromSemantics: true,
      ),
      error: (_, _) => Image.asset(
        builtinWallpapers.first.asset,
        fit: BoxFit.cover,
        cacheWidth: width,
        excludeFromSemantics: true,
      ),
    );
  }
}
