import 'package:material_ui/material_ui.dart';

const dawnInk = Color(0xff2b2a26);
const nightInk = Color(0xff1f1d1a);
const nightMist = Color(0xfff4efe6);

@immutable
class LumenTokens extends ThemeExtension<LumenTokens> {
  const LumenTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.line,
    required this.shadow,
    required this.accent,
    required this.accentText,
    required this.accentSoft,
    required this.onAccent,
    required this.rest,
    required this.restText,
    required this.restSoft,
    required this.onRest,
    required this.danger,
    required this.dangerSoft,
    required this.glass,
    required this.glassBorder,
    required this.scrim,
    required this.ambientPeach,
    required this.ambientSand,
    required this.ambientMist,
    required this.ambientLilac,
    required this.ambientSage,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color ink;
  final Color muted;
  final Color faint;
  final Color line;
  final Color shadow;
  final Color accent;
  final Color accentText;
  final Color accentSoft;
  final Color onAccent;
  final Color rest;
  final Color restText;
  final Color restSoft;
  final Color onRest;
  final Color danger;
  final Color dangerSoft;
  final Color glass;
  final Color glassBorder;
  final Color scrim;
  final Color ambientPeach;
  final Color ambientSand;
  final Color ambientMist;
  final Color ambientLilac;
  final Color ambientSage;

  static LumenTokens? maybeOf(BuildContext context) =>
      Theme.of(context).extension<LumenTokens>();

  static const light = LumenTokens(
    canvas: Color(0xfffaf8f2),
    surface: Color(0xfffffdf8),
    surfaceMuted: Color(0xfff4f0e7),
    ink: Color(0xff2b2a26),
    muted: Color(0xff5b564c),
    faint: Color(0x1f2b2a26),
    line: Color(0x1a2b2a26),
    shadow: Color(0x142b2a26),
    accent: Color(0xffd97757),
    accentText: Color(0xff8f4027),
    accentSoft: Color(0xfff6d9cc),
    onAccent: nightInk,
    rest: Color(0xff8fafc7),
    restText: Color(0xff345771),
    restSoft: Color(0xffdce7ef),
    onRest: Color(0xff2b2a26),
    danger: Color(0xff97392d),
    dangerSoft: Color(0xfff5d6d1),
    glass: Color(0xdcfffdf8),
    glassBorder: Color(0x8cffffff),
    scrim: Color(0x592b2a26),
    ambientPeach: Color(0xfff3d9c9),
    ambientSand: Color(0xffede4d3),
    ambientMist: Color(0xffdce6e4),
    ambientLilac: Color(0xffe3d9e8),
    ambientSage: Color(0xffd7e0d2),
  );

  static const dark = LumenTokens(
    canvas: Color(0xff1f1d1a),
    surface: Color(0xff2a2723),
    surfaceMuted: Color(0xff24211e),
    ink: Color(0xfff4efe6),
    muted: Color(0xffc7c0b4),
    faint: Color(0x1ff4efe6),
    line: Color(0x1af4efe6),
    shadow: Color(0x4d000000),
    accent: Color(0xffe08a6a),
    accentText: Color(0xfff6ac8c),
    accentSoft: Color(0xff4a3128),
    onAccent: Color(0xff1f1d1a),
    rest: Color(0xff9bb8cc),
    restText: Color(0xffb7d4e8),
    restSoft: Color(0xff2c3b45),
    onRest: Color(0xff1f1d1a),
    danger: Color(0xfff9a393),
    dangerSoft: Color(0xff4a2a27),
    glass: Color(0xdc2a2723),
    glassBorder: Color(0x1affffff),
    scrim: Color(0x8c000000),
    ambientPeach: Color(0xff3a2e28),
    ambientSand: Color(0xff3a332b),
    ambientMist: Color(0xff2e3a3a),
    ambientLilac: Color(0xff3a3340),
    ambientSage: Color(0xff2f3a31),
  );

