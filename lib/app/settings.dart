import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/timer_limits.dart';
import '../data/providers.dart';

const settingsKey = 'app_settings_v1';
const _unchanged = Object();
const defaultTaskTitle = '光阴之外，宇宙之中';
const defaultFocusTitle = '此刻，只做一件事';
const defaultTaskTitleEnglish = 'Beyond time · in stars';
const defaultFocusTitleEnglish = 'One thing, fully here.';

/// Limits a user-provided display title to one line and 16 display-width units.
/// ASCII characters use half a unit; non-ASCII code points use one.
String normalizeDisplayTitle(String? value, {required String fallback}) {
  final normalized = (value ?? fallback)
      .replaceAll(RegExp(r'[\r\n]+'), ' ')
      .trim();
  final result = StringBuffer();
  var width = 0.0;
  for (final rune in normalized.runes) {
    final nextWidth = rune <= 0x7f ? .5 : 1.0;
    if (width + nextWidth > 16) break;
    result.writeCharCode(rune);
    width += nextWidth;
  }
  final title = result.toString().trim();
  return title.isEmpty ? fallback : title;
}

bool _isWallpaperMode(Object? value) => value == 'monet' || value == 'photo';

String _wallpaperModeFromJson(
  Map<String, dynamic> json,
  String key,
  String legacyKey,
) {
  final value = json[key];
  if (_isWallpaperMode(value)) return value as String;
  final legacy = json[legacyKey];
  return legacy is Map && legacy['kind'] == 'photo' ? 'photo' : 'monet';
}

String _titleSetting(Object? value, String fallback) => value is String
    ? normalizeDisplayTitle(value, fallback: fallback)
    : fallback;

double _boundedNumber(Object? value, double fallback, double min, double max) =>
    value is num ? value.toDouble().clamp(min, max).toDouble() : fallback;

double _migratedBackgroundValue({
  required Map<String, dynamic> json,
  required String key,
  required String legacyKey,
  required double fallback,
  required double min,
  required double max,
}) {
  final current = json[key];
  if (current is num) {
    return _boundedNumber(current, fallback, min, max);
  }
  return _boundedNumber(json[legacyKey], fallback, min, max);
}

enum WallpaperKind { builtin, photo, solid, gradient }

enum GlassQuality { off, standard, ultra }

enum AndroidTimerDisplayMode { off, floating, capsule }

/// A named, device-local mix of ambient sound tracks.
@immutable
class SoundMixPreset {
  static const maxNameLength = 40;

  const SoundMixPreset({
    required this.id,
    required this.name,
    required this.mix,
  });

  final String id;
  final String name;
  final Map<String, double> mix;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'mix': mix};

  factory SoundMixPreset.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final rawMix = json['mix'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 80 ||
        name is! String ||
        name.trim().isEmpty ||
        name.trim().runes.length > maxNameLength ||
        rawMix is! Map<String, dynamic> ||
        rawMix.length > 20 ||
        rawMix.entries.any(
          (entry) =>
              entry.key.length > 60 ||
              entry.value is! num ||
              !((entry.value as num).isFinite) ||
              (entry.value as num) < 0 ||
              (entry.value as num) > 1,
        )) {
      throw const FormatException('Invalid sound mix preset');
    }
    return SoundMixPreset(
      id: id,
      name: name.trim(),
      mix: Map.unmodifiable({
        for (final entry in rawMix.entries)
          entry.key: (entry.value as num).toDouble(),
      }),
    );
  }
}

@immutable
class WallpaperChoice {
  const WallpaperChoice({
    required this.kind,
    this.value = '',
    this.colors = const [],
  });

