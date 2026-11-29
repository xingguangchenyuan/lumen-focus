import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import 'wallpaper_catalog.dart';
import 'wallpaper_storage.dart';

typedef WallpaperRequest = ({WallpaperChoice choice, int width, int blur});

final preparedWallpaperProvider =
    FutureProvider.family<PreparedWallpaper, WallpaperRequest>((ref, request) {
      return ref
          .watch(wallpaperStorageProvider)
          .prepare(
            request.choice,
            width: request.width,
            blur: request.blur.toDouble(),
          );
    });

@immutable
class WallpaperPalette {
  const WallpaperPalette({
    required this.scheme,
    required this.isDark,
    required this.effectiveShade,
    this.effectiveLighten = 0,
  });
  final ColorScheme scheme;
  final bool isDark;
  final double effectiveShade, effectiveLighten;
  Color get foreground => isDark ? Colors.white : const Color(0xff161a29);
  Brightness get brightness => isDark ? Brightness.dark : Brightness.light;
}

/// App shell: ref.watch(wallpaperPaletteProvider(isBreak)).value?.scheme.
/// Both wallpaper layers and app chrome use this same contrast decision.
typedef WallpaperPaletteRequest = ({
  WallpaperChoice choice,
  double shade,
  bool follow,
  int color,
  ThemeMode mode,
});

final wallpaperPaletteProvider = FutureProvider.family<WallpaperPalette, bool>((
  ref,
  isBreak,
) {
  final values = ref.watch(
    settingsProvider.select(
      (s) => (
        choice: isBreak ? s.restWallpaper : s.focusWallpaper,
        shade: s.wallpaperShade,
        follow: s.followWallpaper,
        color: s.themeColor,
        mode: s.themeMode,
      ),
    ),
  );
  return ref.watch(wallpaperDraftPaletteProvider(values).future);
});

final wallpaperDraftPaletteProvider =
    FutureProvider.family<WallpaperPalette, WallpaperPaletteRequest>((
      ref,
      values,
    ) async {
      final choice = values.choice;
      final wallpaperSeed = choice.colors.isNotEmpty
          ? Color(choice.colors.first)
          : builtinWallpaper(choice.value).seed;
      final seed = values.follow ? wallpaperSeed : Color(values.color);
      // Start with the *current* choice's fallback. An image decode error or
      // timeout must not leave AsyncValue holding the previous wallpaper color.
      var luminances = [wallpaperSeed.computeLuminance()];
      ImageProvider? source;
      if (choice.kind == WallpaperKind.gradient ||
          choice.kind == WallpaperKind.solid) {
        final colors = choice.colors.isEmpty
            ? gradientPresets.first
            : choice.colors;
        luminances = [
          Color(colors.first).computeLuminance(),
          Color(colors[colors.length ~/ 2]).computeLuminance(),
        ];
      } else {
        try {
          final prepared = await ref
              .watch(wallpaperStorageProvider)
              .prepare(choice, width: 720, blur: 0)
              .timeout(const Duration(seconds: 5));
          luminances = prepared.regionLuminances;
          source = prepared.source;
        } on Object catch (error) {
          debugPrint('Wallpaper palette preparation: $error');
        }
      }
      final high = luminances.reduce(math.max),
          low = luminances.reduce(math.min);
      var shade = values.shade.clamp(0.0, .6);
      // Attenuation is intentionally conservative: keeps both sampled regions at
      // WCAG AA text contrast after a dark overlay, rather than using one pixel.
      final shadedLow = low * _linearChannel(1 - shade);
      final automaticallyDark = shadedLow < .245;
      final dark = values.mode == ThemeMode.system
          ? automaticallyDark
          : values.mode == ThemeMode.dark;
      var lighten = 0.0;
      if (dark) {
        const maximumBackgroundLuminance =
            .16; // Margin above 4.5:1 for sRGB sampling.
        if (high > maximumBackgroundLuminance) {
          shade = math.max(shade, 1 - maximumBackgroundLuminance / high);
        }
      } else {
        // A user-forced light theme adds a quiet white veil when needed.
        final finalLow = low * _linearChannel(1 - shade);
        const minimumBackgroundLuminance = .245; // AA for the ink foreground.
        if (finalLow < minimumBackgroundLuminance) {
          // A channel-wise lower bound also covers saturated red/blue photos;
          // treating their luminance as a neutral gray can understate the veil.
          final neededLinearWhite =
              (minimumBackgroundLuminance - finalLow) / (1 - finalLow);
          lighten = _srgbChannel(neededLinearWhite).clamp(0.0, .75);
        }
      }
      final brightness = dark ? Brightness.dark : Brightness.light;
      var scheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
      );
      // Builtins have curated seeds: no render-thread extraction or unstable
      // image scoring is needed. Only personal photos need image extraction.
      if (values.follow &&
          choice.kind == WallpaperKind.photo &&
          source != null) {
        try {
          scheme = await ColorScheme.fromImageProvider(
            provider: ResizeImage(source, width: 96),
            brightness: brightness,
          ).timeout(const Duration(seconds: 5));
        } on Object catch (error) {
          debugPrint('Wallpaper photo color extraction: $error');
        }
      }
      return WallpaperPalette(
        scheme: scheme.copyWith(
          onSurface: dark ? Colors.white : const Color(0xff161a29),
        ),
        isDark: dark,
        effectiveShade: shade.clamp(0.0, .85),
        effectiveLighten: lighten,
      );
    });

double _linearChannel(double value) => value <= .04045
    ? value / 12.92
    : math.pow((value + .055) / 1.055, 2.4).toDouble();
double _srgbChannel(double value) => value <= .0031308
    ? value * 12.92
    : 1.055 * math.pow(value, 1 / 2.4).toDouble() - .055;
