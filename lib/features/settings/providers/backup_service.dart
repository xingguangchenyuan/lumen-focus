import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/data_mutation_gate.dart';
import '../../../data/providers.dart';
import '../../../data/repository.dart';
import '../../timer/providers/timer_provider.dart';
import '../../wallpaper/providers/wallpaper_storage.dart';
import 'backup_codec.dart';
import 'backup_recovery.dart';

final backupServiceProvider = Provider<BackupService>(BackupService.new);

final NotifierProvider<_BackupFlag, bool> _backupMutationActiveProvider =
    NotifierProvider(() => _BackupFlag(() => _backupRecoveryPendingProvider));
final NotifierProvider<_BackupFlag, bool> _backupRecoveryPendingProvider =
    NotifierProvider(() => _BackupFlag(() => _backupMutationActiveProvider));

/// Blocks the UI after a failed recovery until a retry succeeds.
final backupRecoveryRequiredProvider = Provider<bool>(
  (ref) => ref.watch(_backupRecoveryPendingProvider),
);

/// Side-effect consumers should wait until the replacement or recovery settles.
final backupMutationInProgressProvider = Provider<bool>((ref) {
  final active = ref.watch(_backupMutationActiveProvider);
  final recoveryPending = ref.watch(_backupRecoveryPendingProvider);
  return active || recoveryPending;
});

class _BackupFlag extends Notifier<bool> {
  _BackupFlag(this._otherFlag);

  final NotifierProvider<_BackupFlag, bool> Function() _otherFlag;

  @override
  bool build() => false;

  void set(bool value) {
    state = value;
    ref
        .read(dataMutationBlockedProvider.notifier)
        .setBlocked(value || ref.read(_otherFlag()));
  }
}

/// Coordinates data and preferences without giving view widgets database access.
class BackupService {
  BackupService(this.ref);
  final Ref ref;
  Future<void> _operations = Future<void>.value();
  TimerState? _suspendedWithoutRecord;
  bool _recordRequired = false;