  final WallpaperKind kind;
  final String value;
  final List<int> colors;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'value': value,
    'colors': colors,
  };

  factory WallpaperChoice.fromJson(Map<String, dynamic> json) {
    final kind = WallpaperKind.values.byName(json['kind'] as String);
    final value = json['value'] as String? ?? '';
    final colors = List<int>.unmodifiable(
      (json['colors'] as List? ?? []).cast<int>(),
    );
    if (value.length > 240 ||
        colors.length > 8 ||
        colors.any((color) => color < 0 || color > 0xffffffff)) {
      throw const FormatException('Invalid wallpaper');
    }
    return WallpaperChoice(kind: kind, value: value, colors: colors);
  }

  @override
  bool operator ==(Object other) =>
      other is WallpaperChoice &&
      other.kind == kind &&
      other.value == value &&
      listEquals(other.colors, colors);

  @override
  int get hashCode => Object.hash(kind, value, Object.hashAll(colors));
}

@immutable
class AppSettings {
  const AppSettings({
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.longBreakEvery = 4,
    this.autoStartBreak = false,
    this.autoStartFocus = false,
    this.strictMode = false,
    this.immersiveWakelock = true,
    this.showSeconds = true,
    this.androidTimerDisplay = AndroidTimerDisplayMode.capsule,
    this.androidTimerDisplayChosen = false,
    this.fontStyle = 'dial',
    this.ringStyle = 'thin',
    this.vibration = true,
    this.tickSound = false,
    this.alertSound = 'bell',
    this.noiseVolume = .65,
    this.whiteNoiseEnabled = false,
    this.noisePauseOnBreak = true,
    this.noiseMix = const {},
    this.soundMixPresets = const [],
    this.onboarded = false,
    this.themeMode = ThemeMode.light,
    this.locale,
    this.focusWallpaper = const WallpaperChoice(
      kind: WallpaperKind.builtin,
      value: 'blue_hour',
    ),
    this.restWallpaper = const WallpaperChoice(
      kind: WallpaperKind.builtin,
      value: 'blue_hour',
    ),
    this.wallpaperBlur = 0,
    this.wallpaperShade = .18,
    this.glassOpacity = 1,
    this.followWallpaper = true,
    this.themeColor = 0xffb8bef7,
    this.titleTask = defaultTaskTitle,
    this.titleFocus = defaultFocusTitle,
    this.backgroundFocusMode = 'monet',
    this.backgroundRestMode = 'monet',
    this.backgroundVisibilityFocus = 0,
    this.backgroundVisibilityRest = 0,
    this.backgroundBlurFocus = 0,
    this.backgroundBlurRest = 0,
    this.backgroundDimFocus = 0,
    this.backgroundDimRest = 0,
    this.monetFlow = true,
    this.glassQuality = GlassQuality.standard,
    this.glassStrength = 1,
  });

  final int focusMinutes,
      shortBreakMinutes,
      longBreakMinutes,
      longBreakEvery,
      themeColor;
  final bool autoStartBreak,
      autoStartFocus,
      strictMode,
      immersiveWakelock,
      showSeconds,
      vibration,
      tickSound,
      whiteNoiseEnabled,
      noisePauseOnBreak,
      onboarded,
      followWallpaper,
      androidTimerDisplayChosen;
  final String fontStyle, ringStyle, alertSound;
  final String? locale;
  final double noiseVolume, wallpaperBlur, wallpaperShade, glassOpacity;
  final Map<String, double> noiseMix;
  final List<SoundMixPreset> soundMixPresets;
  final ThemeMode themeMode;
  final AndroidTimerDisplayMode androidTimerDisplay;
  final WallpaperChoice focusWallpaper, restWallpaper;
  final String titleTask, titleFocus, backgroundFocusMode, backgroundRestMode;
  final double backgroundVisibilityFocus,
      backgroundVisibilityRest,
      backgroundBlurFocus,
      backgroundBlurRest,
      backgroundDimFocus,
      backgroundDimRest,
      glassStrength;
  final bool monetFlow;
  final GlassQuality glassQuality;

  bool showsPhoto({required bool isBreak}) =>
      (isBreak ? backgroundRestMode : backgroundFocusMode) == 'photo' &&
      (isBreak ? restWallpaper : focusWallpaper).kind == WallpaperKind.photo &&
      (isBreak ? backgroundVisibilityRest : backgroundVisibilityFocus) > 0;

