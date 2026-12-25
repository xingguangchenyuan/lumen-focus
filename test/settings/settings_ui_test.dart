import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/ui.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/settings/view/display_settings_sheet.dart';
import 'package:lumen_focus/features/settings/view/timer_settings_sheet.dart';
import 'package:lumen_focus/features/settings/view/title_settings_sheet.dart';
import 'package:lumen_focus/features/settings/widgets/settings_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedPreferences extends Fake implements SharedPreferences {
  final writes = <Completer<bool>>[];
  final values = <String>[];

  @override
  String? getString(String key) => null;

  @override
  Future<bool> setString(String key, String value) {
    values.add(value);
    final write = Completer<bool>();
    writes.add(write);
    return write.future;
  }
}

Future<ProviderContainer> testContainer() async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      presetsProvider.overrideWith((ref) => Stream.value(<TimerPreset>[])),
    ],
  );
}

Widget testApp(
  ProviderContainer container,
  Widget child, {
  bool dark = false,
}) => UncontrolledProviderScope(
  container: container,
  child: MaterialApp(
    locale: const Locale('en'),
    supportedLocales: const [Locale('zh'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xffb8bef7),
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.3)),
      child: child!,
    ),
    home: Scaffold(body: child),
  ),
);

void smallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('a queued change excludes settings that failed to save', () async {
    final preferences = _DelayedPreferences();
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(preferences)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(settingsProvider.notifier);
    final first = notifier.update((s) => s.copyWith(strictMode: true));
    final failed = expectLater(first, throwsStateError);
    final second = notifier.update((s) => s.copyWith(focusMinutes: 50));
    expect(container.read(settingsProvider).strictMode, isTrue);
    expect(container.read(settingsProvider).focusMinutes, 50);
    await Future<void>.delayed(Duration.zero);
    expect(preferences.writes, hasLength(1));
    preferences.writes.first.complete(false);
    await failed;
    await Future<void>.delayed(Duration.zero);
    expect(preferences.writes, hasLength(2));
    preferences.writes.last.complete(true);
    await second;
    final stored = AppSettings.fromJson(
      jsonDecode(preferences.values.last) as Map<String, dynamic>,
    );
    for (final settings in [stored, container.read(settingsProvider)]) {
      expect(settings.strictMode, isFalse);
      expect(settings.focusMinutes, 50);
    }
  });

  testWidgets(
    'a pending title save guards the sheet and keeps a failed draft',
    (tester) async {
      smallViewport(tester);
      final preferences = _DelayedPreferences();
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(preferences)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        testApp(
          container,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showGlassSheet<void>(
                context,
                builder: (_) => const TitleSettingsSheet(),
              ),
              child: const Text('Open titles'),
            ),
          ),
        ),
      );
      Future<void> dragHandle() async {
        final sheet = tester.getRect(find.byType(LumenGlass));
        await tester.flingFrom(
          sheet.topCenter + const Offset(0, 18),
          const Offset(0, 300),
          1500,
        );
        await tester.pump(const Duration(milliseconds: 400));
      }

      await tester.tap(find.text('Open titles'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'A new title');
      await tester.pump();
      await tester.ensureVisible(find.text('Save titles'));
      await tester.tap(find.text('Save titles'));
      await tester.pump();
      expect(preferences.writes, hasLength(1));
      expect(find.text('Saving…'), findsOneWidget);
      final close = find.widgetWithIcon(IconButton, Icons.close_rounded);
      expect(tester.widget<IconButton>(close).onPressed, isNull);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 400));
      await dragHandle();
      expect(find.byType(TitleSettingsSheet), findsOneWidget);
      preferences.writes.first.complete(false);
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).titleTask, defaultTaskTitle);
      expect(find.text('A new title'), findsOneWidget);
      expect(
        find.text('Could not save the titles. Try again.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Save titles'));
      await tester.tap(find.text('Save titles'));
      await tester.pump();
      // A timer completion can present a second sheet during the write.
      showGlassSheet<void>(
        tester.element(find.byType(TitleSettingsSheet)),
        builder: (_) => const LumenSheetHeader(title: 'Focus complete'),
      );
      await tester.pump(const Duration(milliseconds: 400));
      preferences.writes.last.complete(true);
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).titleTask, 'A new title');
      expect(find.byType(TitleSettingsSheet), findsNothing);
      expect(find.text('Focus complete'), findsOneWidget);
      await tester.tap(close);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open titles'));
      await tester.pumpAndSettle();
      await dragHandle();
      await tester.pumpAndSettle();
      expect(find.byType(TitleSettingsSheet), findsNothing);
    },
  );

  testWidgets(
    'timer presets update all four fields at 360 px and 1.3 text scale',
    (tester) async {
      smallViewport(tester);
      final container = await testContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(testApp(container, const TimerSettingsSheet()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('50 / 10'));
      await tester.pumpAndSettle();
      final settings = container.read(settingsProvider);
      expect(settings.focusMinutes, 50);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.longBreakMinutes, 20);
      expect(settings.longBreakEvery, 4);
      await tester.ensureVisible(find.text('Strict mode'));
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).strictMode, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'display font and ring choices persist in light and dark layouts',
    (tester) async {
      smallViewport(tester);
      final container = await testContainer();
      addTearDown(container.dispose);
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          testApp(
            container,
            DisplaySettingsSheet(key: ValueKey(dark)),
            dark: dark,
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Mono'));
        await tester.tap(find.text('Mono'));
        await tester.pumpAndSettle();
        expect(container.read(settingsProvider).fontStyle, 'mono');
        await tester.ensureVisible(find.text('Flip clock'));
        await tester.tap(find.text('Flip clock'));
        await tester.pumpAndSettle();
        expect(container.read(settingsProvider).ringStyle, 'flip');
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'turning off glass disables strength and keeps its value for later',
    (tester) async {
      smallViewport(tester);
      final container = await testContainer();
      addTearDown(container.dispose);
      await container
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(glassStrength: .65));
      await tester.pumpWidget(testApp(container, const DisplaySettingsSheet()));
      await tester.pumpAndSettle();

      Future<void> select(String text) async {
        final choice = find.descendant(
          of: find.byType(SettingsChoices<GlassQuality>),
          matching: find.text(text),
        );
        await tester.ensureVisible(choice);
        await tester.tap(choice);
        await tester.pumpAndSettle();
      }

      expect(
        container.read(settingsProvider).glassQuality,
        GlassQuality.standard,
      );
      await select('Off');
      expect(container.read(settingsProvider).glassQuality, GlassQuality.off);
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      await select('Ultra');
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNotNull);
      expect(slider.value, .65);
      final raw = container.read(preferencesProvider).getString(settingsKey)!;
      final restored = AppSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      expect(restored.glassQuality, GlassQuality.ultra);
      expect(restored.glassStrength, .65);
    },
  );

  testWidgets(
    'Android background display persists both styles, with manual permission',
    (tester) async {
      smallViewport(tester);
      final container = await testContainer();
      addTearDown(container.dispose);
      const channel = MethodChannel('lumen_focus/timer_display');
      final messenger = tester.binding.defaultBinaryMessenger;
      var opens = 0;
      bool? granted = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'canDrawOverlays':
            return granted ?? (throw PlatformException(code: 'read_failed'));
          case 'openOverlaySettings':
            opens++;
            return null;
          default:
            throw MissingPluginException(call.method);
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(testApp(container, const DisplaySettingsSheet()));
      await tester.pumpAndSettle();
      // The capsule is the default background display, so its permission row is
      // already relevant on a fresh install.
      expect(
        container.read(settingsProvider).androidTimerDisplay,
        AndroidTimerDisplayMode.capsule,
      );
      expect(
        container.read(settingsProvider).androidTimerDisplayChosen,
        isFalse,
      );
      expect(find.text('Permission needed'), findsOneWidget);

      Future<void> select(String text, AndroidTimerDisplayMode mode) async {
        final item = find.descendant(
          of: find.byType(SettingsChoices<AndroidTimerDisplayMode>),
          matching: find.text(text),
        );
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(container.read(settingsProvider).androidTimerDisplay, mode);
        final raw = container.read(preferencesProvider).getString(settingsKey)!;
        final restored = AppSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        // An explicit choice is stamped so the legacy migration never overrides
        // it on the next launch.
        expect(restored.androidTimerDisplayChosen, isTrue);
        expect(restored.androidTimerDisplay, mode);
        expect(
          container.read(settingsProvider).androidTimerDisplayChosen,
          isTrue,
        );
      }

      await select('Floating window', AndroidTimerDisplayMode.floating);
      expect(find.text('Permission needed'), findsOneWidget);
      expect(opens, 0);
      final allow = find.text('Allow display over other apps');
      await tester.ensureVisible(allow);
      await tester.tap(allow);
      await tester.pumpAndSettle();
      expect(opens, 1);
      expect(find.text('Permission needed'), findsOneWidget);

      final lifecycle = tester.binding.handleAppLifecycleStateChanged;
      granted = true;
      lifecycle(AppLifecycleState.inactive);
      lifecycle(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Allowed'), findsOneWidget);
      await select('Top capsule', AndroidTimerDisplayMode.capsule);
      expect(find.text('Allowed'), findsOneWidget);
      expect(opens, 1);

      granted = null;
      lifecycle(AppLifecycleState.inactive);
      lifecycle(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Status unknown'), findsOneWidget);
      await select('Off', AndroidTimerDisplayMode.off);
      expect(find.text('Status unknown'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'language can return to system rather than keeping a stale locale',
    (tester) async {
      smallViewport(tester);
      final container = await testContainer();
      addTearDown(container.dispose);
      await container
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(locale: 'zh'));
      await tester.pumpWidget(testApp(container, const DisplaySettingsSheet()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('English'));
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).locale, 'en');
      // Appearance and language both have a System choice; the last is language.
      await tester.tap(find.text('System').last);
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).locale, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
