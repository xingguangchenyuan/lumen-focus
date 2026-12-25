import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/settings.dart';
import '../../../core/reminders.dart';
import '../../../core/data_mutation_gate.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import 'timer_state.dart';

export 'timer_state.dart';

const timerStorageKey = 'lumen.timer.v1';

/// Small ports keep deadline/recovery tests independent of platform plugins.
abstract interface class TimerJournal {
  String? read();
  Future<void> write(String json);
}

class PreferencesTimerJournal implements TimerJournal {
  PreferencesTimerJournal(this.preferences);
  final SharedPreferences preferences;

  @override
  String? read() => preferences.getString(timerStorageKey);

  @override
  Future<void> write(String json) async {
    if (!await preferences.setString(timerStorageKey, json)) {
      throw StateError('The timer could not be saved.');
    }
  }
}

abstract interface class TimerSessionWriter {
  Future<void> complete(FocusSession session);
  Future<void> review(FocusSession session);
}

class CallbackTimerSessionWriter implements TimerSessionWriter {
  CallbackTimerSessionWriter({
    required this.onComplete,
    required this.onReview,
  });
  final Future<void> Function(FocusSession) onComplete;
  final Future<void> Function(FocusSession) onReview;

  @override
  Future<void> complete(FocusSession session) => onComplete(session);

  @override
  Future<void> review(FocusSession session) => onReview(session);
}

abstract interface class TimerEffects {
  Future<void> sync(TimerState state, DateTime now, {required bool allowPause});
}

class CallbackTimerEffects implements TimerEffects {
  CallbackTimerEffects(this.callback);
  final Future<void> Function(TimerState, DateTime, bool) callback;

  @override
  Future<void> sync(
    TimerState state,
    DateTime now, {
    required bool allowPause,
  }) => callback(state, now, allowPause);
}

final timerClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
final timerJournalProvider = Provider<TimerJournal>(
  (ref) => PreferencesTimerJournal(ref.read(preferencesProvider)),
);
final timerSessionWriterProvider = Provider<TimerSessionWriter>((ref) {
  final repository = ref.read(repositoryProvider);
  return CallbackTimerSessionWriter(
    onComplete: (session) async => repository.completeSession(session),
    onReview: (session) async => repository.saveSession(session),
  );
});
final timerEffectsProvider = Provider<TimerEffects>((ref) {
  return CallbackTimerEffects((state, now, allowPause) async {
    await ref
        .read(remindersProvider)
        .syncTimer(
          endAt: state.status == TimerStatus.running ? state.endAt : null,
          phase: state.phase,
          remaining: state.remainingAt(now),
          active: state.isActive,
          paused: state.status == TimerStatus.paused,
          allowPause: allowPause,
          taskTitle: state.taskTitle,
          sessionId: state.sessionId ?? state.transitionSessionId,
          revision: state.revision,
          controlGeneration: state.controlGeneration,
          transitionAt: state.controlChangedAt,
          originalDeadline: state.originalDeadline ?? state.endAt,
          reason: TimerReminderReason.values.byName(state.transition.name),
          completion: state.lastCompletion == null
              ? null
              : TimerReminderCompletion(
                  sessionId: state.lastCompletion!.id,
                  deadline: state.lastCompletion!.endedAt,
                  phase: state.lastCompletion!.phase,
                ),
        );
  });
});
final timerConfigurationProvider = Provider<TimerConfiguration>((ref) {
  final settings = ref.watch(settingsProvider);
  return TimerConfiguration(
    focusMinutes: settings.focusMinutes,
    shortBreakMinutes: settings.shortBreakMinutes,
    longBreakMinutes: settings.longBreakMinutes,
    longBreakEvery: settings.longBreakEvery,
    autoStartBreak: settings.autoStartBreak,
    autoStartFocus: settings.autoStartFocus,
    strictMode: settings.strictMode,
  );
});

final timerProvider = NotifierProvider<TimerController, TimerState>(
  TimerController.new,
);

/// A serialized lease around a multi-store import/clear operation. A failed
/// commit remains rollback-capable. Unresolved durable cleanup keeps the timer
/// blocked until the coordinator completes explicit recovery.
class TimerDataChangeCheckpoint {
  TimerDataChangeCheckpoint({
    required Future<void> Function() onCommit,
    required Future<void> Function() onRollback,
    Future<void> Function()? onDiscard,
    Future<void> Function()? onQuarantine,
  }) : _onCommit = onCommit,
       // Keep this public callback name stable for coordinator implementations.
       // ignore: prefer_initializing_formals
       _onRollback = onRollback,
       _onDiscard = onDiscard ?? onCommit,
       _onQuarantine = onQuarantine ?? onDiscard ?? onCommit;
  final Future<void> Function() _onCommit,
      _onRollback,
      _onDiscard,
      _onQuarantine;
  Future<void> _queue = Future.value();
  bool _closed = false;

