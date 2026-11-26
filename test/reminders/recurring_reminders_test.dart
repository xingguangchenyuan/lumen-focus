import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'package:lumen_focus/core/recurring_reminders.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/repository.dart';

import 'reminder_fault_isolation_test.dart' show PlanNotifications;
import 'reminder_lifecycle_test.dart'
    show FakeTimerPlatform, FakeForeground, MemoryReminderStore;

class RecordingRecurringPlatform implements RecurringReminderPlatform {
  @override
  bool supported = true;
  final calls = <({List<RecurringReminderRule> rules, bool enabled})>[];
  bool fail = false;

  @override
  Future<void> sync({
    required List<RecurringReminderRule> rules,
    required bool enabled,
  }) async {
    calls.add((rules: rules, enabled: enabled));
    if (fail) throw StateError('native rule commit failed');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tz_data.initializeTimeZones);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final today = DateTime(2026, 11, 25, 8);

  FocusTask daily({
    String id = 'daily',
    String seriesId = 'daily',
    String key = '2026-11-25',
    String recurrence = 'daily',
    bool completed = false,
  }) => FocusTask(
    id: id,
    seriesId: seriesId,
    occurrenceKey: key,
    title: 'Read daily',
    createdAt: today,
    dueAt: DateTime.parse(key),
    reminderAt: DateTime.parse('${key}T09:00:00'),
    recurrence: recurrence,
    isCompleted: completed,
  );

  test('A3 real repository publishes a durable series rather than a dated one-shot', () async {
    final database = FocusDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = FocusRepository(database);
    await repository.saveTask(daily());
    await repository.rolloverRecurringTasks(now: today);
    final plugin = PlanNotifications();
    final recurring = RecordingRecurringPlatform();
    final service = ReminderService(
      plugin: plugin,
      recurringPlatform: recurring,
      platform: FakeTimerPlatform(),
      foreground: FakeForeground(),
      store: MemoryReminderStore(),
      clock: () => today,
    );
    addTearDown(service.dispose);
    final state = await repository.readPlanState();
    await service.syncPlans(
      tasks: state.tasks,
      schedules: state.schedules,
      recurringTemplates: [
        for (final series in state.recurringSeries) series.template,
      ],
    );
    expect(service.syncFailures, isEmpty);
    expect(plugin.calls, isEmpty);
    final rule = recurring.calls.single.rules.single;
    expect(rule.seriesId, 'daily');
    expect(rule.recurrence, 'daily');
    expect(rule.startDate, '2026-11-25');
    expect(rule.hour, 9);
    expect(rule.minute, 0);
    // Native cross-process tests exercise the production receiver engine that
    // uses this unbounded rule to rearm tomorrow and the next day without Dart.
    expect(rule.toJson().containsKey('endDate'), isFalse);
  });

  test('completed today and deleted dates exclude only those occurrences', () {
    final rules = buildRecurringReminderRules(
      tasks: [
        daily(completed: true),
        daily(id: 'tomorrow', key: '2026-11-26'),
      ],
      recurringTemplates: [daily()],
      excludedOccurrences: {
        'daily': {'2026-11-27'},
      },
      body: 'Task reminder',
    );
    expect(rules, hasLength(1));
    expect(rules.single.excludedDates, {'2026-11-25', '2026-11-27'});
    expect(rules.single.startDate, '2026-11-25');
    expect(rules.single.recurrence, 'daily');
  });

  test('deleting the last materialized row retains future reminders via its series', () {
    final rules = buildRecurringReminderRules(
      tasks: [],
      recurringTemplates: [daily()],
      excludedOccurrences: {
        'daily': {'2026-11-25'},
      },
      body: 'Task reminder',
    );
    expect(rules.single.seriesId, 'daily');
    expect(rules.single.excludedDates, {'2026-11-25'});
  });

