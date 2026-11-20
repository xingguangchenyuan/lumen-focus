import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/settings/providers/backup_codec.dart';
import 'package:lumen_focus/features/settings/providers/backup_recovery.dart';
import 'package:lumen_focus/features/settings/providers/backup_service.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/wallpaper/providers/wallpaper_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../timer/timer_provider_test.dart' show MemoryJournal, RecordingEffects;
import 'backup_service_test.dart'
    show
        MemoryBackupRecoveryStore,
        MemoryRepository,
        TestStorage,
        databaseWithTask;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'export rejects a cyclic snapshot before handing bytes to the caller',
    () async {
      final repository = MemoryRepository();
      final rows = repository.snapshot['tasks'] as List;
      rows.single['parentId'] = 'original';
      final h = await _BackupHarness.create(repository: repository);
      await expectLater(h.backup.export(), throwsFormatException);
      expect(h.container.read(backupMutationInProgressProvider), isFalse);
    },
  );

  test(
    'v2 export preserves deep acyclic tasks and exact intervals on restore',
    () async {
      final h = await _BackupHarness.create();
      var parentId = 'original';
      for (var level = 1; level <= 5; level++) {
        final id = 'level-$level';
        await h.repository.saveTask(
          FocusTask(id: id, title: id, createdAt: h.now, parentId: parentId),
        );
        parentId = id;
      }
      await h.repository.saveTask(
        FocusTask(
          id: 'orphan',
          title: 'Historical orphan',
          createdAt: h.now,
          parentId: 'deleted-parent',
        ),
      );
      final id = await h.createPendingCompletion();
      expect(await h.timer.reconcile(), isTrue);

      final backup = h.backup.inspect(await h.backup.export());
      expect(backup.database['version'], 2);
      expect(backup.taskCount, 7);
      expect(backup.sessionCount, 1);
      final before = (await h.repository.watchSessions().first).single;
      expect(before.intervals, isNotNull);
      await h.backup.clear();
      await h.backup.restore(backup);
      final after = (await h.repository.watchSessions().first).single;
      expect(after.id, id);
      expect(after.toJson(), before.toJson());
      final tasks = await h.repository.watchTasks().first;
      expect(
        tasks.singleWhere((task) => task.id == 'level-5').parentId,
        'level-4',
      );
      expect(
        tasks.singleWhere((task) => task.id == 'orphan').parentId,
        'deleted-parent',
      );
    },
  );

  test(
    'repository-only v1 backups preserve settings and decode legacy sessions',
    () async {
      final h = await _BackupHarness.create();
      final legacy = databaseWithTask('old-backup');
      final startedAt = h.now;
      final endedAt = startedAt.add(const Duration(minutes: 1));
      legacy['sessions'] = [
        {
          'id': 'legacy-session',
          'phase': 'focus',
          'startedAt': startedAt.toIso8601String(),
          'endedAt': endedAt.toIso8601String(),
          'plannedSeconds': 60,
          'actualSeconds': 60,
        },
      ];
      final settings = h.container.read(settingsProvider.notifier);
      await settings.update((state) => state.copyWith(focusMinutes: 50));
      final decoded = h.backup.inspect(utf8.encode(jsonEncode(legacy)));
      await h.backup.restore(decoded);
      expect(h.container.read(settingsProvider).focusMinutes, 50);
      final sessions = await h.repository.watchSessions().first;
      expect(sessions.single.id, 'legacy-session');
      expect(sessions.single.intervals, isNull);
    },
  );

  test('invalid v2 intervals fail before acquiring the timer lease', () async {
    final h = await _BackupHarness.create();
    expect(await h.timer.toggle(), isTrue);
    final journalBefore = h.journal.data;
    final database = databaseWithTask('invalid')..['version'] = 2;
    final endedAt = h.now.add(const Duration(minutes: 1));
    final interval = FocusInterval(startedAt: h.now, endedAt: endedAt);
    database['sessions'] = [
      FocusSession(
        id: 'invalid-intervals',
        phase: TimerPhase.focus,
        startedAt: h.now,
        endedAt: endedAt,
        plannedSeconds: 60,
        actualSeconds: 120,
        intervals: [interval, interval],
      ).toJson(),
    ];
    await expectLater(
      h.backup.restore(BackupBundle(database: database)),
      throwsFormatException,
    );
    expect(h.journal.data, journalBefore);
    expect(h.db.replacements, 0);
    expect(h.container.read(backupMutationInProgressProvider), isFalse);
  });

  test('a persistently failed outbox flush aborts before replacement and releases the backup gate', () async {
    final h = await _BackupHarness.create();
    final id = await h.createPendingCompletion(flushFailures: 2);
    final journalBefore = h.journal.data;
    await expectLater(h.backup.restore(_replacement()), throwsStateError);
    expect(h.db.replacements, 0);
    expect(h.journal.data, journalBefore);
    expect(h.savedTimer.pendingCompletion?.id, id);
    expect(h.container.read(backupMutationInProgressProvider), isFalse);
    expect(await h.timer.reconcile(), isTrue);
    expect(await h.sessionIds, [id]);
  });

  test(
    'settings failure retains a flushed completion and releases recovery lease',
    () async {
      final h = await _BackupHarness.create();
      final id = await h.createPendingCompletion();
      h.settings.failNextNinetyAfterWrite = true;
      await expectLater(h.backup.restore(_replacement()), throwsStateError);
      expect(h.db.replacements, 0);
      expect(h.container.read(settingsProvider).focusMinutes, 25);
      expect(h.preferences.getStringList('goal_badges'), ['original-badge']);
      expect(await h.sessionIds, [id]);
      expect(h.savedTimer.pendingCompletion, isNull);
      expect(h.container.read(backupMutationInProgressProvider), isFalse);
      expect(await h.timer.reconcile(), isTrue);
      expect(await h.sessionIds, [id]);
    },
  );

  test('database replacement failure restores data and settings after completion flush', () async {
    final h = await _BackupHarness.create();
    final id = await h.createPendingCompletion();
    h.db.failNextReplacementAfterWrite = true;
    await expectLater(h.backup.restore(_replacement()), throwsStateError);
    expect(h.db.replacements, 2);
    expect(await h.taskIds, ['original']);
    expect(await h.sessionIds, [id]);
    expect(h.container.read(settingsProvider).focusMinutes, 25);
    expect(h.preferences.getStringList('goal_badges'), ['original-badge']);
    expect(h.savedTimer.pendingCompletion, isNull);
    expect(h.container.read(backupMutationInProgressProvider), isFalse);
  });

  test('failed restore parks an unelapsed timer with its original ID and remaining time', () async {
    final h = await _BackupHarness.create();
    expect(await h.timer.toggle(), isTrue);
    final id = h.state.sessionId;
    h.now = h.now.add(const Duration(seconds: 20));
    final barrier = h.db.blockReplacement();
    h.db.failNextReplacementAfterWrite = true;
    final result = expectLater(
      h.backup.restore(_replacement()),
      throwsStateError,
    );
    try {
      await barrier.entered.future;
      expect(h.container.read(backupMutationInProgressProvider), isTrue);
      expect(await h.timer.toggle(), isFalse);
      h.now = h.now.add(const Duration(hours: 2));
    } finally {
      barrier.release.complete();
    }
    await result;
    expect(h.state.status, TimerStatus.paused);
    expect(h.savedTimer.sessionId, id);
    expect(h.state.remainingAt(h.now), const Duration(seconds: 40));
    expect(await h.sessionIds, isEmpty);
    expect(h.container.read(backupMutationInProgressProvider), isFalse);
    expect(await h.timer.toggle(), isTrue);
    expect(h.state.status, TimerStatus.running);
  });

  test(
    'a journal commit failure restores the database and the suspended timer',
    () async {
      final h = await _BackupHarness.create();
      expect(await h.timer.toggle(), isTrue);
      final id = h.state.sessionId;
      final barrier = h.db.blockReplacement();
      final restore = expectLater(
        h.backup.restore(_replacement()),
        throwsStateError,
      );
      try {
        await barrier.entered.future;
        h.journal.failNextWrite = true;
      } finally {
        barrier.release.complete();
      }
      await restore;
      expect(await h.taskIds, ['original']);
      expect(h.preferences.getStringList('goal_badges'), ['original-badge']);
      expect(h.savedTimer.sessionId, id);
      expect(h.savedTimer.status, TimerStatus.paused);
      expect(h.container.read(backupMutationInProgressProvider), isFalse);
      expect(await h.timer.toggle(), isTrue);
    },
  );

  test('queued restores block timer starts and never replay the old completion into imported data', () async {
    final h = await _BackupHarness.create();
    final id = await h.createPendingCompletion();
    final barrier = h.db.blockReplacement();
    final first = h.backup.restore(_replacement());
    Future<void>? second;
    Future<Uint8List>? exported;
    Future<void>? observer;
    var observerRan = false;
    try {
      await barrier.entered.future;
      expect(await h.sessionIds, [id]);
      expect(h.container.read(backupMutationInProgressProvider), isTrue);
      expect(await h.timer.toggle(), isFalse);
      expect(await h.timer.reconcile(), isFalse);
      second = h.backup.restore(_replacement(title: 'second'));
      exported = h.backup.export();
      observer = h.backup.withStableData(() async {
        observerRan = true;
        expect(await h.taskIds, ['second']);
        expect(h.preferences.getStringList('goal_badges'), ['imported-badge']);
      });
      await Future<void>.delayed(Duration.zero);
      expect(h.db.replacements, 1);
      expect(observerRan, isFalse);
    } finally {
      barrier.release.complete();
    }
    await first;
    await second;
    final finalBackup = h.backup.inspect(await exported);
    await observer;
    expect(observerRan, isTrue);
    expect((finalBackup.database['tasks'] as List).single['id'], 'second');
    expect(h.db.replacements, 2);
    expect(h.state.status, TimerStatus.idle);
    expect(h.savedTimer.pendingCompletion, isNull);
    await h.timer.reconcile();
    expect(await h.sessionIds, isEmpty);
    expect(h.db.completionCalls, 2);
    expect(h.container.read(backupMutationInProgressProvider), isFalse);
  });

  test('confirmed clear can discard an outbox item whose writer remains unavailable', () async {
    final h = await _BackupHarness.create();
    await h.createPendingCompletion(flushFailures: 2);
    await h.backup.clear();
    expect(h.db.completionCalls, 1);
    expect(await h.taskIds, isEmpty);
    expect(await h.sessionIds, isEmpty);
    expect(h.savedTimer.pendingCompletion, isNull);
    expect(h.state.status, TimerStatus.idle);
    expect(h.storage.clears, 1);
  });

  test(
    'startup rolls back a prepared file journal before loading the timer',
    () async {
      final directory = await Directory.systemTemp.createTemp('lumen-backup-');
      addTearDown(() => directory.delete(recursive: true));
      FileBackupRecoveryStore openStore() =>
          FileBackupRecoveryStore(directory: () async => directory);
      final h = await _BackupHarness.create(recoveryStore: openStore());
      expect(await h.timer.toggle(), isTrue);
      final id = h.state.sessionId;
      h.now = h.now.add(const Duration(seconds: 20));
      await h.timer.prepareDataChange(
        beforeQuiesce: (suspended, running) async {
          expect(running, isTrue);
          expect(h.savedTimer.status, TimerStatus.running);
          await h.recoveryStore.write(
            PreparedBackupRecovery(
              database: await h.repository.exportSnapshot(),
              settings: h.container.read(settingsProvider).toJson(),
              preferences: {
                'goal_badges': ['original-badge'],
              },
              timer: suspended,
            ),
          );
        },
      );
      expect(h.savedTimer.status, TimerStatus.idle);
      await h.repository.replaceSnapshot(
        databaseWithTask('partially-imported'),
      );
      await h.settings.update((state) => state.copyWith(focusMinutes: 90));
      await h.preferences.setStringList('goal_badges', ['imported-badge']);
      h.now = h.now.add(const Duration(hours: 3));

      final restarted = h.restart(store: openStore());
      expect(restarted.read(timerProvider.exists), isFalse);
      await restarted.read(backupServiceProvider).recoverPendingDataChange();
      expect(restarted.read(timerProvider.exists), isFalse);
      expect(await h.taskIds, ['original']);
      expect(restarted.read(settingsProvider).focusMinutes, 25);
      expect(h.preferences.getStringList('goal_badges'), ['original-badge']);
      final timer = restarted.read(timerProvider);
      expect(timer.status, TimerStatus.paused);
      expect(timer.sessionId, id);
      expect(timer.pausedRemaining, const Duration(seconds: 40));
      expect(timer.endAt, isNull);
      expect(await openStore().read(), isNull);
    },
  );

  test(
    'startup retains the replacement after the committed marker was published',
    () async {
      final store = MemoryBackupRecoveryStore();
      final h = await _BackupHarness.create(recoveryStore: store);
      await h.createPendingCompletion();
      store.failClear = true;
      await expectLater(h.backup.restore(_replacement()), _recoveryNeeded);
      expect(await store.read(), isA<CommittedBackupRecovery>());
      expect(h.savedTimer.pendingCompletion, isNull);
      store.failClear = false;
      final restarted = h.restart();
      await restarted.read(backupServiceProvider).recoverPendingDataChange();
      expect(restarted.read(timerProvider.exists), isFalse);
      expect(await h.taskIds, ['imported']);
      expect(restarted.read(settingsProvider).focusMinutes, 90);
      final timer = restarted.read(timerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(await timer.reconcile(), isTrue);
      expect(await h.sessionIds, isEmpty);
      expect(await store.read(), isNull);
    },
  );

  test('failed database compensation leaves the old snapshot and completion recoverable', () async {
    final h = await _BackupHarness.create();
    final id = await h.createPendingCompletion();
    h.db.failNextReplacementAfterWrite = true;
    h.db.failOldSnapshotWrites = true;
    await expectLater(h.backup.restore(_replacement()), _recoveryNeeded);
    expect(h.container.read(backupRecoveryRequiredProvider), isTrue);
    expect(h.container.read(backupMutationInProgressProvider), isTrue);
    expect(await h.taskIds, ['imported']);
    expect(h.savedTimer.pendingCompletion, isNull);
    final record = await h.recoveryStore.read() as PreparedBackupRecovery;
    expect((record.database['sessions'] as List).single['id'], id);
    await expectLater(h.backup.recoverPendingDataChange(), _recoveryNeeded);
    expect((await h.recoveryStore.read())?.encode(), record.encode());

    h.db.failOldSnapshotWrites = false;
    final restarted = h.restart();
    await restarted.read(backupServiceProvider).recoverPendingDataChange();
    expect(await h.taskIds, ['original']);
    expect(await h.sessionIds, [id]);
    expect(await h.recoveryStore.read(), isNull);
  });

  test(
    'marker cleanup failure parks the old clock until recovery succeeds',
    () async {
      final store = MemoryBackupRecoveryStore();
      final h = await _BackupHarness.create(recoveryStore: store);
      expect(await h.timer.toggle(), isTrue);
      final id = h.state.sessionId;
      h.now = h.now.add(const Duration(seconds: 20));
      h.settings.failNextNinetyAfterWrite = true;
      store.failClear = true;
      await expectLater(h.backup.restore(_replacement()), _recoveryNeeded);
      expect(h.state.status, TimerStatus.paused);
      expect((await store.read()), isA<PreparedBackupRecovery>());
      h.now = h.now.add(const Duration(hours: 2));
      expect(await h.timer.reconcile(), isFalse);
      expect(await h.timer.toggle(), isFalse);
      expect(await h.sessionIds, isEmpty);
      store.failClear = false;
      await h.backup.recoverPendingDataChange();
      expect(h.state.status, TimerStatus.paused);
      expect(h.state.sessionId, id);
      expect(h.state.pausedRemaining, const Duration(seconds: 40));
      expect(await store.read(), isNull);
      expect(h.container.read(backupRecoveryRequiredProvider), isFalse);
      expect(await h.timer.toggle(), isTrue);
    },
  );

  test(
    'a failed prepared write checks the retained marker before reopening data',
    () async {
      final store = _ThrowAfterPublishStore()..failPreparedWrite = true;
      final h = await _BackupHarness.create(recoveryStore: store);
      expect(await h.timer.toggle(), isTrue);
      store.failClear = true;
      await expectLater(h.backup.restore(_replacement()), _recoveryNeeded);
      expect(await h.taskIds, ['original']);
      expect(h.db.replacements, 0);
      expect(await store.read(), isA<PreparedBackupRecovery>());
      expect(h.container.read(backupRecoveryRequiredProvider), isTrue);
      store.failClear = false;
      await h.backup.recoverPendingDataChange();
      expect(await store.read(), isNull);
    },
  );

  test(
    'a committed write verified by read-back keeps the imported data',
    () async {
      final store = _ThrowAfterPublishStore()..failCommittedWrite = true;
      final h = await _BackupHarness.create(recoveryStore: store);
      await h.backup.restore(_replacement());
      expect(await h.taskIds, ['imported']);
      expect(h.db.replacements, 1);
      expect(await store.read(), isNull);
      expect(h.savedTimer.status, TimerStatus.idle);
    },
  );

  for (final failReadback in [false, true]) {
    test(
      'rollback resolves a journal deleted before clear reports an error (read-back failure: $failReadback)',
      () async {
        final store = _ThrowAfterPublishStore()
          ..failAfterClear = true
          ..failClearReadback = failReadback;
        final h = await _BackupHarness.create(recoveryStore: store);
        expect(await h.timer.toggle(), isTrue);
        final id = h.state.sessionId;
        h.now = h.now.add(const Duration(seconds: 20));
        h.settings.failNextNinetyAfterWrite = true;
        await expectLater(
          h.backup.restore(_replacement()),
          failReadback ? _recoveryNeeded : throwsStateError,
        );
        expect(await store.read(), isNull);
        expect(await h.taskIds, ['original']);
        if (failReadback) {
          expect(h.container.read(backupRecoveryRequiredProvider), isTrue);
          expect(await h.timer.toggle(), isFalse);
          await h.backup.recoverPendingDataChange();
        }
        expect(h.container.read(backupRecoveryRequiredProvider), isFalse);
        expect(h.state.status, TimerStatus.paused);
        expect(h.state.sessionId, id);
        expect(h.state.pausedRemaining, const Duration(seconds: 40));
        expect(await h.timer.toggle(), isTrue);
      },
    );
  }
}