  Future<void> _serial(Future<void> Function() action) {
    final operation = _queue.then((_) async {
      if (!_closed) await action();
    });
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> commit() => _serial(() async {
    await _onCommit();
    _closed = true;
  });
  Future<void> rollback() => _serial(() async {
    try {
      await _onRollback();
    } finally {
      _closed = true;
    }
  });
  Future<void> discard({bool keepBlocked = false}) => _serial(() async {
    try {
      await (keepBlocked ? _onQuarantine : _onDiscard)();
    } finally {
      _closed = true;
    }
  });
}

/// A stopped non-reviewable completion has no settlement UI to advance it.
/// Preserve the outbox for a safe flush, but expose its next phase as idle.
TimerState _normalizeRecoveredTimer(
  TimerState snapshot,
  TimerConfiguration configuration,
) {
  final reviewableFocus =
      snapshot.phase == TimerPhase.focus &&
      snapshot.settlementPending &&
      snapshot.settlement != null;
  if (snapshot.status != TimerStatus.finished || reviewableFocus) {
    return snapshot.copyWith(nextPhase: null, nextAutoStart: false);
  }
  final phase = snapshot.nextPhase ?? TimerPhase.focus;
  final seconds = configuration.minutesFor(phase) * 60;
  return snapshot.copyWith(
    status: TimerStatus.idle,
    phase: phase,
    plannedSeconds: seconds,
    pausedRemaining: Duration(seconds: seconds),
    sessionId: null,
    startedAt: null,
    endAt: null,
    intervals: const <FocusInterval>[],
    runningSegmentAt: null,
    settlement: null,
    settlementPending: false,
    nextPhase: null,
    nextAutoStart: false,
  );
}

/// Restore a durable recovery checkpoint BEFORE constructing timerProvider.
/// A recovered active timer is paused, never advanced from a stale deadline.
/// Counter rebasing prevents old native controls from matching after recovery.
Future<TimerState> recoverTimerJournal(
  TimerJournal journal,
  TimerState suspended, {
  DateTime? recoveredAt,
  TimerConfiguration configuration = const TimerConfiguration(),
}) async {
  if (suspended.status == TimerStatus.running ||
      suspended.runningSegmentAt != null) {
    throw StateError('Data recovery requires a suspended timer checkpoint.');
  }
  var revision = suspended.revision;
  var generation = suspended.controlGeneration;
  try {
    final current = journal.read();
    if (current != null) {
      final decoded = TimerState.fromJson(
        jsonDecode(current) as Map<String, dynamic>,
      );
      if (decoded.revision > revision) revision = decoded.revision;
      if (decoded.controlGeneration > generation) {
        generation = decoded.controlGeneration;
      }
    }
  } catch (_) {
    // The separately validated recovery checkpoint is authoritative after the
    // old database/settings have been restored, even if the timer slot is bad.
  }
  final normalized = _normalizeRecoveredTimer(suspended, configuration);
  final restored = normalized.copyWith(
    status: normalized.isActive ? TimerStatus.paused : normalized.status,
    endAt: null,
    runningSegmentAt: null,
    nextPhase: null,
    nextAutoStart: false,
    transition: suspended.isActive
        ? TimerTransition.pause
        : TimerTransition.reset,
    transitionSessionId: suspended.sessionId ?? suspended.transitionSessionId,
    controlGeneration: generation + 1,
    revision: revision + 1,
    controlChangedAt: recoveredAt ?? DateTime.now(),
    error: null,
  );
  await journal.write(jsonEncode(restored.toJson()));
  return restored;
}

class TimerController extends Notifier<TimerState> {
  late TimerJournal _journal;
  late TimerSessionWriter _writer;
  late TimerEffects _effects;
  late DateTime Function() _now;
  Future<void> _queue = Future<void>.value();
  String? _lastEffectKey;
  String? _lastEffectError;
  bool _disposed = false;
  Timer? _deadlineWakeup;
  Object? _dataChangeToken;
  bool get dataChangeInProgress => _dataChangeToken != null;

  TimerConfiguration get _configuration => ref.read(timerConfigurationProvider);

  @override
  TimerState build() {
    _journal = ref.read(timerJournalProvider);
    _writer = ref.read(timerSessionWriterProvider);
    _effects = ref.read(timerEffectsProvider);
    _now = ref.read(timerClockProvider);
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _deadlineWakeup?.cancel();
    });
    ref.listen<bool>(dataMutationBlockedProvider, (previous, blocked) {
      if (blocked) {
        _deadlineWakeup?.cancel();
      } else if (!_disposed) {
        // Merely re-arm; do not spuriously retry an existing finished outbox.
        _armDeadline(state);
      }
    });
    ref.listen(timerConfigurationProvider, (previous, next) {
      unawaited(
        _run(() async {
          if (state.status == TimerStatus.idle &&
              previous != null &&
              previous.minutesFor(state.phase) !=
                  next.minutesFor(state.phase)) {
            await _commit(_idleFor(state.phase));
          }
          if (previous != null &&
              previous.strictMode != next.strictMode &&
              state.isActive) {
            await _commit(state, forceControlGeneration: true);
          }
          await _syncEffects(force: true);
          return true;
        }),
      );
    });