  ColorScheme get colorScheme {
    final dark = canvas == LumenTokens.dark.canvas;
    return ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accentSoft,
      onPrimaryContainer: ink,
      secondary: rest,
      onSecondary: onRest,
      secondaryContainer: restSoft,
      onSecondaryContainer: ink,
      error: danger,
      onError: dark ? nightInk : Colors.white,
      errorContainer: dangerSoft,
      onErrorContainer: ink,
      surface: surface,
      onSurface: ink,
      surfaceContainerHighest: surfaceMuted,
      onSurfaceVariant: muted,
      outline: ink.withValues(alpha: .18),
      outlineVariant: line,
      shadow: shadow,
      scrim: scrim,
      inverseSurface: dark
          ? LumenTokens.light.surface
          : LumenTokens.dark.surface,
      onInverseSurface: dark ? dawnInk : nightMist,
      inversePrimary: dark
          ? LumenTokens.light.accentText
          : LumenTokens.dark.accentText,
    );
  }

  @override
  LumenTokens copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? ink,
    Color? muted,
    Color? faint,
    Color? line,
    Color? shadow,
    Color? accent,
    Color? accentText,
    Color? accentSoft,
    Color? onAccent,
    Color? rest,
    Color? restText,
    Color? restSoft,
    Color? onRest,
    Color? danger,
    Color? dangerSoft,
    Color? glass,
    Color? glassBorder,
    Color? scrim,
    Color? ambientPeach,
    Color? ambientSand,
    Color? ambientMist,
    Color? ambientLilac,
    Color? ambientSage,
  }) => LumenTokens(
    canvas: canvas ?? this.canvas,
    surface: surface ?? this.surface,
    surfaceMuted: surfaceMuted ?? this.surfaceMuted,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    faint: faint ?? this.faint,
    line: line ?? this.line,
    shadow: shadow ?? this.shadow,
    accent: accent ?? this.accent,
    accentText: accentText ?? this.accentText,
    accentSoft: accentSoft ?? this.accentSoft,
    onAccent: onAccent ?? this.onAccent,
    rest: rest ?? this.rest,
    restText: restText ?? this.restText,
    restSoft: restSoft ?? this.restSoft,
    onRest: onRest ?? this.onRest,
    danger: danger ?? this.danger,
    dangerSoft: dangerSoft ?? this.dangerSoft,
    glass: glass ?? this.glass,
    glassBorder: glassBorder ?? this.glassBorder,
    scrim: scrim ?? this.scrim,
    ambientPeach: ambientPeach ?? this.ambientPeach,
    ambientSand: ambientSand ?? this.ambientSand,
    ambientMist: ambientMist ?? this.ambientMist,
    ambientLilac: ambientLilac ?? this.ambientLilac,
    ambientSage: ambientSage ?? this.ambientSage,
  );

  @override
  LumenTokens lerp(ThemeExtension<LumenTokens>? other, double t) {
    if (other is! LumenTokens) return this;
    return LumenTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      faint: Color.lerp(faint, other.faint, t)!,
      line: Color.lerp(line, other.line, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      rest: Color.lerp(rest, other.rest, t)!,
      restText: Color.lerp(restText, other.restText, t)!,
      restSoft: Color.lerp(restSoft, other.restSoft, t)!,
      onRest: Color.lerp(onRest, other.onRest, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      glass: Color.lerp(glass, other.glass, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      ambientPeach: Color.lerp(ambientPeach, other.ambientPeach, t)!,
      ambientSand: Color.lerp(ambientSand, other.ambientSand, t)!,
      ambientMist: Color.lerp(ambientMist, other.ambientMist, t)!,
      ambientLilac: Color.lerp(ambientLilac, other.ambientLilac, t)!,
      ambientSage: Color.lerp(ambientSage, other.ambientSage, t)!,
    );
  }
}

extension LumenTokenContext on BuildContext {
  LumenTokens get lumen =>
      LumenTokens.maybeOf(this) ??
      (Theme.of(this).brightness == Brightness.dark
          ? LumenTokens.dark
          : LumenTokens.light);
}