final _recoveryNeeded = throwsA(
  isA<BackupRestoreException>().having(
    (error) => error.recoveryPending,
    'recoveryPending',
    isTrue,
  ),
);

class _ThrowAfterPublishStore extends MemoryBackupRecoveryStore {
  bool failPreparedWrite = false;
  bool failCommittedWrite = false;
  bool failAfterClear = false;
  bool failClearReadback = false;
  bool _failNextRead = false;

  @override
  Future<BackupRecoveryRecord?> read() async {
    if (_failNextRead) {
      _failNextRead = false;
      throw StateError('Journal read-back unavailable');
    }
    return super.read();
  }

  @override
  Future<void> clear() async {
    await super.clear();
    if (failAfterClear) {
      failAfterClear = false;
      _failNextRead = failClearReadback;
      throw StateError('Journal clear reported failure after removal');
    }
  }

  @override
  Future<void> write(BackupRecoveryRecord record) async {
    await super.write(record);
    if (record is PreparedBackupRecovery && failPreparedWrite) {
      failPreparedWrite = false;
      throw StateError(
        'Prepared journal write reported failure after publishing',
      );
    }
    if (record is CommittedBackupRecovery && failCommittedWrite) {
      failCommittedWrite = false;
      throw StateError(
        'Committed journal write reported failure after publishing',
      );
    }
  }
}

