// Review-only regression cases. These assert the intended behavior and are
// expected to fail on the reviewed source. Production code is unchanged.
// This test intentionally lives outside test/ so the original suite is intact.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/snapshot.dart';
import 'package:lumen_focus/features/settings/providers/backup_codec.dart';
import 'package:lumen_focus/features/settings/providers/backup_service.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_storage.dart';
import 'package:lumen_focus/features/tasks/task_utils.dart';
import 'package:lumen_focus/features/stats/providers/stats_calculations.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

import '../../test/timer/timer_provider_test.dart' as fixture;
import '../../test/settings/backup_service_test.dart' as backup_fixture;

class RecordingNotifications implements FlutterLocalNotificationsPlugin {
  final cancelled = <int>[];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelled.add(id);
  }
}

class InitializedReminders extends ReminderService {
  InitializedReminders(RecordingNotifications plugin) : super(plugin: plugin);
  @override
  Future<void> initialize() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R1 a valid three-level task tree must survive a backup round trip', () {
    final snapshot = FocusSnapshot(
      tasks: [
        FocusTask(id: 'a', title: 'Parent', createdAt: DateTime(2026)),
        FocusTask(id: 'b', title: 'Child', parentId: 'a', createdAt: DateTime(2026)),
        FocusTask(id: 'c', title: 'Grandchild', parentId: 'b', createdAt: DateTime(2026)),
      ],
      projects: [], sessions: [], goals: [], schedules: [], presets: [],
    );
    expect(() => FocusSnapshot.fromJson(snapshot.toJson()), returnsNormally);
  });

  test('R2 next daily occurrence must not appear before its due date', () {
    final today = DateTime(2026, 11, 19);
    final tomorrow = FocusTask(
      id: 'next', title: 'Daily task', createdAt: today,
      dueAt: DateTime(2026, 11, 20), recurrence: TaskRecurrence.daily,
    );
    expect(filterTasks([tomorrow], TaskBucket.today, today), isEmpty);
  });

  test('R3 paused hours must receive zero focus seconds', () async {
    final h = fixture.Harness(
      configuration: const TimerConfiguration(focusMinutes: 25),
    );
    addTearDown(h.dispose);
    h.now = DateTime(2026, 11, 19, 10);
    await h.ready();
    await h.controller.toggle();
    h.advance(const Duration(minutes: 5));
    await h.controller.toggle();
    h.advance(const Duration(minutes: 115));
    await h.controller.toggle();
    h.advance(const Duration(minutes: 20));
    await h.controller.reconcile();
    final stats = FocusStatistics(h.sessions.sessions.values);
    expect(stats.totals().seconds, 1500);
    expect(stats.hourlyDistribution()[11], 0,
        reason: 'The timer was paused for the entire 11:00-12:00 hour.');
  });

  test('R4 failed backup restore must not erase an uncommitted completion', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final journal = fixture.MemoryJournal();
    final sessions = fixture.MemorySessions();
    final repository = backup_fixture.MemoryRepository();
    var now = DateTime(2026, 11, 19, 10);
    final container = ProviderContainer(overrides: [
      preferencesProvider.overrideWithValue(prefs),
      repositoryProvider.overrideWithValue(repository),
      settingsProvider.overrideWith(backup_fixture.FailingSettings.new),
      wallpaperStorageProvider.overrideWithValue(backup_fixture.TestStorage()),
      timerJournalProvider.overrideWithValue(journal),
      timerSessionWriterProvider.overrideWithValue(sessions),
      timerClockProvider.overrideWithValue(() => now),
      timerConfigurationProvider.overrideWithValue(const TimerConfiguration(focusMinutes: 1)),
      timerEffectsProvider.overrideWithValue(fixture.RecordingEffects()),
    ]);
    addTearDown(() async { container.dispose(); await repository.database.close(); });
    final timer = container.read(timerProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await timer.reconcile();
    await timer.toggle();
    final id = container.read(timerProvider).sessionId!;
    sessions.failBeforeCommit = true;
    now = now.add(const Duration(minutes: 1));
    expect(await timer.reconcile(), isFalse);
    expect(container.read(timerProvider).pendingCompletion, isNotNull);
    await expectLater(container.read(backupServiceProvider).restore(BackupBundle(
      database: backup_fixture.databaseWithTask('replacement'),
      settings: const AppSettings(focusMinutes: 90).toJson(),
    )), throwsStateError);
    expect((repository.snapshot['tasks'] as List).first['title'], 'original');
    final saved = TimerState.fromJson(jsonDecode(journal.data!) as Map<String, dynamic>);
    expect(sessions.sessions.containsKey(id) || saved.pendingCompletion?.id == id, isTrue,
        reason: 'Rollback restored old tasks, but the only durable completion was erased.');
  });

  test('R5 cold reconciliation must preserve an elapsed OS deadline alert', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('flutter_foreground_task/methods');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isRunningService') return false;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final plugin = RecordingNotifications();
    final reminders = InitializedReminders(plugin);
    final now = DateTime.now();
    final journal = fixture.MemoryJournal()
      ..data = jsonEncode(TimerState(
        status: TimerStatus.running, sessionId: 'cold-expired',
        plannedSeconds: 60,
        startedAt: now.subtract(const Duration(minutes: 2)),
        endAt: now.subtract(const Duration(minutes: 1)),
      ).toJson());
    final container = ProviderContainer(overrides: [
      timerJournalProvider.overrideWithValue(journal),
      timerSessionWriterProvider.overrideWithValue(fixture.MemorySessions()),
      timerClockProvider.overrideWithValue(() => now),
      timerConfigurationProvider.overrideWithValue(const TimerConfiguration()),
      timerEffectsProvider.overrideWithValue(CallbackTimerEffects((s, at, allow) =>
          reminders.syncTimer(endAt: s.status == TimerStatus.running ? s.endAt : null,
            phase: s.phase, remaining: s.remainingAt(at), active: s.isActive,
            paused: s.status == TimerStatus.paused, allowPause: allow))),
    ]);
    addTearDown(container.dispose);
    final timer = container.read(timerProvider.notifier);
    expect(await timer.reconcile(), isTrue);
    expect(plugin.cancelled, isNot(contains(0x4c554d01)),
        reason: 'A non-exact OS notification can still be pending after endAt.');
  });
}