    TimerState initial;
    try {
      final saved = _journal.read();
      initial = saved == null
          ? TimerState(
              plannedSeconds: _configuration.minutesFor(TimerPhase.focus) * 60,
            )
          : TimerState.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } catch (_) {
      initial = TimerState(
        plannedSeconds: _configuration.minutesFor(TimerPhase.focus) * 60,
      );
    }
    // A microtask runs only after Riverpod has installed the initial state.
    unawaited(
      Future<void>.microtask(() async {
        if (!_disposed) await reconcile();
      }),
    );
    return initial;
  }

  /// Serializing every command also serializes persistence and notification work.
  Future<bool> _run(Future<bool> Function() action) {
    if (_disposed ||
        _dataChangeToken != null ||
        ref.read(dataMutationBlockedProvider)) {
      return Future.value(false);
    }
    final result = Completer<bool>();
    _queue = _queue.then((_) async {
      if (_disposed ||
          _dataChangeToken != null ||
          ref.read(dataMutationBlockedProvider)) {
        result.complete(false);
        return;
      }
      try {
        result.complete(await action());
      } catch (error) {
        if (!_disposed) state = state.copyWith(error: error.toString());
        result.complete(false);
      }
    });
    return result.future;
  }

  Future<void> _commit(
    TimerState next, {
    bool forceControlGeneration = false,
  }) async {
    // The durable snapshot is written before exposing the transition. A crash
    // between this write and completeSession replays the same outbox ID.
    bool sameInstant(DateTime? a, DateTime? b) =>
        a == null ? b == null : b != null && a.isAtSameMomentAs(b);
    final controlChanged =
        forceControlGeneration ||
        state.sessionId != next.sessionId ||
        state.status != next.status ||
        state.phase != next.phase ||
        !sameInstant(state.endAt, next.endAt) ||
        !sameInstant(state.originalDeadline, next.originalDeadline);
    next = next.copyWith(
      revision: state.revision + 1,
      controlGeneration: state.controlGeneration + (controlChanged ? 1 : 0),
      controlChangedAt: controlChanged ? _now() : state.controlChangedAt,
    );
    await _journal.write(jsonEncode(next.toJson()));
    if (!_disposed) {
      state = next;
      _armDeadline(next);
    }
  }

  void _armDeadline(TimerState snapshot) {
    _deadlineWakeup?.cancel();
    _deadlineWakeup = null;
    if (_disposed ||
        ref.read(dataMutationBlockedProvider) ||
        _dataChangeToken != null ||
        snapshot.status != TimerStatus.running ||
        snapshot.endAt == null) {
      return;
    }
    final delay = snapshot.endAt!.difference(_now());
    // This is only a wake-up signal. The deadline is always re-evaluated and
    // neither a background suspension nor a delayed callback loses time.
    _deadlineWakeup = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (!_disposed) unawaited(reconcile());
    });
  }

  Future<void> _syncEffects({bool force = false, bool strict = false}) async {
    final allowPause =
        !(state.phase == TimerPhase.focus && _configuration.strictMode);
    final key =
        '${state.sessionId}|${state.status.name}|'
        '${state.endAt?.microsecondsSinceEpoch}|$allowPause|${state.transition.name}|'
        '${state.transitionSessionId}|${state.originalDeadline?.microsecondsSinceEpoch}|${state.lastCompletion?.id}|${state.controlGeneration}';
    if (!force && key == _lastEffectKey) return;
    try {
      await _effects.sync(state, _now(), allowPause: allowPause);
      _lastEffectKey = key;
      if (!_disposed &&
          _lastEffectError != null &&
          state.error == _lastEffectError) {
        state = state.copyWith(error: null);
      }
      _lastEffectError = null;
    } catch (error) {
      // Keep the durable countdown authoritative, but clear the success cache:
      // an explicit reconcile must retry even if a forced sync failed for the
      // same state key after an earlier success.
      _lastEffectKey = null;
      _lastEffectError = error.toString();
      if (!_disposed) state = state.copyWith(error: _lastEffectError);
      if (strict) rethrow;
    }
  }

  TimerState _idleFor(TimerPhase phase, {bool clearSettlement = false}) {
    final seconds = _configuration.minutesFor(phase) * 60;
    return state.copyWith(
      status: TimerStatus.idle,
      phase: phase,
      plannedSeconds: seconds,
      pausedRemaining: Duration(seconds: seconds),
      endAt: null,
      startedAt: null,
      sessionId: null,
      note: '',
      nextPhase: null,
      nextAutoStart: false,
      intervals: const <FocusInterval>[],
      runningSegmentAt: null,
      transition: TimerTransition.reconcile,
      transitionSessionId: null,
      originalDeadline: null,
      settlement: clearSettlement ? null : state.settlement,
      settlementPending: clearSettlement ? false : state.settlementPending,
      error: null,
    );
  }

  Future<bool> _flushCompletion() async {
    final pending = state.pendingCompletion;
    if (pending == null) return true;
    await _writer.complete(pending.toSession());
    await _commit(state.copyWith(pendingCompletion: null, error: null));
    return true;
  }

  Future<void> _continueAfterCompletion() async {
    // A lifecycle reconcile may run while an active session is still valid.
    // Only a durable finished snapshot may consume its next-phase marker.
    // Without this guard, a stale nextPhase field could advance a running
    // focus session to a break merely because the app returned to foreground.
    if (state.status != TimerStatus.finished) return;
    final phase = state.nextPhase;
    if (phase == null || state.pendingCompletion != null) return;
    final autoStart = state.nextAutoStart;
    final next = _idleFor(phase);
    if (autoStart) {
      final now = _now();
      final id = newId();
      final deadline = now.add(Duration(seconds: next.plannedSeconds));
      await _commit(
        next.copyWith(
          status: TimerStatus.running,
          sessionId: id,
          startedAt: now,
          endAt: deadline,
          intervals: const <FocusInterval>[],
          runningSegmentAt: now,
          transition: TimerTransition.start,
          transitionSessionId: id,
          originalDeadline: deadline,
        ),
      );
    } else {
      await _commit(next);
    }
    await _syncEffects();
  }

  Future<bool> _start() async {
    if (state.status != TimerStatus.idle) {
      return false;
    }
    // A cold recovered non-reviewable completion may be parked at idle before
    // bootstrap reconciliation. Flush it atomically before accepting a new run.
    await _flushCompletion();
    final now = _now();
    // A cold start may still show yesterday's occurrence; resolve the current
    // day before the session identity is committed.
    if (state.taskId != null) await _refreshTaskOccurrenceForDay(now);
    final id = newId();
    final deadline = now.add(Duration(seconds: state.plannedSeconds));
    await _commit(
      state.copyWith(
        status: TimerStatus.running,
        sessionId: id,
        startedAt: now,
        endAt: deadline,
        intervals: const <FocusInterval>[],
        runningSegmentAt: now,
        note: '',
        transition: TimerTransition.start,
        transitionSessionId: id,
        originalDeadline: deadline,
        pausedRemaining: Duration(seconds: state.plannedSeconds),
        error: null,
      ),
    );
    await _syncEffects();
    return true;
  }

  Future<bool> toggle() => _run(_toggle);

  /// A stale pause/resume action can never toggle a different session or the
  /// opposite state. Identity and expected status are checked under the queue.
  Future<bool> toggleForSession(
    String sessionId, {
    required bool pause,
    Future<bool> Function()? guard,
    int? expectedControlGeneration,
    DateTime? expectedDeadline,
  }) => _run(() async {
    bool matches() =>
        state.sessionId == sessionId &&
        (expectedControlGeneration == null ||
            state.controlGeneration == expectedControlGeneration) &&
        (expectedDeadline == null ||
            (state.endAt ?? state.originalDeadline)?.millisecondsSinceEpoch ==
                expectedDeadline.millisecondsSinceEpoch) &&
        (pause
            ? state.status == TimerStatus.running
            : state.status == TimerStatus.paused);
    if (!matches() || (guard != null && !await guard()) || !matches()) {
      return false;
    }
    return _toggle();
  });

  Future<bool> _toggle() async {
    if (state.status == TimerStatus.running) {
      if (state.remainingAt(_now()) == Duration.zero) {
        await _finish();
        return true;
      }
      if (state.phase == TimerPhase.focus && _configuration.strictMode) {
        return false;
      }
      final now = _now();
      await _commit(
        state.copyWith(
          status: TimerStatus.paused,
          pausedRemaining: state.remainingAt(now),
          intervals: state.closedIntervalsAt(now),
          runningSegmentAt: null,
          transition: TimerTransition.pause,
          transitionSessionId: state.sessionId,
          originalDeadline: state.endAt ?? state.originalDeadline,
          endAt: null,
          error: null,
        ),
      );
      await _syncEffects();
      return true;
    }
    if (state.status == TimerStatus.paused) {
      final now = _now();
      final deadline = now.add(state.pausedRemaining);
      await _commit(
        state.copyWith(
          status: TimerStatus.running,
          endAt: deadline,
          runningSegmentAt: state.intervals == null ? null : now,
          transition: TimerTransition.resume,
          transitionSessionId: state.sessionId,
          originalDeadline: deadline,
          error: null,
        ),
      );
      await _syncEffects();
      return true;
    }
    if (state.status == TimerStatus.finished) return false;
    return _start();
  }

  /// Advancing a recurring task changes only an idle selection. An active
  /// session keeps the task identity under which it began, including midnight.
  Future<bool> refreshTaskOccurrenceForDay(DateTime day) =>
      _run(() => _refreshTaskOccurrenceForDay(day));

  Future<bool> _refreshTaskOccurrenceForDay(DateTime day) async {
    final taskId = state.taskId;
    if (state.status != TimerStatus.idle || taskId == null) return true;
    // The task stream may still be loading during a cold start; consult the
    // store directly instead of silently starting against yesterday's instance.
    final streamed = ref
        .read(tasksProvider)
        .value
        ?.where((task) => task.id == taskId)
        .firstOrNull;
    final repository = ref.read(repositoryProvider);
    final selected = streamed ?? await repository.findTask(taskId);
    if (selected == null || selected.recurrence.trim().isEmpty) return true;
    // A deliberately chosen future occurrence is not stale.
    if (_occursAfter(selected, day)) return true;
    final current = await repository.ensureTaskOccurrenceForDay(taskId, day);
    if (current == null || current.isCompleted || current.id == taskId) {
      return true;
    }
    await _commit(
      state.copyWith(
        taskId: current.id,
        taskTitle: current.title,
        projectId: current.projectId,
      ),
    );
    return true;
  }

  /// True when [task] belongs to a civil day after [day], so it is a planned
  /// occurrence rather than a stale one from an earlier day.
  static bool _occursAfter(FocusTask task, DateTime day) {
    final today = DateTime(day.year, day.month, day.day);
    final key = task.occurrenceKey;
    DateTime? occurrence;
    if (key != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) {
      occurrence = DateTime.tryParse(key);
    }
    final due = task.dueAt;
    occurrence ??= due == null ? null : DateTime(due.year, due.month, due.day);
    return occurrence != null && occurrence.isAfter(today);
  }

  Future<bool> selectTask(String? taskId) => _run(() async {
    if (state.status != TimerStatus.idle) return false;
    return _selectTask(taskId);
  });

  Future<bool> _selectTask(String? taskId) async {
    FocusTask? task;
    var tasks = <FocusTask>[];
    if (taskId != null) {
      // Riverpod 3 pauses unobserved streams. Hold a subscription while a
      // notification/deep link selects a task before its page is mounted.
      final subscription = ref.listen(tasksProvider, (previous, next) {});
      try {
        tasks =
            ref.read(tasksProvider).value ??
            await ref.read(tasksProvider.future);
      } finally {
        subscription.close();
      }
    }
    for (final candidate in tasks) {
      if (candidate.id == taskId && !candidate.isCompleted) {
        task = candidate;
        break;
      }
    }
    if (taskId != null && task == null) return false;
    await _commit(
      state.copyWith(
        taskId: task?.id,
        taskTitle: task?.title,
        projectId: task?.projectId,
        error: null,
      ),
    );
    return true;
  }

  /// Appends a quick thought to the active focus session's durable journal.
  /// Notes are carried by the completion outbox into the existing session
  /// record, so no database migration is needed.
  Future<bool> addFocusNote(String text) => _run(() async {
    final note = text.trim();
    if (note.isEmpty ||
        state.phase != TimerPhase.focus ||
        !state.isActive ||
        state.sessionId == null) {
      return false;
    }
    final combined = state.note.isEmpty ? note : '${state.note}\n$note';
    if (combined.length > 50000) return false;
    await _commit(state.copyWith(note: combined, error: null));
    return true;
  });

  Future<bool> startForTask(String? taskId) => _run(() async {
    if (state.status != TimerStatus.idle || state.settlementPending) {
      return false;
    }
    if (!await _selectTask(taskId)) return false;
    await _commit(_idleFor(TimerPhase.focus));
    return _start();
  });

  Future<bool> setPhase(TimerPhase phase) => _run(() async {
    if (state.status != TimerStatus.idle) return false;
    if (state.phase == phase) return true;
    await _commit(_idleFor(phase));
    // Local timer state is now durable and visible. Reminder reconciliation is
    // independent of choosing the next phase and must not delay the interaction.
    unawaited(_syncEffects());
    return true;
  });

  Future<bool> adjustMinutes(int minutes) => _run(() async {
    if (state.status != TimerStatus.idle) return false;
    final seconds =
        minutes.clamp(1, _configuration.maxMinutesFor(state.phase)) * 60;
    await _commit(
      state.copyWith(
        plannedSeconds: seconds,
        pausedRemaining: Duration(seconds: seconds),
        error: null,
      ),
    );
    return true;
  });

  Future<bool> reconcile() => _run(() async {
    await _flushCompletion();
    await _continueAfterCompletion();
    if (state.status == TimerStatus.running &&
        state.remainingAt(_now()) == Duration.zero) {
      await _finish();
    } else {
      _armDeadline(state);
      // Platform notification/foreground-service IPC must not hold the command
      // queue. In particular, the idle phase selector should respond while a
      // slow startup permission query or plugin initialization is pending.
      unawaited(_syncEffects());
    }
    return true;
  });

  Future<void> _finish({bool continueAfter = true}) async {
    if (state.status != TimerStatus.running || state.sessionId == null) return;
    final completion = _completion(completed: true);
    final rounds =
        state.completedRounds + (state.phase == TimerPhase.focus ? 1 : 0);
    final isFocus = state.phase == TimerPhase.focus;
    final nextPhase = isFocus
        ? _configuration.breakAfter(rounds)
        : TimerPhase.focus;
    final autoStart = isFocus
        ? _configuration.autoStartBreak
        : _configuration.autoStartFocus;
    await _commit(
      state.copyWith(
        status: TimerStatus.finished,
        endAt: null,
        pausedRemaining: Duration.zero,
        pendingCompletion: completion,
        intervals: completion.intervals,
        runningSegmentAt: null,
        lastCompletion: completion,
        transition: TimerTransition.complete,
        transitionSessionId: completion.id,
        originalDeadline: completion.endedAt,
        completedRounds: rounds,
        settlement: isFocus ? completion : state.settlement,
        settlementPending: isFocus || state.settlementPending,
        nextPhase: !isFocus || autoStart ? nextPhase : null,
        nextAutoStart: autoStart,
        error: null,
      ),
    );
    await _syncEffects();
    await _flushCompletion();
    // Persist the continuation as well: a crash after the transaction must
    // neither leave a finished break stuck nor replay already elapsed cycles.
    if (continueAfter) await _continueAfterCompletion();
  }

  TimerCompletion _completion({required bool completed}) {
    final end = completed ? state.endAt! : _now();
    final intervals = state.closedIntervalsAt(end);
    // Sum microseconds first: flooring each short segment would lose work.
    final actual = intervals == null
        ? completed
              ? state.plannedSeconds
              : (state.plannedSeconds -
                        state.remainingAt(end).inMicroseconds / 1000000)
                    .floor()
                    .clamp(0, state.plannedSeconds)
        : intervals.fold<int>(
                0,
                (total, part) =>
                    total +
                    part.endedAt.difference(part.startedAt).inMicroseconds,
              ) ~/
              1000000;
    return TimerCompletion(
      id: state.sessionId!,
      phase: state.phase,
      startedAt: state.startedAt!,
      endedAt: end,
      plannedSeconds: state.plannedSeconds,
      actualSeconds: actual,
      taskId: state.taskId,
      taskTitle: state.taskTitle,
      projectId: state.projectId,
      completed: completed,
      note: state.note,
      intervals: intervals,
    );
  }

  /// A skipped interval is recorded as incomplete and never earns a pomodoro.
  Future<bool> skip() => _run(() async {
    if (state.pendingCompletion != null ||
        state.status == TimerStatus.finished) {
      return false;
    }
    final previousPhase = state.phase;
    if (state.isActive) {
      if (state.status == TimerStatus.running &&
          state.remainingAt(_now()) == Duration.zero) {
        await _finish();
        return true;
      }
      final completion = _completion(completed: false);
      await _commit(
        state.copyWith(
          pendingCompletion: completion,
          intervals: completion.intervals,
          runningSegmentAt: null,
          transition: TimerTransition.abandon,
          transitionSessionId: completion.id,
          originalDeadline: state.endAt ?? state.originalDeadline,
          status: TimerStatus.finished,
          endAt: null,
          nextPhase: previousPhase == TimerPhase.focus
              ? _configuration.breakAfter(state.completedRounds)
              : TimerPhase.focus,
          nextAutoStart: false,
        ),
      );
      await _syncEffects();
      await _flushCompletion();
      await _continueAfterCompletion();
      return true;
    }
    await _commit(
      _idleFor(
        previousPhase == TimerPhase.focus
            ? _configuration.breakAfter(state.completedRounds)
            : TimerPhase.focus,
      ),
    );
    await _syncEffects();
    return true;
  });

  Future<bool> abandon() => _run(() async {
    if (!state.isActive) return false;
    if (state.status == TimerStatus.running &&
        state.remainingAt(_now()) == Duration.zero) {
      await _finish();
      return true;
    }
    final completion = _completion(completed: false);
    await _commit(
      state.copyWith(
        pendingCompletion: completion,
        intervals: completion.intervals,
        runningSegmentAt: null,
        transition: TimerTransition.abandon,
        transitionSessionId: completion.id,
        originalDeadline: state.endAt ?? state.originalDeadline,
        status: TimerStatus.finished,
        endAt: null,
        nextPhase: TimerPhase.focus,
        nextAutoStart: false,
        settlement: null,
        settlementPending: false,
      ),
    );
    await _syncEffects();
    await _flushCompletion();
    await _continueAfterCompletion();
    return true;
  });

  Future<bool> setImmersive(bool value) => _run(() async {
    await _commit(state.copyWith(immersive: value));
    return true;
  });

  Future<bool> dismissSettlement() => _run(() async {
    await _commit(state.copyWith(settlementPending: false));
    return true;
  });

  Future<bool> saveReview({
    required String note,
    int? rating,
    String? sessionId,
  }) => _run(() async {
    await _flushCompletion();
    final completion = state.settlement;
    if (completion == null ||
        (sessionId != null && completion.id != sessionId)) {
      return false;
    }
    final reviewed = completion.withReview(note, rating);
    await _writer.review(reviewed.toSession());
    await _commit(state.copyWith(settlement: reviewed, error: null));
    return true;
  });

  Future<bool> startBreak() => _run(() async {
    await _flushCompletion();
    if (state.isActive) {
      await _commit(state.copyWith(settlementPending: false));
      return true;
    }
    await _commit(
      _idleFor(
        _configuration.breakAfter(state.completedRounds),
        clearSettlement: true,
      ),
    );
    return _start();
  });

  Future<bool> startAnother() => _run(() async {
    await _flushCompletion();
    // Auto-started breaks can be replaced explicitly by "another focus".
    if (state.isActive && state.phase == TimerPhase.focus) return false;
    if (state.isActive) {
      final completion = _completion(completed: false);
      await _commit(
        state.copyWith(
          status: TimerStatus.finished,
          pendingCompletion: completion,
          intervals: completion.intervals,
          runningSegmentAt: null,
          endAt: null,
          transition: TimerTransition.abandon,
          transitionSessionId: completion.id,
          originalDeadline: state.endAt ?? state.originalDeadline,
          nextPhase: null,
          nextAutoStart: false,
        ),
      );
      await _syncEffects();
      await _flushCompletion();
    }
    final previousId = state.sessionId;
    final previousDeadline = state.endAt ?? state.originalDeadline;
    await _commit(
      _idleFor(TimerPhase.focus, clearSettlement: true).copyWith(
        transition: previousId == null
            ? TimerTransition.reconcile
            : TimerTransition.abandon,
        transitionSessionId: previousId,
        originalDeadline: previousDeadline,
      ),
    );
    await _syncEffects();
    return _start();
  });

  Future<T> _dataCommand<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        if (_disposed) throw StateError('Timer has been disposed.');
        result.complete(await action());
      } catch (error, stack) {
        if (!_disposed) state = state.copyWith(error: error.toString());
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  TimerState _emptyForDataChange() {
    final seconds = _configuration.minutesFor(TimerPhase.focus) * 60;
    return TimerState(
      plannedSeconds: seconds,
      pausedRemaining: Duration(seconds: seconds),
      transition: TimerTransition.reset,
      transitionSessionId: state.sessionId ?? state.transitionSessionId,
      originalDeadline: state.endAt ?? state.originalDeadline,
    );
  }

  TimerState _suspendAt(TimerState snapshot, DateTime at) =>
      snapshot.status != TimerStatus.running
      ? snapshot
      : snapshot.copyWith(
          status: TimerStatus.paused,
          pausedRemaining: snapshot.remainingAt(at),
          intervals: snapshot.closedIntervalsAt(at),
          runningSegmentAt: null,
          endAt: null,
        );

  TimerState _resumeCheckpoint(TimerState snapshot, bool wasRunning) {
    if (!wasRunning) return _normalizeRecoveredTimer(snapshot, _configuration);
    final now = _now();
    final deadline = now.add(snapshot.pausedRemaining);
    return snapshot.copyWith(
      status: TimerStatus.running,
      endAt: deadline,
      runningSegmentAt: snapshot.intervals == null ? null : now,
      transition: TimerTransition.resume,
      transitionSessionId: snapshot.sessionId,
      originalDeadline: deadline,
    );
  }

  /// Quiesce the timer before the coordinator snapshots/replaces the database.
  /// Pending work must flush first. The empty durable journal cannot replay old
  /// pending work into a successfully replaced database after process death.
  /// The lease preserves the old active timer for an in-process rollback.
  Future<TimerDataChangeCheckpoint> prepareDataChange({
    bool discardPending = false,
    Future<void> Function(TimerState suspended, bool wasRunning)? beforeQuiesce,
    Future<void> Function()? beforeCommitRelease,
    Future<void> Function()? beforeRollbackRelease,
  }) => _dataCommand(() async {
    if (_dataChangeToken != null) {
      throw StateError('A timer data change is already in progress.');
    }
    final token = Object();
    _dataChangeToken = token;
    _deadlineWakeup?.cancel();
    TimerState? checkpoint;
    var wasRunning = false;
    var quiesceAttempted = false;
    try {
      if (!discardPending) {
        await _flushCompletion();
        if (state.status == TimerStatus.running &&
            state.remainingAt(_now()) == Duration.zero) {
          await _finish(continueAfter: false);
        }
      }
      wasRunning = state.status == TimerStatus.running;
      checkpoint = _suspendAt(state, _now());
      // The coordinator persists old DB/settings/prefs + this paused journal
      // while the old timer slot still exists. Failure here changes no slot.
      if (beforeQuiesce != null) await beforeQuiesce(checkpoint, wasRunning);
      quiesceAttempted = true;
      await _commit(_emptyForDataChange());
      await _syncEffects(force: true, strict: true);
    } catch (error, stack) {
      // The shared mutation gate remains active while the coordinator checks
      // whether a failed preparation published a marker. If quiescence started,
      // also retain our private token until explicit persistent recovery.
      var keepBlocked =
          beforeQuiesce != null && checkpoint != null && quiesceAttempted;
      if (!keepBlocked) {
        try {
          if (quiesceAttempted && checkpoint != null) {
            await _commit(_resumeCheckpoint(checkpoint, wasRunning));
            await _syncEffects(force: true, strict: true);
          }
        } catch (restoreError) {
          keepBlocked = true;
          if (!_disposed && checkpoint != null) {
            state = checkpoint.copyWith(error: restoreError.toString());
          }
        }
      }
      if (keepBlocked) {
        _deadlineWakeup?.cancel();
      } else {
        _dataChangeToken = null;
        _armDeadline(state);
      }
      Error.throwWithStackTrace(error, stack);
    }
    final suspended = checkpoint;
    return TimerDataChangeCheckpoint(
      onCommit: () => _dataCommand(() async {
        if (!identical(_dataChangeToken, token)) {
          throw StateError('Expired timer data-change lease.');
        }
        // Settings may have changed during import; reset using their new values.
        await _commit(_emptyForDataChange());
        await _syncEffects(force: true, strict: true);
        if (beforeCommitRelease != null) await beforeCommitRelease();
        _dataChangeToken = null;
        _armDeadline(state);
      }),
      onDiscard: () => _dataCommand(() async {
        if (!identical(_dataChangeToken, token)) return;
        // Call before rollback when the database's compensation is uncertain.
        // Prepare and failed commits leave durable idle, so no IO is needed.
        if (state.isActive || state.pendingCompletion != null) {
          throw StateError(
            'Cannot discard a checkpoint after restoring its timer.',
          );
        }
        _dataChangeToken = null;
        _armDeadline(state);
      }),
      onQuarantine: () => _dataCommand(() async {
        if (!identical(_dataChangeToken, token)) return;
        // A prepared marker remains unresolved. Hold the write exclusion even
        // if the UI gate is dismissed or a lifecycle/deadline event arrives.
        _deadlineWakeup?.cancel();
      }),
      onRollback: () => _dataCommand(() async {
        if (!identical(_dataChangeToken, token)) return;
        try {
          if (beforeRollbackRelease != null) {
            // All fallible work precedes marker removal. Durable rollback ends
            // parked, so a failed post-cleanup resume cannot create an unmarked
            // running timer. The user can explicitly continue after recovery.
            await _commit(_normalizeRecoveredTimer(suspended, _configuration));
            await _flushCompletion();
            await _syncEffects(force: true, strict: true);
            await beforeRollbackRelease();
          } else {
            await _commit(_resumeCheckpoint(suspended, wasRunning));
            await _flushCompletion();
            await _syncEffects(force: true, strict: true);
          }
          _dataChangeToken = null;
          _armDeadline(state);
        } catch (error) {
          if (!_disposed && state.status == TimerStatus.idle) {
            state = suspended.copyWith(
              nextPhase: null,
              nextAutoStart: false,
              error: error.toString(),
            );
          }
          _deadlineWakeup?.cancel();
          rethrow;
        }
      }),
    );
  });

  /// Running-process counterpart of recoverTimerJournal. The coordinator must
  /// restore the matching old DB/settings first and keep its global gate held.
  Future<void> recoverDataChangeTimer(
    TimerState suspended, {
    Future<void> Function()? beforeRelease,
  }) => _dataCommand(() async {
    _dataChangeToken = Object();
    _deadlineWakeup?.cancel();
    try {
      final restored = await recoverTimerJournal(
        _journal,
        suspended,
        recoveredAt: _now(),
        configuration: _configuration,
      );
      if (!_disposed) state = restored;
      // The matching old database has already been restored by the coordinator.
      // Clear a retained failed-clear outbox before returning usable idle state.
      await _flushCompletion();
      _lastEffectKey = null;
      await _syncEffects(force: true, strict: true);
      if (beforeRelease != null) await beforeRelease();
      _dataChangeToken = null;
      _armDeadline(state);
    } catch (_) {
      // Keep the exclusion on any unresolved persistence/platform/marker error.
      _deadlineWakeup?.cancel();
      rethrow;
    }
  });

  /// Legacy direct reset remains safe: an import must not erase pending work.
  Future<void> resetForDataChange() async {
    final checkpoint = await prepareDataChange();
    try {
      await checkpoint.commit();
    } catch (_) {
      await checkpoint.rollback();
      rethrow;
    }
  }
}
