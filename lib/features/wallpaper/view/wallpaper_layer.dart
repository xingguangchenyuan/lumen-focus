import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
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
  const WallpaperLayer({super.key, required this.isBreak});
  final bool isBreak;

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
    final palette = ref.watch(wallpaperPaletteProvider(isBreak)).asData?.value;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 600),
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeInOut,
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: WallpaperImage(
              key: ValueKey(
                '${settings.choice.hashCode}_${settings.blur.round()}',
              ),
              choice: settings.choice,
              blur: settings.blur,
            ),
          ),
          ColoredBox(
            color: Colors.black.withValues(
              alpha: palette?.effectiveShade ?? settings.shade,
            ),
          ),
          if ((palette?.effectiveLighten ?? 0) > 0)
            ColoredBox(
              color: Colors.white.withValues(alpha: palette!.effectiveLighten),
            ),
          // Low, quiet falloff keeps bottom navigation readable without frosting
          // the entire photograph, preserving the horizon as the signature.
          const DecoratedBox(
            decoration: BoxDecoration(gradient: wallpaperFalloff),
          ),
        ],
      ),
    );
  }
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