  /// Run a data observer against stable settings and repository state. The
  /// callback must not call this service's other queued operations.
  Future<T> withStableData<T>(Future<T> Function() operation) {
    final next = _operations.then((_) => operation());
    _operations = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<Uint8List> export() => withStableData(() async {
    if (ref.read(backupRecoveryRequiredProvider)) {
      throw const BackupRestoreException(recoveryPending: true);
    }
    final settings = ref.read(settingsProvider);
    final database = await ref.read(repositoryProvider).exportSnapshot();
    final wallpapers = await ref.read(wallpaperStorageProvider).exportImages([
      settings.focusWallpaper,
      settings.restWallpaper,
    ]);
    return BackupCodec.encode(
      BackupBundle(
        database: database,
        settings: settings.toJson(),
        preferences: _preferences(),
        wallpapers: wallpapers,
      ),
      validate: (decoded) {
        _validateContents(decoded.database, decoded.settings);
      },
    );
  });

  BackupBundle inspect(List<int> bytes) {
    final bundle = BackupCodec.decode(bytes);
    _validateContents(bundle.database, bundle.settings);
    return bundle;
  }

  AppSettings? _validateContents(
    Map<String, dynamic> database,
    Map<String, dynamic>? settings,
  ) {
    ref.read(repositoryProvider).validateSnapshot(database);
    return settings == null ? null : AppSettings.fromJson(settings);
  }

  Future<void> restore(BackupBundle bundle) async {
    // Decode a detached copy before handing the operation to the queue.
    late BackupBundle checked;
    AppSettings? settings;
    BackupCodec.encode(
      bundle,
      validate: (decoded) {
        checked = decoded;
        settings = _validateContents(
          decoded.database,
          decoded.settings,
        )?.copyWith(onboarded: true);
      },
    );
    await _mutation(
      (store) => _changeData(
        store,
        replaceData: (repository) =>
            repository.replaceSnapshot(checked.database),
        importedImages: checked.wallpapers,
        settings: settings,
        preferences: settings == null ? null : checked.preferences,
      ),
    );
  }

  Future<void> clear() => _mutation(
    (store) => _changeData(
      store,
      replaceData: (repository) => repository.clearAll(),
      settings: const AppSettings(onboarded: true),
      preferences: const {},
      clear: true,
    ),
  );

  /// Invoke at startup before reading the timer or constructing the routed UI.
  /// In a running app, the same operation can retry any blocked recovery.
  Future<void> recoverPendingDataChange() => _mutation((_) async {});

  Future<void> _mutation(Future<void> Function(BackupRecoveryStore) action) =>
      withStableData(() async {
        final active = ref.read(_backupMutationActiveProvider.notifier);
        active.set(true);
        try {
          final store = ref.read(backupRecoveryStoreProvider);
          await _recover(store);
          await action(store);
        } finally {
          active.set(false);
        }
      });

  Future<void> _recover(BackupRecoveryStore store) async {
    final pending = ref.read(_backupRecoveryPendingProvider.notifier);
    try {
      final record = await store.read();
      switch (record) {
        case PreparedBackupRecovery():
          pending.set(true);
          _recordRequired = true;
          final settings = _validateContents(record.database, record.settings)!;
          await ref.read(repositoryProvider).replaceSnapshot(record.database);
          await ref.read(settingsProvider.notifier).update((_) => settings);
          await _replacePreferences(record.preferences);
          if (record.createdImages.isNotEmpty) {
            await ref
                .read(wallpaperStorageProvider)
                .removeImages(record.createdImages);
          }
          _recordRequired = false;
          _suspendedWithoutRecord = record.timer;
          await _restorePausedTimer(
            record.timer,
            () => _removeRecoveryRecord(store),
          );
        case CommittedBackupRecovery():
          pending.set(true);
          _recordRequired = false;
          if (ref.read(timerProvider.exists) &&
              ref.read(timerProvider.notifier).dataChangeInProgress) {
            final stopped = ref.read(timerProvider);
            _suspendedWithoutRecord = stopped;
            await _restorePausedTimer(
              stopped,
              () => _cleanupCommitted(store, record),
            );
          } else {
            await _cleanupCommitted(store, record);
          }
        case null:
          if (_recordRequired) {
            throw StateError('The backup recovery journal is unavailable');
          }
          final suspended = _suspendedWithoutRecord;
          if (suspended != null) {
            await _restorePausedTimer(suspended, () async {});
          }
      }
      _recordRequired = false;
      _suspendedWithoutRecord = null;
      pending.set(false);
    } on Object catch (error, stack) {
      pending.set(true);
      Error.throwWithStackTrace(
        BackupRestoreException(
          rollbackFailed: true,
          recoveryPending: true,
          cause: error,
        ),
        stack,
      );
    }
  }

  Future<void> _restorePausedTimer(
    TimerState snapshot,
    Future<void> Function() removeRecord,
  ) async {
    if (ref.read(timerProvider.exists)) {
      await ref
          .read(timerProvider.notifier)
          .recoverDataChangeTimer(snapshot, beforeRelease: removeRecord);
      return;
    }
    // A cold start must restore the database before loading the timer. Its
    // startup reconciliation can replay pending work as soon as it is built.
    await recoverTimerJournal(
      ref.read(timerJournalProvider),
      snapshot,
      recoveredAt: ref.read(timerClockProvider)(),
      configuration: ref.read(timerConfigurationProvider),
    );
    await removeRecord();
  }

  Future<void> _cleanupCommitted(
    BackupRecoveryStore store,
    CommittedBackupRecovery record,
  ) async {
    if (record.clearPhotos) {
      await ref.read(wallpaperStorageProvider).clearImages();
    }
    await _removeRecoveryRecord(store);
  }

  Future<void> _removeRecoveryRecord(BackupRecoveryStore store) async {
    try {
      await store.clear();
    } on Object catch (error, stack) {
      // A storage error can arrive after deletion. Confirm absence before
      // reopening the app. A failed read leaves recovery blocked for retry.
      try {
        if (await store.read() == null) return;
      } on Object {
        // Preserve the original deletion error for the caller.
      }
      Error.throwWithStackTrace(error, stack);
    }
  }

  Future<void> _changeData(
    BackupRecoveryStore store, {
    required Future<void> Function(FocusRepository) replaceData,
    Map<String, String> importedImages = const {},
    AppSettings? settings,
    Map<String, dynamic>? preferences,
    bool clear = false,
  }) async {
    final repository = ref.read(repositoryProvider);
    final storage = ref.read(wallpaperStorageProvider);
    final pending = ref.read(_backupRecoveryPendingProvider.notifier);
    final committed = CommittedBackupRecovery(clearPhotos: clear);
    TimerDataChangeCheckpoint? timer;
    TimerState? suspendedDuringPreparation;
    PreparedBackupRecovery? prepared;
    var journalPublished = false;
    var journalUncertain = false;
    var databaseAttempted = false;
    var settingsAttempted = false;
    var preferencesAttempted = false;

    Future<void> publish(BackupRecoveryRecord record) async {
      final hadJournal = journalPublished;
      try {
        await store.write(record);
        journalPublished = true;
      } on Object {
        try {
          final persisted = await store.read();
          journalPublished = persisted != null;
          if (record is CommittedBackupRecovery &&
              persisted is CommittedBackupRecovery &&
              persisted.clearPhotos == record.clearPhotos) {
            return;
          }
          if (persisted is CommittedBackupRecovery ||
              (hadJournal && persisted == null)) {
            journalUncertain = true;
          }
        } on Object {
          journalUncertain = true;
        }
        rethrow;
      }
    }

    Future<void> clearJournal() async {
      _suspendedWithoutRecord = prepared?.timer;
      await _removeRecoveryRecord(store);
      _suspendedWithoutRecord = null;
      journalPublished = false;
    }

    try {
      timer = await ref
          .read(timerProvider.notifier)
          .prepareDataChange(
            discardPending: clear,
            beforeQuiesce: (suspended, _) async {
              suspendedDuringPreparation = suspended;
              // The timer outbox has been flushed to the old database while the
              // lease is held. Save these exact inputs before replacing either.
              final database = await repository.exportSnapshot();
              final settings = ref.read(settingsProvider).toJson();
              _validateContents(database, settings);
              final record = PreparedBackupRecovery(
                database: database,
                settings: settings,
                preferences: _preferences(),
                timer: suspended,
              );
              prepared = record;
              await publish(record);
            },
            beforeCommitRelease: () => publish(committed),
            beforeRollbackRelease: clearJournal,
          );
      if (importedImages.isNotEmpty) {
        final createdImages = await storage.importImages(importedImages);
        if (createdImages.isNotEmpty) {
          final record = prepared!.withCreatedImages(createdImages);
          prepared = record;
          await publish(record);
        }
      }
      if (settings != null) {
        settingsAttempted = true;
        await ref.read(settingsProvider.notifier).update((_) => settings);
      }
      if (preferences != null) {
        preferencesAttempted = true;
        await _replacePreferences(preferences);
      }
      databaseAttempted = true;
      await replaceData(repository);
      await timer.commit();
    } on Object catch (error, stack) {
      final record = prepared;
      if (journalUncertain) {
        _recordRequired =
            databaseAttempted || settingsAttempted || preferencesAttempted;
        _suspendedWithoutRecord = _recordRequired
            ? null
            : suspendedDuringPreparation;
        pending.set(true);
        final failures = <Object>[];
        try {
          if (timer != null) await timer.discard(keepBlocked: true);
        } on Object catch (failure) {
          failures.add(failure);
        }
        Error.throwWithStackTrace(
          BackupRestoreException(
            recoveryPending: true,
            cause: error,
            rollbackErrors: List.unmodifiable(failures),
          ),
          stack,
        );
      }
      if (!journalPublished || record == null) {
        // The old data is untouched when publication failed without a record.
        Error.throwWithStackTrace(error, stack);
      }

      final failures = <Object>[];
      Future<void> compensate(Future<void> Function() undo) async {
        try {
          await undo();
        } on Object catch (failure) {
          failures.add(failure);
        }
      }

      if (databaseAttempted) {
        await compensate(() => repository.replaceSnapshot(record.database));
      }
      if (settingsAttempted) {
        await compensate(
          () => ref
              .read(settingsProvider.notifier)
              .update((_) => AppSettings.fromJson(record.settings)),
        );
      }
      if (preferencesAttempted) {
        await compensate(() => _replacePreferences(record.preferences));
      }
      if (record.createdImages.isNotEmpty) {
        await compensate(() => storage.removeImages(record.createdImages));
      }
      if (failures.isNotEmpty) {
        _recordRequired = true;
        if (timer != null) {
          await compensate(() => timer!.discard(keepBlocked: true));
        }
      } else if (timer == null) {
        await compensate(() => _restorePausedTimer(record.timer, clearJournal));
      } else {
        await compensate(timer.rollback);
      }
      if (failures.isNotEmpty) {
        pending.set(journalPublished);
        Error.throwWithStackTrace(
          BackupRestoreException(
            rollbackFailed: true,
            recoveryPending: journalPublished,
            cause: error,
            rollbackErrors: List.unmodifiable(failures),
          ),
          stack,
        );
      }
      Error.throwWithStackTrace(error, stack);
    }

    try {
      await _cleanupCommitted(store, committed);
    } on Object catch (error, stack) {
      pending.set(true);
      Error.throwWithStackTrace(
        BackupRestoreException(recoveryPending: true, cause: error),
        stack,
      );
    }
  }

  Map<String, dynamic> _preferences() {
    final preferences = ref.read(preferencesProvider);
    return {
      for (final key in preferences.getKeys().where(
        BackupCodec.isBackupPreference,
      ))
        key: preferences.get(key),
    };
  }

  Future<void> _replacePreferences(Map<String, dynamic> values) async {
    final preferences = ref.read(preferencesProvider);
    for (final key in preferences.getKeys().where(
      BackupCodec.isBackupPreference,
    )) {
      if (!await preferences.remove(key)) {
        throw StateError('Cannot remove a preference');
      }
    }
    for (final entry in values.entries) {
      final value = entry.value;
      final success = value is bool
          ? await preferences.setBool(entry.key, value)
          : await preferences.setStringList(
              entry.key,
              (value as List).cast<String>(),
            );
      if (!success) throw StateError('Cannot restore a preference');
    }
    ref.invalidate(preferencesProvider);
  }
}

class BackupRestoreException implements Exception {
  const BackupRestoreException({
    this.rollbackFailed = false,
    this.recoveryPending = false,
    this.cause,
    this.rollbackErrors = const [],
  });
  final bool rollbackFailed;
  final bool recoveryPending;
  final Object? cause;
  final List<Object> rollbackErrors;

  @override
  String toString() => recoveryPending
      ? 'Backup recovery is pending. Retry recovery before using the data.'
      : 'The backup operation failed.';
}
