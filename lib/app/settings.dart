import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/timer_limits.dart';
import '../data/providers.dart';

const settingsKey = 'app_settings_v1';
const _unchanged = Object();

enum WallpaperKind { builtin, photo, solid, gradient }

enum AndroidTimerDisplayMode { off, floating, capsule }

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
    this.onboarded = false,
    this.themeMode = ThemeMode.system,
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
  final ThemeMode themeMode;
  final AndroidTimerDisplayMode androidTimerDisplay;
  final WallpaperChoice focusWallpaper, restWallpaper;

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
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<AppSettings> {
  Future<void> _pending = Future.value();

  @override
  AppSettings build() {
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

  Future<void> update(AppSettings Function(AppSettings) change) {
    final next = change(state);
    final preferences = ref.read(preferencesProvider);
    final encoded = jsonEncode(next.toJson());
    state = next;
    final operation = _pending.then((_) async {
      if (!await preferences.setString(settingsKey, encoded)) {
        throw StateError('Cannot persist settings');
      }
    });
    _pending = operation.catchError((Object error) => debugPrint('$error'));
    return operation;
  }
}
