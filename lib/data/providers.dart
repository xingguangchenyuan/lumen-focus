import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/data_mutation_gate.dart';
import 'connection.dart';
import 'database.dart';
import 'models.dart';
import 'repository.dart';

final preferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError('Preferences have not been initialized'),
);

final databaseProvider = Provider<FocusDatabase>((ref) {
  final db = FocusDatabase(openDatabaseConnection());
  ref.onDispose(db.close);
  return db;
});

final repositoryProvider = Provider<FocusRepository>(
  (ref) => FocusRepository(ref.watch(databaseProvider)),
);

abstract interface class CalendarBoundaryHandle {
  void cancel();
}

typedef CalendarBoundaryScheduler = CalendarBoundaryHandle Function(
  Duration delay,
  Future<void> Function() onBoundary,
);

class _TimerCalendarBoundaryHandle implements CalendarBoundaryHandle {
  _TimerCalendarBoundaryHandle(Duration delay, Future<void> Function() callback)
    : _timer = Timer(delay, () => unawaited(callback()));

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}

final calendarClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);
final activeCivilDayProvider =
    NotifierProvider<ActiveCivilDayController, DateTime>(
      ActiveCivilDayController.new,
    );

class ActiveCivilDayController extends Notifier<DateTime> {
  @override
  DateTime build() => _civilDate(ref.watch(calendarClockProvider)());

  void refresh() => state = _civilDate(ref.read(calendarClockProvider)());
}

DateTime _civilDate(DateTime value) {
  final local = value.toLocal();
  return DateTime(local.year, local.month, local.day);
}

final calendarBoundarySchedulerProvider = Provider<CalendarBoundaryScheduler>(
  (ref) => _TimerCalendarBoundaryHandle.new,
);
typedef DailyTaskRollover = Future<void> Function(DateTime now);

final dailyRecurrenceCoordinatorProvider = Provider<DailyRecurrenceCoordinator>(
  (ref) {
    final repository = ref.watch(repositoryProvider);
    final coordinator = DailyRecurrenceCoordinator(
      repository: repository,
      rollover: (now) => repository.rolloverRecurringTasks(now: now),
      publishDay: () => ref.read(activeCivilDayProvider.notifier).refresh(),
      now: ref.watch(calendarClockProvider),
      schedule: ref.watch(calendarBoundarySchedulerProvider),
      isBlocked: () => ref.read(dataMutationBlockedProvider),
    );
    ref.onDispose(coordinator.dispose);
    return coordinator;
  },
);

class DailyRecurrenceCoordinator {
  DailyRecurrenceCoordinator({
    required this.repository,
    required this.rollover,
    required this.publishDay,
    required this.now,
    required this.schedule,
    required this.isBlocked,
  });

  final FocusRepository repository;
  DailyTaskRollover rollover;
  final void Function() publishDay;
  final DateTime Function() now;
  final CalendarBoundaryScheduler schedule;
  final bool Function() isBlocked;
  CalendarBoundaryHandle? _timer;
  Future<void> _queue = Future<void>.value();
  bool _disposed = false;

  void start({DailyTaskRollover? rollover}) {
    if (_disposed) return;
    if (rollover != null) this.rollover = rollover;
    _scheduleNextBoundary();
  }

  Future<void> refresh({DailyTaskRollover? rollover}) {
    if (_disposed) return Future<void>.value();
    if (rollover != null) this.rollover = rollover;
    _scheduleNextBoundary();
    return _runRollover();
  }

  void _scheduleNextBoundary() {
    _timer?.cancel();
    if (_disposed) return;
    final current = now().toLocal();
    final next = DateTime(current.year, current.month, current.day + 1);
    _timer = schedule(next.difference(current), () async {
      _timer = null;
      _scheduleNextBoundary();
      try {
        await _runRollover();
      } on Object catch (error) {
        debugPrint('Daily task rollover: $error');
      }
    });
  }

  Future<void> _runRollover() {
    final operation = _queue.then((_) async {
      if (_disposed || isBlocked()) return;
      await rollover(now());
      // The provider may have been disposed while the rollover transaction was
      // in flight; publishing afterwards would read through a dead ref.
      if (!_disposed) publishDay();
    });
    _queue = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}

final tasksProvider = StreamProvider<List<FocusTask>>(
  (ref) => ref.watch(repositoryProvider).watchTasks(),
);
final recurringSeriesProvider = StreamProvider(
  (ref) => ref.watch(repositoryProvider).watchRecurringSeries(),
);
final recurrenceExceptionsProvider = StreamProvider(
  (ref) => ref.watch(repositoryProvider).watchRecurrenceExceptions(),
);

final projectsProvider = StreamProvider<List<FocusProject>>(
  (ref) => ref.watch(repositoryProvider).watchProjects(),
);
final sessionsProvider = StreamProvider<List<FocusSession>>(
  (ref) => ref.watch(repositoryProvider).watchSessions(),
);
final goalsProvider = StreamProvider<List<FocusGoal>>(
  (ref) => ref.watch(repositoryProvider).watchGoals(),
);
final schedulesProvider = StreamProvider<List<FocusSchedule>>(
  (ref) => ref.watch(repositoryProvider).watchSchedules(),
);
final presetsProvider = StreamProvider<List<TimerPreset>>(
  (ref) => ref.watch(repositoryProvider).watchPresets(),
);
