import 'package:material_ui/material_ui.dart';

import '../features/wallpaper/view/wallpaper_layer.dart';
import 'lumen_tokens.dart';

export 'lumen_tokens.dart';

ThemeData lumenTheme(WallpaperPalette? palette, bool isBreak, ThemeMode mode) {
  final brightness = mode == ThemeMode.dark
      ? Brightness.dark
      : Brightness.light;
  final dark = brightness == Brightness.dark;
  final tokens = dark ? LumenTokens.dark : LumenTokens.light;
  final foreground = tokens.ink;
  final colors = tokens.colorScheme;
  final sansStack = const ['LumenText', 'Instrument Sans', 'sans-serif'];
  final displaySerifStack = const [
    'Noto Serif CJK SC',
    'Noto Serif SC',
    'Source Han Serif SC',
    'SimSun',
    'serif',
  ];
  TextStyle serif(double size, double height) => TextStyle(
    fontFamily: 'LumenSerif',
    fontFamilyFallback: displaySerifStack,
    fontSize: size,
    height: height,
    color: foreground,
    fontWeight: FontWeight.w400,
  );
  TextStyle body(double size, double height, FontWeight weight) => TextStyle(
    fontFamily: 'LumenText',
    fontFamilyFallback: sansStack,
    fontSize: size,
    height: height,
    color: foreground,
    fontWeight: weight,
  );

  final disabledFill = Color.alphaBlend(tokens.faint, tokens.surface);
  final theme = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: tokens.canvas,
    brightness: brightness,
    fontFamily: 'LumenText',
    fontFamilyFallback: sansStack,
    extensions: [tokens],
    visualDensity: VisualDensity.standard,
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        disabledForegroundColor: tokens.muted,
        disabledBackgroundColor: disabledFill,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: tokens.accentText,
        disabledForegroundColor: tokens.muted,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: tokens.accentText,
        disabledForegroundColor: tokens.muted,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: tokens.surfaceMuted,
      selectedColor: tokens.accentSoft,
      secondarySelectedColor: tokens.accentSoft,
      disabledColor: disabledFill,
      checkmarkColor: tokens.accentText,
      labelStyle: body(14, 1.43, FontWeight.w500).copyWith(
        color: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return tokens.muted;
          if (states.contains(WidgetState.selected)) return tokens.accentText;
          return tokens.ink;
        }),
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color:
              states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? tokens.accentText.withValues(alpha: .55)
              : tokens.line,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: ListTileThemeData(
      selectedColor: tokens.accentText,
      selectedTileColor: tokens.accentSoft,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    datePickerTheme: DatePickerThemeData(
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? tokens.onAccent
            : tokens.accentText,
      ),
      todayBorder: BorderSide(color: tokens.accentText),
    ),
    popupMenuTheme: PopupMenuThemeData(
      // Keep overflow menus in the same soft, floating layer as LumenGlass
      // controls while retaining a solid enough surface for readable labels.
      color: tokens.glass,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: tokens.glassBorder),
      ),
      menuPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      elevation: 12,
      shadowColor: tokens.shadow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final disabled = states.contains(WidgetState.disabled);
        return body(
          14,
          1.43,
          FontWeight.w500,
        ).copyWith(color: disabled ? tokens.muted : foreground);
      }),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      modalBackgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      dragHandleColor: colors.onSurface.withValues(alpha: .30),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.surfaceMuted,
      hintStyle: TextStyle(color: tokens.muted),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? tokens.danger
              : states.contains(WidgetState.focused)
              ? tokens.accentText
              : tokens.muted,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: tokens.accentText),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(
      color: colors.onSurface.withValues(alpha: .10),
      thickness: 1,
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme
        .apply(bodyColor: foreground, displayColor: foreground)
        .copyWith(
          displayLarge: serif(40, 1.25),
          headlineLarge: serif(32, 1.25),
          headlineMedium: serif(28, 1.29),
          headlineSmall: serif(24, 1.33),
          titleLarge: body(20, 1.4, FontWeight.w600),
          bodyLarge: body(16, 1.5, FontWeight.w400),
          bodyMedium: body(14, 1.43, FontWeight.w400),
        ),
    primaryTextTheme: theme.primaryTextTheme.apply(
      fontFamily: 'LumenText',
      bodyColor: foreground,
      displayColor: foreground,
    ),
  );
}
