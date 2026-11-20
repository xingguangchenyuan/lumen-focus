import 'package:material_ui/material_ui.dart';

import '../features/wallpaper/view/wallpaper_layer.dart';

const dawnInk = Color(0xff151c2f);
const nightInk = Color(0xff10182b);
const nightMist = Color(0xfff3f3ff);

ThemeData lumenTheme(WallpaperPalette? palette, bool isBreak, ThemeMode mode) {
  final brightness =
      palette?.brightness ??
      (mode == ThemeMode.light ? Brightness.light : Brightness.dark);
  final dark = brightness == Brightness.dark;
  final fallbackSeed = isBreak
      ? const Color(0xff8ed6c6)
      : const Color(0xffb8bef7);
  final base =
      palette?.scheme ??
      ColorScheme.fromSeed(seedColor: fallbackSeed, brightness: brightness);
  final foreground = palette?.foreground ?? (dark ? nightMist : dawnInk);
  final colors = base.copyWith(
    surface: dark ? nightInk : const Color(0xfff5f3fb),
    onSurface: foreground,
    onSurfaceVariant: dark
        ? Color.lerp(foreground, const Color(0xffc2cae5), .74)
        : const Color(0xff33374e),
  );
  final theme = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: Colors.transparent,
    brightness: brightness,
    fontFamily: 'LumenText',
    visualDensity: VisualDensity.standard,
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      modalBackgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      clipBehavior: Clip.antiAlias,
      dragHandleColor: colors.onSurface.withValues(alpha: .30),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.onSurface.withValues(alpha: dark ? .065 : .055),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.primary),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(
      color: colors.onSurface.withValues(alpha: .14),
      thickness: 1,
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme.apply(
      bodyColor: foreground,
      displayColor: foreground,
    ),
  );
}