  test(
    'series definitions override stale future rows and can stop recurrence',
    () {
      final oldFuture = daily(id: 'future', key: '2026-11-26');
      final changed = daily().copyWith(
        title: 'New title',
        reminderAt: DateTime(2026, 11, 25, 15, 45),
      );
      List<RecurringReminderRule> rules(FocusTask template) =>
          buildRecurringReminderRules(
            tasks: [oldFuture],
            recurringTemplates: [template],
            body: 'Task reminder',
          );
      expect(rules(changed).single.hour, 15);
      expect(rules(changed).single.minute, 45);
      expect(rules(changed).single.title, 'New title');
      expect(rules(changed.copyWith(recurrence: '')), isEmpty);
      expect(rules(changed.copyWith(reminderAt: null)), isEmpty);
      expect(
        buildRecurringReminderRules(
          tasks: [oldFuture],
          recurringTemplates: [changed],
          disabledSeries: {'daily'},
          body: 'Task reminder',
        ),
        isEmpty,
      );
    },
  );

  for (final recurrence in [
    'daily',
    'weekdays',
    'weekly:1,3,5',
    'custom:1,31',
  ]) {
    test(
      '$recurrence retains its future activation boundary in the native rule',
      () {
        final rules = buildRecurringReminderRules(
          tasks: [daily(key: '2027-02-01', recurrence: recurrence)],
          body: 'Task reminder',
        );
        expect(rules.single.startDate, '2027-02-01');
        expect(rules.single.recurrence, recurrence);
      },
    );
  }

  test('every sync replaces native desired state including empty and permission-off state', () async {
    final recurring = RecordingRecurringPlatform();
    final platform = FakeTimerPlatform();
    final service = ReminderService(
      plugin: PlanNotifications(),
      recurringPlatform: recurring,
      platform: platform,
      foreground: FakeForeground(),
      store: MemoryReminderStore(),
      clock: () => today,
    );
    addTearDown(service.dispose);
    await service.syncPlans(tasks: [daily()], schedules: []);
    expect(recurring.calls.last.enabled, isTrue);
    platform.current = const ReminderPermissions(notifications: false);
    await service.syncPlans(tasks: [daily()], schedules: []);
    expect(recurring.calls.last.rules, hasLength(1));
    expect(recurring.calls.last.enabled, isFalse);
    await service.syncPlans(tasks: [], schedules: []);
    expect(recurring.calls.last.rules, isEmpty);
  });

  test(
    'native failure stays observable and a later sync retries the same source',
    () async {
      final recurring = RecordingRecurringPlatform()..fail = true;
      final service = ReminderService(
        plugin: PlanNotifications(),
        recurringPlatform: recurring,
        platform: FakeTimerPlatform(),
        foreground: FakeForeground(),
        store: MemoryReminderStore(),
        clock: () => today,
      );
      addTearDown(service.dispose);
      await service.syncPlans(tasks: [daily()], schedules: []);
      expect(service.syncFailures.last.operation, 'recurring-rules-sync');
      recurring.fail = false;
      await service.syncPlans(tasks: [daily()], schedules: []);
      expect(recurring.calls, hasLength(2));
      expect(recurring.calls.last.rules.single.seriesId, 'daily');
    },
  );

  test(
    'method channel carries civil dates and exclusions without a task row ID',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      MethodCall? call;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        AndroidRecurringReminderPlatform.channel,
        (value) async {
          call = value;
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          AndroidRecurringReminderPlatform.channel,
          null,
        ),
      );
      await const AndroidRecurringReminderPlatform().sync(
        rules: buildRecurringReminderRules(
          tasks: [daily()],
          excludedOccurrences: {
            'daily': {'2026-11-25'},
          },
          body: 'Task reminder',
        ),
        enabled: true,
      );
      expect(call!.method, 'sync');
      final arguments = call!.arguments as Map;
      final rule = (arguments['rules'] as List).single as Map;
      expect(rule['seriesId'], 'daily');
      expect(rule['startDate'], '2026-11-25');
      expect(rule['excludedDates'], ['2026-11-25']);
      expect(rule.containsKey('taskId'), isFalse);
    },
  );
}
