import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prism_ui/liquid_glass.dart';
import 'package:prism_ui/navigation_dock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/app/lumen_app.dart';
import 'package:lumen_focus/app/router.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/onboarding/view/onboarding_page.dart';
import 'package:lumen_focus/features/settings/view/settings_page.dart';
import 'package:lumen_focus/features/stats/view/stats_page.dart';
import 'package:lumen_focus/features/tasks/view/tasks_page.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/timer/view/focus_page.dart';

class QuietReminders extends ReminderService {
  final controller = StreamController<ReminderIntent>.broadcast();
  int permissionRequests = 0;
  int planSyncs = 0;

  @override
  Stream<ReminderIntent> get intents => controller.stream;
  @override
  ReminderIntent? get launchIntent => null;
  @override
  Future<void> initialize() async {}
  @override
  Future<ReminderPermissions> refreshPermissions() async =>
      const ReminderPermissions(notifications: false);
  @override
  Future<ReminderPermissions> permissions() async =>
      const ReminderPermissions(notifications: false);
  @override
  Future<ReminderPermissions> requestPermissions() async {
    permissionRequests++;
    return const ReminderPermissions(notifications: false);
  }

  @override
  Future<void> syncPlans({
    required List<FocusTask> tasks,
    required List<FocusSchedule> schedules,
    List<FocusTask> recurringTemplates = const [],
    Map<String, Set<String>> excludedOccurrences = const {},
    Set<String> disabledSeries = const {},
  }) async {
    planSyncs++;
  }
}

class AppHarness {
  AppHarness(this.container, this.database, this.preferences, this.reminders);
  final ProviderContainer container;
  final FocusDatabase database;
  final SharedPreferences preferences;
  final QuietReminders reminders;

  Future<void> close(WidgetTester tester) async {
    debugPrint('smoke: closing widget');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    debugPrint('smoke: disposing providers');
    await tester.runAsync(() async {
      container.dispose();
      await database.close().timeout(const Duration(seconds: 5));
      await reminders.controller.close();
    });
    debugPrint('smoke: cleanup complete');
  }
}

Future<AppHarness> openApp(
  WidgetTester tester, {
  required String locale,
  bool onboarded = true,
}) async {
  const wall = WallpaperChoice(kind: WallpaperKind.solid, colors: [0xFF182130]);
  final settings = AppSettings(
    onboarded: onboarded,
    locale: locale,
    themeMode: ThemeMode.dark,
    vibration: false,
    followWallpaper: false,
    focusWallpaper: wall,
    restWallpaper: wall,
  );
  SharedPreferences.setMockInitialValues({
    settingsKey: jsonEncode(settings.toJson()),
  });
  final preferences = await SharedPreferences.getInstance();
  debugPrint('smoke: preferences ready');
  final database = FocusDatabase(NativeDatabase.memory());
  debugPrint('smoke: opening native database');
  await tester.runAsync(() => database.select(database.tasks).get());
  debugPrint('smoke: native database ready');
  final reminders = QuietReminders();
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      databaseProvider.overrideWithValue(database),
      remindersProvider.overrideWithValue(reminders),
      timerEffectsProvider.overrideWithValue(
        CallbackTimerEffects((_, _, _) async {}),
      ),
      timerUiEffectsEnabledProvider.overrideWithValue(false),
    ],
  );
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  debugPrint('smoke: mounting app');
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const LumenApp()),
  );
  debugPrint('smoke: app mounted');
  await pumpApp(tester);
  debugPrint('smoke: app frames ready');
  return AppHarness(container, database, preferences, reminders);
}

Future<void> pumpApp(WidgetTester tester) async {
  for (var frame = 0; frame < 5; frame++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 180));
  }
}

void expectNoFallbackText() {
  final fallbackText = find.byWidgetPredicate(
    (widget) =>
        widget is RichText &&
        widget.text.style?.decorationStyle == TextDecorationStyle.double &&
        widget.text.style?.decoration?.contains(TextDecoration.underline) ==
            true,
  );
  expect(
    fallbackText,
    findsNothing,
    reason: 'App content must inherit themed Material typography.',
  );
}

Finder _tab(String label) => find
    .descendant(
      of: find.byType(NavigationDock),
      matching: find.bySemanticsLabel(label),
    )
    .hitTestable();

Future<void> navigateTab(WidgetTester tester, String label) async {
  final tab = _tab(label);
  expect(tab, findsOneWidget);
  await tester.tap(tab);
  await pumpApp(tester);
}