BackupBundle _replacement({String title = 'imported'}) => BackupBundle(
  database: databaseWithTask(title),
  settings: const AppSettings(focusMinutes: 90).toJson(),
  preferences: {
    'goal_badges': ['imported-badge'],
  },
);

class _BackupHarness {
  _BackupHarness(
    this.container,
    this.repository,
    this.preferences,
    this.storage,
    this.recoveryStore,
  );

  final ProviderContainer container;
  final FocusRepository repository;
  final SharedPreferences preferences;
  final TestStorage storage;
  final BackupRecoveryStore recoveryStore;
  DateTime now = DateTime.utc(2026, 11, 19, 10);

  static Future<_BackupHarness> create({
    FocusRepository? repository,
    BackupRecoveryStore? recoveryStore,
  }) async {
    SharedPreferences.setMockInitialValues({
      'goal_badges': ['original-badge'],
    });
    final preferences = await SharedPreferences.getInstance();
    final repo = repository ?? _FaultRepository();
    final storage = TestStorage();
    final store = recoveryStore ?? MemoryBackupRecoveryStore();
    late _BackupHarness harness;
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        repositoryProvider.overrideWithValue(repo),
        backupRecoveryStoreProvider.overrideWithValue(store),
        settingsProvider.overrideWith(_FaultSettings.new),
        wallpaperStorageProvider.overrideWithValue(storage),
        timerClockProvider.overrideWithValue(() => harness.now),
        timerJournalProvider.overrideWithValue(MemoryJournal()),
        timerConfigurationProvider.overrideWithValue(
          const TimerConfiguration(focusMinutes: 1),
        ),
        timerEffectsProvider.overrideWithValue(RecordingEffects()),
      ],
    );
    harness = _BackupHarness(container, repo, preferences, storage, store);
    addTearDown(() async {
      container.dispose();
      await repo.database.close();
    });
    if (repository == null) {
      await repo.saveTask(
        FocusTask(id: 'original', title: 'original', createdAt: harness.now),
      );
    }
    final timer = harness.timer;
    // Let the startup reconciliation enter the timer queue before draining
    // it. Tests can then advance the clock and inject failures independently.
    await Future<void>.delayed(Duration.zero);
    expect(await timer.reconcile(), isTrue);
    return harness;
  }

  ProviderContainer restart({BackupRecoveryStore? store}) {
    final durableJournal = journal;
    container.dispose();
    final next = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        repositoryProvider.overrideWithValue(repository),
        backupRecoveryStoreProvider.overrideWithValue(store ?? recoveryStore),
        wallpaperStorageProvider.overrideWithValue(storage),
        timerClockProvider.overrideWithValue(() => now),
        timerJournalProvider.overrideWithValue(durableJournal),
        timerEffectsProvider.overrideWithValue(RecordingEffects()),
      ],
    );
    addTearDown(next.dispose);
    return next;
  }

  BackupService get backup => container.read(backupServiceProvider);
  TimerController get timer => container.read(timerProvider.notifier);
  TimerState get state => container.read(timerProvider);
  MemoryJournal get journal =>
      container.read(timerJournalProvider) as MemoryJournal;
  TimerState get savedTimer =>
      TimerState.fromJson(jsonDecode(journal.data!) as Map<String, dynamic>);
  _FaultRepository get db => repository as _FaultRepository;
  _FaultSettings get settings =>
      container.read(settingsProvider.notifier) as _FaultSettings;
  Future<List<String>> get sessionIds async =>
      (await repository.watchSessions().first)
          .map((session) => session.id)
          .toList();
  Future<List<String>> get taskIds async =>
      (await repository.watchTasks().first).map((task) => task.id).toList();

  Future<String> createPendingCompletion({int flushFailures = 1}) async {
    expect(await timer.toggle(), isTrue);
    final id = state.sessionId!;
    db.completionFailures = flushFailures;
    now = now.add(const Duration(minutes: 1));
    expect(await timer.reconcile(), isFalse);
    expect(savedTimer.pendingCompletion?.id, id);
    return id;
  }
}

