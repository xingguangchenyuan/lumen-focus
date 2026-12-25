import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/app/theme.dart';
import 'package:lumen_focus/core/ui.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/sounds/providers/sound_provider.dart';
import 'package:lumen_focus/features/sounds/view/sound_sheet.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_catalog.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_provider.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_storage.dart';
import 'package:lumen_focus/features/wallpaper/widgets/builtin_wallpaper_grid.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedSettings extends SettingsNotifier {
  _FixedSettings(this.settings);
  final AppSettings settings;
  @override
  AppSettings build() => settings;
}

class _SilentSounds extends SoundController {
  @override
  SoundState build() => const SoundState();
}

class _PendingSceneSettings extends _FixedSettings {
  _PendingSceneSettings() : super(const AppSettings(noiseMix: {'rain': .55}));

  final firstWrite = Completer<void>();
  int writes = 0;

  @override
  Future<void> update(AppSettings Function(AppSettings) change) async {
    if (++writes == 1) await firstWrite.future;
    state = change(state);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all catalog assets exist and thumbnails are smaller', () {
    expect(builtinWallpapers.length, inInclusiveRange(12, 16));
    for (final wallpaper in builtinWallpapers) {
      final image = File(wallpaper.asset), thumb = File(wallpaper.thumbnail);
      expect(image.existsSync(), true, reason: wallpaper.asset);
      expect(thumb.existsSync(), true, reason: wallpaper.thumbnail);
      expect(thumb.lengthSync(), lessThan(image.lengthSync()));
    }
    for (final sound in soundscapes) {
      final data = File(sound.asset).readAsBytesSync();
      expect(String.fromCharCodes(data.take(4)), 'RIFF');
      expect(data.length, greaterThan(100000));
      expect(ByteData.sublistView(data).getUint32(24, Endian.little), 22050);
    }
  });

  test('forced and automatic themes preserve text contrast on extreme colors', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    for (final mode in ThemeMode.values) {
      for (final value in [
        0xff000000,
        0xff10152d,
        0xff808080,
        0xffeceff2,
        0xffffffff,
        0xffff0000,
        0xff00ff00,
        0xff0000ff,
      ]) {
        for (final shade in [0.0, .18, .6]) {
          final palette = await container.read(
            wallpaperDraftPaletteProvider((
              choice: WallpaperChoice(
                kind: WallpaperKind.solid,
                colors: [value],
              ),
              shade: shade,
              follow: true,
              color: 0xffb8bef7,
              mode: mode,
            )).future,
          );
          if (mode != ThemeMode.system) {
            expect(palette.isDark, mode == ThemeMode.dark);
          }
          var background = Color.alphaBlend(
            Colors.black.withValues(alpha: palette.effectiveShade),
            Color(value),
          );
          background = Color.alphaBlend(
            Colors.white.withValues(alpha: palette.effectiveLighten),
            background,
          );
          final textY = palette.scheme.onSurface.computeLuminance(),
              backY = background.computeLuminance();
          final ratio = textY > backY
              ? (textY + .05) / (backY + .05)
              : (backY + .05) / (textY + .05);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '$mode ${value.toRadixString(16)} shade=$shade contrast=$ratio',
          );
        }
      }
    }
  });

  test('managed photo paths reject traversal and absolute paths', () {
    expect(WallpaperStorage.isManagedPath('wallpapers/photo_123.jpg'), true);
    for (final invalid in [
      '../escape.jpg',
      'wallpapers/../../escape.jpg',
      'C:/temp/test.jpg',
      '/wallpapers/a.jpg',
      'wallpapers/a.gif',
      'wallpapers/a/b.jpg',
    ]) {
      expect(WallpaperStorage.isManagedPath(invalid), false, reason: invalid);
    }
  });

  testWidgets('wallpaper grid fits a 360px phone with 1.3x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: BuiltinWallpaperGrid(
                  selected: builtinWallpapers.first.choice,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Blue hour'), findsOneWidget);
  });

  testWidgets('sound mixer fits a 360px phone with 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            () => _FixedSettings(const AppSettings()),
          ),
          soundProvider.overrideWith(_SilentSounds.new),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.3),
            ),
            child: const Scaffold(body: SoundSheet()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Rain'), findsOneWidget);
  });

  testWidgets('sound scenes save and reapply the current local mix', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      settingsKey: jsonEncode(const AppSettings().toJson()),
    });
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        soundProvider.overrideWith(_SilentSounds.new),
      ],
    );
    addTearDown(container.dispose);
    var feedbackCount = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          theme: lumenTheme(null, false, ThemeMode.light),
          home: AppHapticsScope(
            haptics: AppHaptics(() {
              feedbackCount++;
              return false;
            }),
            child: const Scaffold(body: SoundSheet()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rain'));
    await tester.pumpAndSettle();
    expect(feedbackCount, 1);
    final rainCard = tester.widget<GlassCard>(
      find.widgetWithText(GlassCard, 'Rain'),
    );
    expect(rainCard.selected, isTrue);
    await tester.tap(find.text('Save current mix'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Rainy focus');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save scene'));
    await tester.pumpAndSettle();
    expect(
      container.read(settingsProvider).soundMixPresets.single.name,
      'Rainy focus',
    );
    await tester.tap(find.text('Rain'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).noiseMix['rain'], 0);
    await tester.tap(find.widgetWithText(InputChip, 'Rainy focus'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).noiseMix['rain'], .55);
    await tester.tap(find.byTooltip('Delete sound scene'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).soundMixPresets, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).soundMixPresets.single.mix, {
      'rain': .55,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('scene save is single-flight and keeps the name for retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = _PendingSceneSettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => settings),
          soundProvider.overrideWith(_SilentSounds.new),
        ],
        child: MaterialApp(
          theme: lumenTheme(null, false, ThemeMode.dark),
          home: const Scaffold(body: SoundSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save current mix'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 265);
    addTearDown(tester.view.resetViewInsets);
    final field = find.byType(TextField);
    // The text field counts graphemes, but saved scenes are limited by rune.
    await tester.enterText(field, '${'雨' * 39}🌧️');
    await tester.pump();
    expect(find.text('Shorten the scene name.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save scene'))
          .onPressed,
      isNull,
    );
    await tester.enterText(field, 'Rainy desk');
    // Resizing can move the header into the scrollable part of the sheet.
    tester.view.viewInsets = const FakeViewPadding(bottom: 510);
    await tester.pumpAndSettle();
    expect(find.text('Rainy desk'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 265);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save scene'));
    await tester.tap(find.text('Save scene'));
    await tester.tap(find.text('Save scene'));
    await tester.pump();
    expect(settings.writes, 1);
    expect(find.text('Saving…'), findsOneWidget);
    expect(tester.widget<TextField>(field).enabled, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(field, findsOneWidget);
    settings.firstWrite.completeError(StateError('Storage unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Try again.'), findsOneWidget);
    expect(find.text('Rainy desk'), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save scene'));
    await tester.pumpAndSettle();
    expect(settings.writes, 2);
    expect(field, findsNothing);
    expect(find.widgetWithText(InputChip, 'Rainy desk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