void main() {
  setUpAll(() => initializeDateFormatting());
  setUp(() {
    final originalErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      FlutterError.dumpErrorToConsole(details, forceReport: true);
      originalErrorHandler?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalErrorHandler);
  });
  for (final locale in ['en', 'zh']) {
    testWidgets(
      'full app $locale navigation, task persistence and timer at 360px / 1.3 text',
      (tester) async {
        final harness = await openApp(tester, locale: locale);
        try {
          final chinese = locale == 'zh';
          expect(find.byType(FocusPage), findsOneWidget);
          expect(
            harness.container
                .read(routerProvider)
                .routeInformationProvider
                .value
                .uri
                .path,
            '/focus',
          );
          expect(
            MediaQuery.textScalerOf(tester.element(find.byType(FocusPage)))
                .scale(10),
            13,
          );
          expect(tester.takeException(), isNull);
          expectNoFallbackText();

          await navigateTab(tester, chinese ? '任务' : 'Tasks');
          debugPrint('smoke: tasks route ready');
          expect(find.byType(TasksPage), findsOneWidget);
          final taskPageError = tester.takeException();
          if (taskPageError != null) debugPrint('$taskPageError');
          expect(taskPageError, isNull);
          expectNoFallbackText();
          debugPrint('smoke: opening task editor');
          await tester.tap(find.byType(FloatingActionButton));
          debugPrint('smoke: task editor tapped');
          await pumpApp(tester);
          debugPrint('smoke: task editor ready');
          await tester.enterText(
            find.byType(TextField).first,
            'Read one chapter',
          );
          await tester.pump();
          final save = find.text(chinese ? '保存任务' : 'Save task');
          debugPrint('smoke: title entered');
          await tester.ensureVisible(save);
          debugPrint('smoke: task save visible');
          await tester.tap(save);
          await pumpApp(tester);
          debugPrint(
            'smoke: save tapped, stream tasks=${harness.container.read(tasksProvider).asData?.value.length}, save button=${save.evaluate().length}',
          );
          final savedTasks = (await tester.runAsync(
            () => harness.database.select(harness.database.tasks).get(),
          ))!;
          expect(savedTasks.single.title, 'Read one chapter');
          expect(savedTasks.single.estimatedPomodoros, 1);
          expect(find.text('Read one chapter'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expectNoFallbackText();

          await navigateTab(tester, chinese ? '统计' : 'Stats');
          expect(find.byType(StatsPage), findsOneWidget);
          expect(tester.takeException(), isNull);
          expectNoFallbackText();
          final statsList = find
              .descendant(
                of: find.byType(StatsPage),
                matching: find.byType(ListView),
              )
              .first;
          await tester.drag(statsList, const Offset(0, -1200));
          await pumpApp(tester);
          expect(tester.takeException(), isNull);
          expectNoFallbackText();
          await navigateTab(tester, chinese ? '设置' : 'Settings');
          expect(find.byType(SettingsPage), findsOneWidget);
          expect(tester.takeException(), isNull);
          expectNoFallbackText();

          await tester.binding.handlePopRoute();
          await pumpApp(tester);
          expect(find.byType(FocusPage), findsOneWidget);
          final main = find.byKey(const Key('timer-main-button'));
          await tester.ensureVisible(main);
          await tester.tap(main);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            harness.container.read(timerProvider).status,
            TimerStatus.running,
          );
          expect(find.byType(NavigationDock), findsNothing);
          expect(tester.takeException(), isNull);
          expectNoFallbackText();
          await tester.tap(main);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            harness.container.read(timerProvider).status,
            TimerStatus.paused,
          );
          expect(find.byType(NavigationDock), findsOneWidget);
          expect(
            harness.preferences.getString(timerStorageKey),
            contains('paused'),
          );
          expect(tester.takeException(), isNull);
          expectNoFallbackText();
        } finally {
          await harness.close(tester);
        }
      },
    );
  }

  testWidgets(
    'dock taps and drags stay silent with haptics on and commit only on release',
    (tester) async {
      final harness = await openApp(tester, locale: 'zh');
      final messenger = tester.binding.defaultBinaryMessenger;
      final vibrations = <MethodCall>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') vibrations.add(call);
        return null;
      });
      try {
        final settings = harness.container.read(settingsProvider.notifier);
        await settings.update((s) => s.copyWith(vibration: true));
        await pumpApp(tester);
        expect(find.byType(LiquidGlass), findsWidgets);
        await navigateTab(tester, '任务');
        final start = tester.getCenter(_tab('任务'));
        final middle = tester.getCenter(_tab('统计'));
        final end = tester.getCenter(_tab('设置'));
        final gesture = await tester.startGesture(start);
        await tester.pump(const Duration(milliseconds: 80));
        await gesture.moveTo(middle);
        await tester.pump(const Duration(milliseconds: 80));
        await gesture.moveTo(end);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(TasksPage), findsOneWidget);
        await gesture.up();
        await pumpApp(tester);
        expect(find.byType(SettingsPage), findsOneWidget);
        await settings.update(
          (s) => s.copyWith(glassQuality: GlassQuality.off),
        );
        await pumpApp(tester);
        expect(find.byType(LiquidGlass), findsNothing);
        final cancel = await tester.startGesture(end);
        await cancel.moveTo(start);
        await cancel.cancel();
        await pumpApp(tester);
        expect(find.byType(SettingsPage), findsOneWidget);
        await navigateTab(tester, '专注');
        expect(find.byType(FocusPage), findsOneWidget);
        expect(vibrations, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        await harness.close(tester);
      }
    },
  );

  testWidgets(
    'onboarding finishes into focus and keeps shell navigation alive',
    (tester) async {
      final harness = await openApp(tester, locale: 'en', onboarded: false);
      try {
        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(
          harness.container
              .read(routerProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          '/welcome',
        );
        for (var step = 0; step < 2; step++) {
          await tester.tap(find.text('Skip'));
          await pumpApp(tester);
          expect(tester.takeException(), isNull);
          expectNoFallbackText();
        }
        await tester.tap(find.text('Enter Lumen'));
        await pumpApp(tester);
        expect(harness.container.read(settingsProvider).onboarded, isTrue);
        expect(
          harness.container
              .read(routerProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          '/focus',
        );
        expect(find.byType(FocusPage), findsOneWidget);
        expect(find.byType(OnboardingPage), findsNothing);
        final goals = (await tester.runAsync(
          () => harness.database.select(harness.database.goals).get(),
        ))!;
        expect(goals.single.target, 8);
        expect(harness.reminders.permissionRequests, 0);
        expect(tester.takeException(), isNull);
        expectNoFallbackText();
        await navigateTab(tester, 'Tasks');
        expect(find.byType(TasksPage), findsOneWidget);
        expect(tester.takeException(), isNull);
        await navigateTab(tester, 'Stats');
        expect(find.byType(StatsPage), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectNoFallbackText();
      } finally {
        await harness.close(tester);
      }
    },
  );
}