class _FaultSettings extends SettingsNotifier {
  bool failNextNinetyAfterWrite = false;

  @override
  Future<void> update(AppSettings Function(AppSettings) change) async {
    final next = change(state);
    await super.update((_) => next);
    if (failNextNinetyAfterWrite && next.focusMinutes == 90) {
      failNextNinetyAfterWrite = false;
      throw StateError('Settings failed after a partial write');
    }
  }
}

class _FaultRepository extends FocusRepository {
  _FaultRepository() : super(FocusDatabase(NativeDatabase.memory()));

  int replacements = 0;
  int completionCalls = 0;
  int completionFailures = 0;
  bool failNextReplacementAfterWrite = false;
  bool failOldSnapshotWrites = false;
  _ReplacementBarrier? _barrier;

  _ReplacementBarrier blockReplacement() => _barrier = _ReplacementBarrier();

  @override
  Future<void> completeSession(FocusSession session) async {
    completionCalls++;
    if (completionFailures > 0) {
      completionFailures--;
      throw StateError('Completion write unavailable');
    }
    await super.completeSession(session);
  }

  @override
  Future<void> replaceSnapshot(Map<String, dynamic> json) async {
    replacements++;
    final barrier = _barrier;
    _barrier = null;
    if (barrier != null) {
      barrier.entered.complete();
      await barrier.release.future;
    }
    if (failOldSnapshotWrites &&
        (json['tasks'] as List).any((task) => task['id'] == 'original')) {
      throw StateError('Old snapshot could not be restored');
    }
    await super.replaceSnapshot(json);
    if (failNextReplacementAfterWrite) {
      failNextReplacementAfterWrite = false;
      throw StateError('Replacement failed after changing the database');
    }
  }
}

class _ReplacementBarrier {
  final entered = Completer<void>();
  final release = Completer<void>();
}
