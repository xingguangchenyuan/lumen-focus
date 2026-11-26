import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';

import 'timer_provider_test.dart'
    show MemoryJournal, MemorySessions, RecordingEffects;

class _NoopBoundary implements CalendarBoundaryHandle {
  @override
  void cancel() {}
}

void main() {
  for (final status in [
    TimerStatus.idle,
    TimerStatus.running,
    TimerStatus.paused,
  ]) {
    test('daily selection advances only while $status is idle', () async {
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      var now = DateTime(2026, 11, 24, 23, 50);
      await repository.saveTask(
        FocusTask(
          id: 'yesterday',
          title: 'Read two chapters',
          createdAt: now,
          dueAt: DateTime(2026, 11, 24),
          recurrence: 'daily',
          estimatedPomodoros: 2,
          completedPomodoros: 2,
        ),
      );
      final journal = MemoryJournal();
      final writer = MemorySessions();
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          timerClockProvider.overrideWithValue(() => now),
          timerJournalProvider.overrideWithValue(journal),
          timerSessionWriterProvider.overrideWithValue(writer),
          timerEffectsProvider.overrideWithValue(RecordingEffects()),
          timerConfigurationProvider.overrideWithValue(
            const TimerConfiguration(focusMinutes: 25),
          ),
        ],
      );
      final subscription = container.listen(timerProvider, (_, _) {});
      try {
        final timer = container.read(timerProvider.notifier);
        await timer.reconcile();
        expect(await timer.selectTask('yesterday'), isTrue);
        if (status != TimerStatus.idle) await timer.toggle();
        if (status == TimerStatus.paused) await timer.toggle();
        final before = container.read(timerProvider);
        final beforeJournal = journal.data;
        now = DateTime(2026, 11, 25, 0, 1);
        await repository.rolloverRecurringTasks(now: now);
        final today = await repository.findTaskOccurrenceForDay(
          'yesterday',
          now,
        );
        expect(today, isNotNull);
        expect(today!.completedPomodoros, 0);
        expect(await timer.refreshTaskOccurrenceForDay(now), isTrue);
        final after = container.read(timerProvider);
        expect(after.status, status);
        if (status == TimerStatus.idle) {
          expect(after.taskId, today.id);
          expect(after.taskTitle, 'Read two chapters');
          expect(await timer.toggle(), isTrue);
          expect(container.read(timerProvider).taskId, today.id);
        } else {
          expect(after.taskId, 'yesterday');
          expect(after.sessionId, before.sessionId);
          expect(after.endAt, before.endAt);
          expect(after.pausedRemaining, before.pausedRemaining);
          expect(after.controlGeneration, before.controlGeneration);
          expect(journal.data, beforeJournal);
        }
        expect(writer.calls, 0);
        final old = (await repository.watchTasks().first).singleWhere(
          (task) => task.id == 'yesterday',
        );
        expect(old.completedPomodoros, 2);
      } finally {
        subscription.close();
        container.dispose();
        await database.close();
      }
    });
  }

  test(
    'cold start with a loading task stream starts the current occurrence',
    () async {
      final database = FocusDatabase(NativeDatabase.memory());
      final repository = FocusRepository(database);
      final yesterday = DateTime(2026, 11, 24, 9);
      final now = DateTime(2026, 11, 25, 9);
      await repository.saveTask(
        FocusTask(
          id: 'stale',
          title: 'Read twice',
          createdAt: yesterday,
          dueAt: yesterday,
          recurrence: 'daily',
          estimatedPomodoros: 2,
          completedPomodoros: 2,
        ),
      );
      await repository.rolloverRecurringTasks(now: now);
      final today = await repository.findTaskOccurrenceForDay('stale', now);
      expect(today, isNotNull);
      expect(today!.completedPomodoros, 0);
      final journal = MemoryJournal()
        ..data = jsonEncode(
          const TimerState(taskId: 'stale', taskTitle: 'Read twice').toJson(),
        );
      // The task stream has never emitted: only the store can resolve the day.
      final loading = StreamController<List<FocusTask>>();
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          tasksProvider.overrideWith((ref) => loading.stream),
          timerClockProvider.overrideWithValue(() => now),
          timerJournalProvider.overrideWithValue(journal),
          timerSessionWriterProvider.overrideWithValue(MemorySessions()),
          timerEffectsProvider.overrideWithValue(RecordingEffects()),
          timerConfigurationProvider.overrideWithValue(
            const TimerConfiguration(focusMinutes: 25),
          ),
        ],
      );
      final subscription = container.listen(timerProvider, (_, _) {});
      try {
        final timer = container.read(timerProvider.notifier);
        await timer.reconcile();
        expect(container.read(timerProvider).taskId, 'stale');
        expect(await timer.toggle(), isTrue);
        final started = container.read(timerProvider);
        expect(started.status, TimerStatus.running);
        expect(
          started.taskId,
          today.id,
          reason: 'A new session must not be attributed to yesterday',
        );
      } finally {
        subscription.close();
        container.dispose();
        await loading.close();
        await database.close();
      }
    },
  );

  test('a disposed coordinator does not publish the new day', () async {
    final database = FocusDatabase(NativeDatabase.memory());
    final repository = FocusRepository(database);
    addTearDown(database.close);
    final gate = Completer<void>();
    var published = 0;
    final coordinator = DailyRecurrenceCoordinator(
      repository: repository,
      rollover: (_) async => gate.future,
      publishDay: () => published++,
      now: () => DateTime(2026, 11, 25, 0, 1),
      schedule: (_, _) => _NoopBoundary(),
      isBlocked: () => false,
    );
    final pending = coordinator.refresh();
    coordinator.dispose();
    gate.complete();
    await pending;
    expect(published, 0);
  });
}
