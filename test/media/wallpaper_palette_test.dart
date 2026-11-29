import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;

import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_catalog.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_provider.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_storage.dart';

class _MutableSettings extends SettingsNotifier {
  _MutableSettings(this.initial);
  final AppSettings initial;

  @override
  AppSettings build() => initial;

  void replace(AppSettings settings) => state = settings;
}

class _ControlledStorage extends WallpaperStorage {
  final pending = <String, Completer<PreparedWallpaper>>{};
  bool fail = false;

  @override
  Future<PreparedWallpaper> prepare(
    WallpaperChoice choice, {
    required int width,
    required double blur,
  }) async {
    if (fail) throw StateError('Temporary image preparation failure');
    return pending[choice.value]?.future ?? prepared();
  }
}

PreparedWallpaper prepared() => const PreparedWallpaper(
  image: AssetImage('unused-in-palette-test.jpg'),
  source: AssetImage('unused-in-palette-test.jpg'),
  regionLuminances: [.1, .2],
);

WallpaperPaletteRequest request(WallpaperChoice choice, {bool follow = true}) =>
    (
      choice: choice,
      shade: .18,
      follow: follow,
      color: 0xffdc6688,
      mode: ThemeMode.dark,
    );

Color primary(Color seed) =>
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).primary;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'failed image preparations are evicted so selecting again retries',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var loads = 0;
      final choice = builtinWallpapers.first.choice;
      rootBundle.evict(builtinWallpapers.first.asset);
      messenger.setMockMessageHandler('flutter/assets', (_) async {
        loads++;
        return null;
      });
      addTearDown(
        () => messenger.setMockMessageHandler('flutter/assets', null),
      );
      final storage = WallpaperStorage();
      final first = storage.prepare(choice, width: 720, blur: 0);
      await expectLater(first, throwsA(isA<FlutterError>()));
      final second = storage.prepare(choice, width: 720, blur: 0);
      await expectLater(second, throwsA(isA<FlutterError>()));
      expect(identical(first, second), isFalse);
      expect(loads, 2);
    },
  );

  testWidgets('personal photo colors still extract and change between photos', (
    tester,
  ) async {
    final storage = _ControlledStorage();
    final container = ProviderContainer(
      overrides: [wallpaperStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    for (final color in [0xffee2222, 0xff22bb44, 0xff2244ee]) {
      final value = Color(color);
      final image = img.Image(width: 12, height: 12)
        ..clear(
          img.ColorRgb8(
            (value.r * 255).round(),
            (value.g * 255).round(),
            (value.b * 255).round(),
          ),
        );
      final source = MemoryImage(Uint8List.fromList(img.encodePng(image)));
      final name = 'wallpapers/photo_$color.png';
      storage.pending[name] = Completer<PreparedWallpaper>()
        ..complete(
          PreparedWallpaper(
            image: source,
            source: source,
            regionLuminances: [.1, .2],
          ),
        );
      final palette = await tester.runAsync(
        () => container.read(
          wallpaperDraftPaletteProvider(
            request(WallpaperChoice(kind: WallpaperKind.photo, value: name)),
          ).future,
        ),
      );
      expect(palette!.scheme.primary, primary(value));
    }
  });

  testWidgets('unreadable photo extraction uses a current safe fallback', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        wallpaperStorageProvider.overrideWithValue(_ControlledStorage()),
      ],
    );
    addTearDown(container.dispose);
    final palette = await tester.runAsync(
      () => container.read(
        wallpaperDraftPaletteProvider(
          request(
            const WallpaperChoice(
              kind: WallpaperKind.photo,
              value: 'wallpapers/photo_missing.jpg',
            ),
          ),
        ).future,
      ),
    );
    expect(palette!.scheme.primary, primary(builtinWallpapers.first.seed));
  });

  test('builtin palettes use their own deterministic wallpaper seed', () async {
    final container = ProviderContainer(
      overrides: [
        wallpaperStorageProvider.overrideWithValue(_ControlledStorage()),
      ],
    );
    addTearDown(container.dispose);
    for (final wallpaper in builtinWallpapers) {
      final palette = await container.read(
        wallpaperDraftPaletteProvider(request(wallpaper.choice)).future,
      );
      expect(
        palette.scheme.primary,
        primary(wallpaper.seed),
        reason: wallpaper.id,
      );
    }
  });

  test(
    'failed wallpaper preparation does not retain the previous green theme',
    () async {
      final storage = _ControlledStorage();
      const green = WallpaperChoice(
        kind: WallpaperKind.solid,
        colors: [0xff00aa44],
      );
      final blue = builtinWallpaper('blue_hour');
      const settings = AppSettings(
        focusWallpaper: green,
        themeMode: ThemeMode.dark,
      );
      final container = ProviderContainer(
        overrides: [
          settingsProvider.overrideWith(() => _MutableSettings(settings)),
          wallpaperStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        wallpaperPaletteProvider(false),
        (_, _) {},
      );
      addTearDown(subscription.close);
      final oldPalette = await container.read(
        wallpaperPaletteProvider(false).future,
      );
      storage.fail = true;
      (container.read(settingsProvider.notifier) as _MutableSettings).replace(
        settings.copyWith(focusWallpaper: blue.choice),
      );
      final next = await container.read(wallpaperPaletteProvider(false).future);
      expect(next.scheme.primary, primary(blue.seed));
      expect(next.scheme.primary, isNot(oldPalette.scheme.primary));
      expect(container.read(wallpaperPaletteProvider(false)).hasError, isFalse);
    },
  );

  test('fixed theme color survives wallpaper preparation failure', () async {
    final container = ProviderContainer(
      overrides: [
        wallpaperStorageProvider.overrideWithValue(
          _ControlledStorage()..fail = true,
        ),
      ],
    );
    addTearDown(container.dispose);
    final palette = await container.read(
      wallpaperDraftPaletteProvider(
        request(builtinWallpapers.first.choice, follow: false),
      ).future,
    );
    expect(palette.scheme.primary, primary(const Color(0xffdc6688)));
  });

  testWidgets(
    'stalled wallpaper preparation falls back instead of waiting forever',
    (tester) async {
      final storage = _ControlledStorage();
      final blue = builtinWallpaper('blue_hour');
      storage.pending[blue.id] = Completer<PreparedWallpaper>();
      final container = ProviderContainer(
        overrides: [wallpaperStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      final future = container.read(
        wallpaperDraftPaletteProvider(request(blue.choice)).future,
      );
      await tester.pump(const Duration(seconds: 6));
      expect((await future).scheme.primary, primary(blue.seed));
      storage.pending[blue.id]!.complete(prepared());
      await tester.pump();
    },
  );

  test(
    'late old wallpaper cannot overwrite a newer selection or the other phase',
    () async {
      final storage = _ControlledStorage();
      final green = builtinWallpaper('forest_light');
      final blue = builtinWallpaper('blue_hour');
      final late = Completer<PreparedWallpaper>();
      storage.pending[green.id] = late;
      final settings = AppSettings(
        focusWallpaper: green.choice,
        restWallpaper: const WallpaperChoice(
          kind: WallpaperKind.solid,
          colors: [0xffee7755],
        ),
        themeMode: ThemeMode.dark,
      );
      final container = ProviderContainer(
        overrides: [
          settingsProvider.overrideWith(() => _MutableSettings(settings)),
          wallpaperStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        wallpaperPaletteProvider(false),
        (_, _) {},
      );
      addTearDown(subscription.close);
      container.read(wallpaperPaletteProvider(false));
      (container.read(settingsProvider.notifier) as _MutableSettings).replace(
        settings.copyWith(focusWallpaper: blue.choice),
      );
      final next = await container.read(wallpaperPaletteProvider(false).future);
      expect(next.scheme.primary, primary(blue.seed));
      late.complete(prepared());
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(wallpaperPaletteProvider(false)).value!.scheme.primary,
        next.scheme.primary,
      );
      final rest = await container.read(wallpaperPaletteProvider(true).future);
      expect(rest.scheme.primary, primary(const Color(0xffee7755)));
    },
  );
}
