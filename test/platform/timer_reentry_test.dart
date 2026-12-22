import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_foreground_task/flutter_foreground_task_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lumen_timer_guard/lumen_timer_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/app/router.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/android_timer_display.dart';
import 'package:lumen_focus/core/foreground_timer.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/timer/view/focus_page.dart';
import 'package:lumen_focus/l10n/generated/app_localizations.dart';

const _display = MethodChannel('lumen_focus/timer_display');
const _guard = MethodChannel('lumen_focus/timer_guard');

String _source(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

class _DirectGuard implements AtomicTimerGuard {
  @override
  Future<T> run<T>(Future<T> Function() action) => action();
}

class _ForegroundPlatform extends FlutterForegroundTaskPlatform {
  TaskHandler? handler;
  bool running = false;
  final startupRoutes = <String?>[];
  final launchRoutes = <String?>[];

  @override
  void setTaskHandler(TaskHandler handler) => this.handler = handler;

  @override
  void launchApp([String? route]) => launchRoutes.add(route);

  @override
  Future<bool> get isRunningService async => running;

  @override
  Future<void> startService({
    required AndroidNotificationOptions androidNotificationOptions,
    required IOSNotificationOptions iosNotificationOptions,
    required ForegroundTaskOptions foregroundTaskOptions,
    int? serviceId,
    List<ForegroundServiceTypes>? serviceTypes,
    required String notificationTitle,
    required String notificationText,
    NotificationIcon? notificationIcon,
    List<NotificationButton>? notificationButtons,
    String? notificationInitialRoute,
    Function? callback,
  }) async {
    startupRoutes.add(notificationInitialRoute);
    running = true;
  }

  @override
  Future<void> updateService({
    ForegroundTaskOptions? foregroundTaskOptions,
    String? notificationTitle,
    String? notificationText,
    NotificationIcon? notificationIcon,
    List<NotificationButton>? notificationButtons,
    String? notificationInitialRoute,
    Function? callback,
  }) async {}
}

class _Sessions implements TimerSessionWriter {
  int writes = 0;

  @override
  Future<void> complete(FocusSession session) async => writes++;
  @override
  Future<void> review(FocusSession session) async => writes++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late FlutterForegroundTaskPlatform originalPlatform;
  late _ForegroundPlatform foreground;

  setUpAll(() => initializeDateFormatting());
  setUp(() {
    originalPlatform = FlutterForegroundTaskPlatform.instance;
    foreground = _ForegroundPlatform();
    FlutterForegroundTaskPlatform.instance = foreground;
    FlutterForegroundTask.resetStatic();
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(_guard, (call) async {
      return call.method == 'acquire' ? 'reentry-test-lease' : true;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_guard, null);
    messenger.setMockMethodCallHandler(_display, null);
    FlutterForegroundTask.resetStatic();
    FlutterForegroundTaskPlatform.instance = originalPlatform;
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android timer returns reuse the app task and reject implicit routes', () {
    final manifest = _source('android/app/src/main/AndroidManifest.xml');
    final activity = RegExp(
      r'<activity\b[^>]*android:name="\.MainActivity"[\s\S]*?</activity>',
    ).firstMatch(manifest)!.group(0)!;
    expect(activity, contains('android:launchMode="singleTask"'));
    expect(activity, isNot(contains('android:taskAffinity=""')));
    expect(
      RegExp(
        r'<meta-data\s+android:name="flutter_deeplinking_enabled"\s+android:value="false"\s*/>',
      ).hasMatch(activity),
      isTrue,
    );
    final main = _source(
      'android/app/src/main/kotlin/app/lumenfocus/lumen_focus/MainActivity.kt',
    );
    expect(main, contains('super.onNewIntent(intent)'));
    expect(main, contains('setIntent(intent)'));
    expect(main, contains('EXTRA_SHOW_FOCUS, false'));
    expect(main, contains('pushRouteInformation("/focus")'));
  });

  test('overlay body and worker use a navigation-only native return entry', () {
    final controller = _source(
      'packages/lumen_timer_guard/android/src/main/java/app/lumenfocus/timer_guard/TimerDisplayController.java',
    );
    final overlay = _source(
      'packages/lumen_timer_guard/android/src/main/java/app/lumenfocus/timer_guard/TimerOverlay.java',
    );
    expect(
      overlay,
      contains('readout.setOnClickListener(view -> onOpen.run());'),
    );
    expect(
      overlay,
      contains('if (!capsule) readout.setOnTouchListener(new Drag());'),
    );
    expect(
      overlay,
      contains('if (!dragging && attached) view.performClick();'),
    );
    expect(controller, contains('this::openFocusFromOverlay, this::control'));
    expect(controller, contains('if (canDrawOverlays()) openFocus();'));
    final open = RegExp(r'    void openFocus\(\) \{[\s\S]*?\n    \}')
        .firstMatch(controller)!
        .group(0)!;
    for (final flag in ['NEW_TASK', 'CLEAR_TOP', 'SINGLE_TOP']) {
      expect(open, contains('Intent.FLAG_ACTIVITY_$flag'));
    }
    expect(open, contains('EXTRA_SHOW_FOCUS, true'));
    expect(open, isNot(contains('canDrawOverlays')));
    expect(open, isNot(contains('sendDisplayControl')));
    expect(open, isNot(contains('putExtra("route"')));
    final plugin = _source(
      'packages/lumen_timer_guard/android/src/main/java/app/lumenfocus/timer_guard/LumenTimerGuardPlugin.java',
    );
    expect(
      plugin,
      contains('case "openFocus":\n                    display.openFocus();'),
    );
  });

  test('service and notification body return without startup routes or timer actions', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final opens = <String>[];
    messenger.setMockMethodCallHandler(_display, (call) async {
      opens.add(call.method);
      return null;
    });
    final timer = ForegroundTimer(onAction: (_) {}, guard: _DirectGuard());
    addTearDown(timer.dispose);
    await timer.sync(
      endAt: DateTime.now().add(const Duration(minutes: 5)),
      remaining: const Duration(minutes: 5),
      active: true,
      paused: false,
      allowPause: true,
      phase: 'focus',
      chinese: false,
      sessionId: 'notification-session',
      revision: 2,
      sourceRevision: 2,
    );
    expect(foreground.startupRoutes, [null]);
    final before = await FlutterForegroundTask.getData<String>(
      key: foregroundTimerSnapshotKey,
    );
    foregroundTimerEntry();
    foreground.handler!.onNotificationPressed();
    await Future<void>.delayed(Duration.zero);
    // The durable foreground projection is published to the independent home
    // widget before the notification's explicit app-open handoff. Neither
    // operation mutates the timer or creates a startup route.
    expect(opens, ['syncWidget', 'openFocus']);
    expect(foreground.launchRoutes, isEmpty);
    expect(
      await FlutterForegroundTask.getData<String>(
        key: foregroundTimerSnapshotKey,
      ),
      before,
    );
    expect(
      await FlutterForegroundTask.getData<String>(
        key: foregroundTimerActionKey,
      ),
      isNull,
    );
  });

  test('worker control persists its action before returning without launchApp routes', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final opened = Completer<void>();
    messenger.setMockMethodCallHandler(_display, (call) async {
      if (call.method == 'openFocus') opened.complete();
      return null;
    });
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    final timer = ForegroundTimer(onAction: (_) {}, guard: _DirectGuard());
    addTearDown(timer.dispose);
    await timer.sync(
      endAt: deadline,
      remaining: const Duration(minutes: 5),
      active: true,
      paused: false,
      allowPause: true,
      phase: 'focus',
      chinese: false,
      sessionId: 'worker-control-session',
      revision: 3,
      sourceRevision: 3,
    );
    foregroundTimerEntry();
    final handler = foreground.handler!;
    await handler.onStart(DateTime.now(), TaskStarter.developer);
    final action = ForegroundTimerAction(
      action: 'pause',
      sessionId: 'worker-control-session',
      revision: 3,
      sourceRevision: 3,
      deadline: deadline,
    );
    handler.onNotificationButtonPressed(jsonEncode(action.toJson()));
    await opened.future.timeout(const Duration(seconds: 2));
    expect(foreground.launchRoutes, isEmpty);
    expect(
      await FlutterForegroundTask.getData<String>(
        key: foregroundTimerActionKey,
      ),
      jsonEncode(action.toJson()),
    );
    await handler.onDestroy(DateTime.now(), false);
  });

  for (final entry in [
    'notification',
    'floating',
    'capsule',
    'permission-settings',
  ]) {
    for (final paused in [false, true]) {
      testWidgets(
        '$entry return preserves ${paused ? 'paused' : 'running'} session, journal and remaining time',
        (tester) async {
          var now = DateTime.utc(2026, 11, 25, 10);
          const wallpaper = WallpaperChoice(
            kind: WallpaperKind.solid,
            colors: [0xff182130],
          );
          SharedPreferences.setMockInitialValues({
            settingsKey: jsonEncode(
              const AppSettings(
                onboarded: true,
                locale: 'en',
                vibration: false,
                focusWallpaper: wallpaper,
                restWallpaper: wallpaper,
              ).toJson(),
            ),
          });
          final preferences = await SharedPreferences.getInstance();
          final database = FocusDatabase(NativeDatabase.memory());
          await tester.runAsync(() => database.select(database.tasks).get());
          final sessions = _Sessions();
          final container = ProviderContainer(
            overrides: [
              preferencesProvider.overrideWithValue(preferences),
              databaseProvider.overrideWithValue(database),
              tasksProvider.overrideWith((_) => Stream.value(<FocusTask>[])),
              projectsProvider.overrideWith(
                (_) => Stream.value(<FocusProject>[]),
              ),
              sessionsProvider.overrideWith(
                (_) => Stream.value(<FocusSession>[]),
              ),
              goalsProvider.overrideWith((_) => Stream.value(<FocusGoal>[])),
              schedulesProvider.overrideWith(
                (_) => Stream.value(<FocusSchedule>[]),
              ),
              presetsProvider.overrideWith(
                (_) => Stream.value(<TimerPreset>[]),
              ),
              timerSessionWriterProvider.overrideWithValue(sessions),
              timerClockProvider.overrideWithValue(() => now),
              timerConfigurationProvider.overrideWithValue(
                const TimerConfiguration(focusMinutes: 5),
              ),
              timerEffectsProvider.overrideWithValue(
                CallbackTimerEffects((_, _, _) async {}),
              ),
              timerUiEffectsEnabledProvider.overrideWithValue(false),
            ],
          );
          addTearDown(() async {
            debugDefaultTargetPlatformOverride = null;
            container.dispose();
            await tester.runAsync(database.close);
          });
          final router = container.read(routerProvider);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp.router(
                routerConfig: router,
                locale: const Locale('en'),
                localizationsDelegates: [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
              ),
            ),
          );
          await tester.pump();
          final timer = container.read(timerProvider.notifier);
          await timer.reconcile();
          expect(await timer.toggle(), isTrue);
          now = now.add(const Duration(seconds: 17));
          if (paused) expect(await timer.toggle(), isTrue);
          final before = container.read(timerProvider);
          final journal = preferences.getString(timerStorageKey);
          router.go('/tasks');
          await tester.pump(const Duration(milliseconds: 400));
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          now = now.add(
            paused ? const Duration(hours: 2) : const Duration(seconds: 43),
          );
          final expectedRemaining = paused
              ? const Duration(minutes: 4, seconds: 43)
              : const Duration(minutes: 4);
          var opens = 0;
          // This is MainActivity.navigationChannel.pushRouteInformation, after
          // Android has reused the existing Activity (guarded by the policy test).
          messenger.setMockMethodCallHandler(_display, (call) async {
            expect(call.method, 'openFocus');
            opens++;
            await messenger.handlePlatformMessage(
              'flutter/navigation',
              const JSONMethodCodec().encodeMethodCall(
                const MethodCall('pushRouteInformation', {
                  'location': '/focus',
                }),
              ),
              (_) {},
            );
            return null;
          });
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          if (entry == 'notification') {
            foregroundTimerEntry();
            foreground.handler!.onNotificationPressed();
          } else if (entry != 'permission-settings') {
            await AndroidTimerDisplay.openFocus();
          }
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          await timer.reconcile();
          await tester.pump(const Duration(milliseconds: 400));
          final after = container.read(timerProvider);
          final fromSettings = entry == 'permission-settings';
          expect(opens, fromSettings ? 0 : 1);
          expect(
            router.routeInformationProvider.value.uri.path,
            fromSettings ? '/tasks' : '/focus',
          );
          expect(
            identical(container.read(timerProvider.notifier), timer),
            isTrue,
          );
          expect(after.sessionId, before.sessionId);
          expect(after.status, before.status);
          expect(after.endAt, before.endAt);
          expect(after.controlGeneration, before.controlGeneration);
          expect(after.remainingAt(now), expectedRemaining);
          expect(preferences.getString(timerStorageKey), journal);
          expect(sessions.writes, 0);
          expect(foreground.launchRoutes, isEmpty);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );
    }
  }
}