  AppSettings copyWith({
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? longBreakEvery,
    bool? autoStartBreak,
    bool? autoStartFocus,
    bool? strictMode,
    bool? immersiveWakelock,
    bool? showSeconds,
    AndroidTimerDisplayMode? androidTimerDisplay,
    bool? androidTimerDisplayChosen,
    String? fontStyle,
    String? ringStyle,
    bool? vibration,
    bool? tickSound,
    String? alertSound,
    double? noiseVolume,
    bool? whiteNoiseEnabled,
    bool? noisePauseOnBreak,
    Map<String, double>? noiseMix,
    List<SoundMixPreset>? soundMixPresets,
    bool? onboarded,
    ThemeMode? themeMode,
    Object? locale = _unchanged,
    WallpaperChoice? focusWallpaper,
    WallpaperChoice? restWallpaper,
    double? wallpaperBlur,
    double? wallpaperShade,
    double? glassOpacity,
    bool? followWallpaper,
    int? themeColor,
    String? titleTask,
    String? titleFocus,
    String? backgroundFocusMode,
    String? backgroundRestMode,
    double? backgroundVisibilityFocus,
    double? backgroundVisibilityRest,
    double? backgroundBlurFocus,
    double? backgroundBlurRest,
    double? backgroundDimFocus,
    double? backgroundDimRest,
    bool? monetFlow,
    GlassQuality? glassQuality,
    double? glassStrength,
  }) => AppSettings(
    focusMinutes: focusMinutes ?? this.focusMinutes,
    shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
    longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
    longBreakEvery: longBreakEvery ?? this.longBreakEvery,
    autoStartBreak: autoStartBreak ?? this.autoStartBreak,
    autoStartFocus: autoStartFocus ?? this.autoStartFocus,
    strictMode: strictMode ?? this.strictMode,
    immersiveWakelock: immersiveWakelock ?? this.immersiveWakelock,
    showSeconds: showSeconds ?? this.showSeconds,
    androidTimerDisplay: androidTimerDisplay ?? this.androidTimerDisplay,
    androidTimerDisplayChosen:
        androidTimerDisplayChosen ?? this.androidTimerDisplayChosen,
    fontStyle: fontStyle ?? this.fontStyle,
    ringStyle: ringStyle ?? this.ringStyle,
    vibration: vibration ?? this.vibration,
    tickSound: tickSound ?? this.tickSound,
    alertSound: alertSound ?? this.alertSound,
    noiseVolume: noiseVolume ?? this.noiseVolume,
    whiteNoiseEnabled: whiteNoiseEnabled ?? this.whiteNoiseEnabled,
    noisePauseOnBreak: noisePauseOnBreak ?? this.noisePauseOnBreak,
    noiseMix: noiseMix == null ? this.noiseMix : Map.unmodifiable(noiseMix),
    soundMixPresets: soundMixPresets == null
        ? this.soundMixPresets
        : List.unmodifiable(soundMixPresets.take(6)),
    onboarded: onboarded ?? this.onboarded,
    themeMode: themeMode ?? this.themeMode,
    locale: identical(locale, _unchanged) ? this.locale : locale as String?,
    focusWallpaper: focusWallpaper ?? this.focusWallpaper,
    restWallpaper: restWallpaper ?? this.restWallpaper,
    wallpaperBlur: wallpaperBlur ?? this.wallpaperBlur,
    wallpaperShade: wallpaperShade ?? this.wallpaperShade,
    glassOpacity: glassOpacity ?? this.glassOpacity,
    followWallpaper: followWallpaper ?? this.followWallpaper,
    themeColor: themeColor ?? this.themeColor,
    titleTask: titleTask == null
        ? this.titleTask
        : normalizeDisplayTitle(titleTask, fallback: defaultTaskTitle),
    titleFocus: titleFocus == null
        ? this.titleFocus
        : normalizeDisplayTitle(titleFocus, fallback: defaultFocusTitle),
    backgroundFocusMode: _isWallpaperMode(backgroundFocusMode)
        ? backgroundFocusMode as String
        : this.backgroundFocusMode,
    backgroundRestMode: _isWallpaperMode(backgroundRestMode)
        ? backgroundRestMode as String
        : this.backgroundRestMode,
    backgroundVisibilityFocus: backgroundVisibilityFocus == null
        ? this.backgroundVisibilityFocus
        : backgroundVisibilityFocus.clamp(0, 1).toDouble(),
    backgroundVisibilityRest: backgroundVisibilityRest == null
        ? this.backgroundVisibilityRest
        : backgroundVisibilityRest.clamp(0, 1).toDouble(),
    backgroundBlurFocus: backgroundBlurFocus == null
        ? this.backgroundBlurFocus
        : backgroundBlurFocus.clamp(0, 20).toDouble(),
    backgroundBlurRest: backgroundBlurRest == null
        ? this.backgroundBlurRest
        : backgroundBlurRest.clamp(0, 20).toDouble(),
    backgroundDimFocus: backgroundDimFocus == null
        ? this.backgroundDimFocus
        : backgroundDimFocus.clamp(0, .6).toDouble(),
    backgroundDimRest: backgroundDimRest == null
        ? this.backgroundDimRest
        : backgroundDimRest.clamp(0, .6).toDouble(),
    monetFlow: monetFlow ?? this.monetFlow,
    glassQuality: glassQuality ?? this.glassQuality,
    glassStrength: glassStrength == null
        ? this.glassStrength
        : glassStrength.clamp(.2, 1).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'focusMinutes': focusMinutes,
    'shortBreakMinutes': shortBreakMinutes,
    'longBreakMinutes': longBreakMinutes,
    'longBreakEvery': longBreakEvery,
    'autoStartBreak': autoStartBreak,
    'autoStartFocus': autoStartFocus,
    'strictMode': strictMode,
    'immersiveWakelock': immersiveWakelock,
    'showSeconds': showSeconds,
    'androidTimerDisplay': androidTimerDisplay.name,
    'androidTimerDisplayChosen': androidTimerDisplayChosen,
    'fontStyle': fontStyle,
    'ringStyle': ringStyle,
    'vibration': vibration,
    'tickSound': tickSound,
    'alertSound': alertSound,
    'noiseVolume': noiseVolume,
    'whiteNoiseEnabled': whiteNoiseEnabled,
    'noisePauseOnBreak': noisePauseOnBreak,
    'noiseMix': noiseMix,
    'soundMixPresets': [for (final preset in soundMixPresets) preset.toJson()],
    'onboarded': onboarded,
    'themeMode': themeMode.name,
    'locale': locale,
    'focusWallpaper': focusWallpaper.toJson(),
    'restWallpaper': restWallpaper.toJson(),
    'wallpaperBlur': wallpaperBlur,
    'wallpaperShade': wallpaperShade,
    'glassOpacity': glassOpacity,
    'followWallpaper': followWallpaper,
    'themeColor': themeColor,
    'titleTask': titleTask,
    'titleFocus': titleFocus,
    'backgroundFocusMode': backgroundFocusMode,
    'backgroundRestMode': backgroundRestMode,
    'backgroundVisibilityFocus': backgroundVisibilityFocus,
    'backgroundVisibilityRest': backgroundVisibilityRest,
    'backgroundBlurFocus': backgroundBlurFocus,
    'backgroundBlurRest': backgroundBlurRest,
    'backgroundDimFocus': backgroundDimFocus,
    'backgroundDimRest': backgroundDimRest,
    'monetFlow': monetFlow,
    'glassQuality': glassQuality.name,
    'glassStrength': glassStrength,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    int intSetting(String key, int fallback, int min, int max) =>
        (json[key] as int? ?? fallback).clamp(min, max);
    double doubleSetting(String key, double fallback, double min, double max) =>
        (json[key] as num? ?? fallback).toDouble().clamp(min, max);
    final voice = json['alertSound'] as String? ?? 'bell';
    final savedLocale = json['locale'] as String?;
    // Installs from before the default changed only ever stored the old implicit
    // "off", which cannot be told apart from a deliberate choice. Treat any
    // unstamped "off" as "never chosen" once, so it becomes the new default;
    // every later explicit selection is stamped and therefore respected.
    final displayChosen = json['androidTimerDisplayChosen'] == true;
    // byName throws on an unknown value; a stale or hand-edited backup must not
    // take the whole settings load down with it.
    final savedDisplay = AndroidTimerDisplayMode.values
        .where((mode) => mode.name == json['androidTimerDisplay'])
        .firstOrNull;
    final displayMode = savedDisplay == null
        ? AndroidTimerDisplayMode.capsule
        : (!displayChosen && savedDisplay == AndroidTimerDisplayMode.off
              ? AndroidTimerDisplayMode.capsule
              : savedDisplay);
    final mix = (json['noiseMix'] as Map<String, dynamic>? ?? {}).entries.take(
      20,
    );
    final rawPresets = json['soundMixPresets'];
    final soundMixPresets = <SoundMixPreset>[];
    if (rawPresets is List) {
      for (final rawPreset in rawPresets.take(6)) {
        if (rawPreset is! Map<String, dynamic>) continue;
        try {
          soundMixPresets.add(SoundMixPreset.fromJson(rawPreset));
        } on FormatException {
          // Corrupt optional presets should not reset unrelated preferences.
        }
      }
    }
    final focusBackgroundMode = _wallpaperModeFromJson(
      json,
      'backgroundFocusMode',
      'focusWallpaper',
    );
    final restBackgroundMode = _wallpaperModeFromJson(
      json,
      'backgroundRestMode',
      'restWallpaper',
    );
    const defaults = AppSettings();
    return defaults.copyWith(
      focusMinutes: intSetting(
        'focusMinutes',
        25,
        minTimerMinutes,
        maxFocusMinutes,
      ),
      shortBreakMinutes: intSetting('shortBreakMinutes', 5, 1, 60),
      longBreakMinutes: intSetting('longBreakMinutes', 15, 1, 120),
      longBreakEvery: intSetting('longBreakEvery', 4, 1, 12),
      autoStartBreak: json['autoStartBreak'] as bool?,
      autoStartFocus: json['autoStartFocus'] as bool?,
      strictMode: json['strictMode'] as bool?,
      immersiveWakelock: json['immersiveWakelock'] as bool?,
      showSeconds: json['showSeconds'] as bool?,
      androidTimerDisplay: displayMode,
      androidTimerDisplayChosen: displayChosen,
      fontStyle: json['fontStyle'] as String?,
      ringStyle: json['ringStyle'] as String?,
      vibration: json['vibration'] as bool?,
      tickSound: json['tickSound'] as bool?,
      alertSound: voice,
      noiseVolume: doubleSetting('noiseVolume', .65, 0, 1),
      whiteNoiseEnabled: json['whiteNoiseEnabled'] as bool?,
      noisePauseOnBreak: json['noisePauseOnBreak'] as bool?,
      noiseMix: {
        for (final entry in mix)
          entry.key: (entry.value as num).toDouble().clamp(0, 1),
      },
      soundMixPresets: soundMixPresets,
      onboarded: json['onboarded'] as bool?,
      themeMode: ThemeMode.values.byName(
        json['themeMode'] as String? ?? 'system',
      ),
      locale: {'zh', 'en'}.contains(savedLocale) ? savedLocale : null,
      focusWallpaper: json['focusWallpaper'] == null
          ? null
          : WallpaperChoice.fromJson(
              json['focusWallpaper'] as Map<String, dynamic>,
            ),
      restWallpaper: json['restWallpaper'] == null
          ? null
          : WallpaperChoice.fromJson(
              json['restWallpaper'] as Map<String, dynamic>,
            ),
      wallpaperBlur: doubleSetting('wallpaperBlur', 0, 0, 20),
      wallpaperShade: doubleSetting('wallpaperShade', .18, 0, .6),
      glassOpacity: doubleSetting('glassOpacity', 1, .2, 1),
      followWallpaper: json['followWallpaper'] as bool?,
      themeColor: intSetting('themeColor', 0xffb8bef7, 0, 0xffffffff),
      titleTask: _titleSetting(json['titleTask'], defaultTaskTitle),
      titleFocus: _titleSetting(json['titleFocus'], defaultFocusTitle),
      backgroundFocusMode: focusBackgroundMode,
      backgroundRestMode: restBackgroundMode,
      backgroundVisibilityFocus: _migratedBackgroundValue(
        json: json,
        key: 'backgroundVisibilityFocus',
        legacyKey: 'focusWallpaperVisibility',
        fallback: focusBackgroundMode == 'photo' ? 1 : 0,
        min: 0,
        max: 1,
      ),
      backgroundVisibilityRest: _migratedBackgroundValue(
        json: json,
        key: 'backgroundVisibilityRest',
        legacyKey: 'restWallpaperVisibility',
        fallback: restBackgroundMode == 'photo' ? 1 : 0,
        min: 0,
        max: 1,
      ),
      backgroundBlurFocus: _migratedBackgroundValue(
        json: json,
        key: 'backgroundBlurFocus',
        legacyKey: 'wallpaperBlur',
        fallback: 0,
        min: 0,
        max: 20,
      ),
      backgroundBlurRest: _migratedBackgroundValue(
        json: json,
        key: 'backgroundBlurRest',
        legacyKey: 'wallpaperBlur',
        fallback: 0,
        min: 0,
        max: 20,
      ),
      backgroundDimFocus: _migratedBackgroundValue(
        json: json,
        key: 'backgroundDimFocus',
        legacyKey: 'wallpaperShade',
        fallback: 0,
        min: 0,
        max: .6,
      ),
      backgroundDimRest: _migratedBackgroundValue(
        json: json,
        key: 'backgroundDimRest',
        legacyKey: 'wallpaperShade',
        fallback: 0,
        min: 0,
        max: .6,
      ),
      monetFlow: json['monetFlow'] as bool?,
      glassQuality: GlassQuality.values
          .where((quality) => quality.name == json['glassQuality'])
          .firstOrNull,
      glassStrength: _migratedBackgroundValue(
        json: json,
        key: 'glassStrength',
        legacyKey: 'glassOpacity',
        fallback: 1,
        min: .2,
        max: 1,
      ),
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// Read-only title bridge used by presentation widgets that can also be
/// mounted in isolated tests without the full preferences bootstrap.
final taskTitleProvider = Provider<String>((ref) {
  try {
    return ref.watch(settingsProvider).titleTask;
  } on Object {
    return defaultTaskTitle;
  }
});

class SettingsNotifier extends Notifier<AppSettings> {
  Future<void> _pending = Future.value();
  AppSettings? _lastSaved;

  @override
  AppSettings build() {
    _lastSaved = null;
    final encoded = ref.watch(preferencesProvider).getString(settingsKey);
    if (encoded != null) {
      try {
        return AppSettings.fromJson(
          jsonDecode(encoded) as Map<String, dynamic>,
        );
      } on Object catch (error) {
        debugPrint('Cannot restore settings: $error');
      }
    }
    return const AppSettings();
  }

  /// Apply immediately for responsive controls. A queued change may be
  /// replayed on the last committed settings if an earlier write fails.
  Future<void> update(AppSettings Function(AppSettings) change) {
    final previous = state;
    final next = change(previous);
    final preferences = ref.read(preferencesProvider);
    _lastSaved ??= previous;
    final operation = _pending.then((_) async {
      final saved = _lastSaved ?? previous;
      try {
        final current = identical(saved, previous) ? next : change(saved);
        final encoded = jsonEncode(current.toJson());
        if (!await preferences.setString(settingsKey, encoded)) {
          throw StateError('Cannot persist settings');
        }
        _lastSaved = current;
      } finally {
        // A later queued snapshot may already be visible in the controls.
        if (ref.mounted &&
            identical(state, next) &&
            !identical(next, _lastSaved)) {
          state = _lastSaved ?? saved;
        }
      }
    });
    _pending = operation.catchError((Object error) => debugPrint('$error'));
    state = next;
    return operation;
  }
}
