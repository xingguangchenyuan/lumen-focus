import 'dart:convert';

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

Map<String, dynamic> databaseWithTask(String title) => {
  'version': 1,
  for (final table in BackupCodec.tables) table: <Map<String, dynamic>>[],
  'tasks': [
    FocusTask(id: title, title: title, createdAt: DateTime(2026)).toJson(),
  ],
};

class MemoryRepository extends FocusRepository {
  MemoryRepository() : super(FocusDatabase(NativeDatabase.memory()));
  Map<String, dynamic> snapshot = databaseWithTask('original');

  @override
  Future<Map<String, dynamic>> exportSnapshot() async =>
      jsonDecode(jsonEncode(snapshot)) as Map<String, dynamic>;

  @override
  Future<void> replaceSnapshot(Map<String, dynamic> json) async {
    validateSnapshot(json);
    snapshot = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
  }

  @override
  Future<void> clearAll() async {
    snapshot = {
      'version': 1,
      for (final table in BackupCodec.tables) table: <Map<String, dynamic>>[],
    };
  }
}

class MemoryBackupRecoveryStore implements BackupRecoveryStore {
  String? encoded;
  bool failClear = false;
  @override
  Future<BackupRecoveryRecord?> read() async {
    final value = encoded;
    return value == null ? null : BackupRecoveryRecord.decode(value);
  }

  @override
  Future<void> write(BackupRecoveryRecord record) async {
    encoded = record.encode();
  }

  @override
  Future<void> clear() async {
    if (failClear) throw StateError('Journal removal unavailable');
    encoded = null;
  }
}

class TestTimer extends TimerController {
  int resets = 0;
  @override
  TimerState build() => TimerState(
    status: TimerStatus.running,
    startedAt: DateTime.utc(2026),
    endAt: DateTime.utc(2026, 1, 1, 0, 25),
    sessionId: 'test-interval',
  );
  @override
  Future<TimerDataChangeCheckpoint> prepareDataChange({
    bool discardPending = false,
    Future<void> Function(TimerState suspended, bool wasRunning)? beforeQuiesce,
    Future<void> Function()? beforeCommitRelease,
    Future<void> Function()? beforeRollbackRelease,
  }) async {
    final previous = state;
    await beforeQuiesce?.call(
      previous.copyWith(status: TimerStatus.paused, endAt: null),
      true,
    );
    await resetForDataChange();
    return TimerDataChangeCheckpoint(
      onCommit: () async => beforeCommitRelease?.call(),
      onRollback: () async {
        await beforeRollbackRelease?.call();
        state = previous;
      },
    );
  }

  @override
  Future<void> resetForDataChange() async {
    resets++;
    state = const TimerState();
  }
}

class TestStorage extends WallpaperStorage {
  final images = <String, String>{};
  final removed = <String>[];
  int clears = 0;
  @override
  Future<Map<String, String>> exportImages(
    List<WallpaperChoice> choices,
  ) async => Map.of(images);
  @override
  Future<List<String>> importImages(Map<String, String> values) async {
    final created = values.keys
        .where((key) => !images.containsKey(key))
        .toList();
    images.addAll(values);
    return created;
  }

  @override
  Future<void> removeImages(Iterable<String> paths) async {
    for (final path in paths) {
      removed.add(path);
      images.remove(path);
    }
  }

  @override
  Future<void> clearImages() async {
    clears++;
    images.clear();
  }
}

class FailingSettings extends SettingsNotifier {
  bool failNextImport = true;
  @override
  Future<void> update(AppSettings Function(AppSettings) change) {
    final next = change(state);
    if (failNextImport && next.focusMinutes == 90) {
      failNextImport = false;
      return Future.error(StateError('Simulated preference write failure'));
    }
    return super.update((_) => next);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late MemoryRepository repository;
  late TestTimer timer;
  late TestStorage storage;
  late SharedPreferences preferences;

  Future<void> setup({bool failSettings = false}) async {
    SharedPreferences.setMockInitialValues({
      'goal_badges': ['existing'],
      'goal_celebrated_2026-01-01': true,
    });
    preferences = await SharedPreferences.getInstance();
    repository = MemoryRepository();
    timer = TestTimer();
    storage = TestStorage();
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        repositoryProvider.overrideWithValue(repository),
        backupRecoveryStoreProvider.overrideWithValue(
          MemoryBackupRecoveryStore(),
        ),
        timerProvider.overrideWith(() => timer),
        wallpaperStorageProvider.overrideWithValue(storage),
        if (failSettings) settingsProvider.overrideWith(FailingSettings.new),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await repository.database.close();
    });
  }

  test(
    'invalid database references fail inspection before timer or data change',
    () async {
      await setup();
      final invalid = databaseWithTask('imported');
      (invalid['tasks'] as List).first['parentId'] = 'imported';
      final bytes = BackupCodec.encode(BackupBundle(database: invalid));
      expect(
        () => container.read(backupServiceProvider).inspect(bytes),
        throwsFormatException,
      );
      expect(timer.resets, 0);
      expect((repository.snapshot['tasks'] as List).first['title'], 'original');
    },
  );

  test(
    'portable restore replaces data, settings and badges after resetting timer',
    () async {
      await setup();
      await container
          .read(backupServiceProvider)
          .restore(
            BackupBundle(
              database: databaseWithTask('imported'),
              settings: const AppSettings(focusMinutes: 50).toJson(),
              preferences: {
                'goal_badges': ['restored'],
              },
            ),
          );
      expect(timer.resets, 1);
      expect((repository.snapshot['tasks'] as List).first['title'], 'imported');
      expect(container.read(settingsProvider).focusMinutes, 50);
      expect(container.read(settingsProvider).onboarded, isTrue);
      expect(preferences.getStringList('goal_badges'), ['restored']);
      expect(preferences.containsKey('goal_celebrated_2026-01-01'), isFalse);
    },
  );

  test('preference failure rolls database and badges back and removes only newly imported photos', () async {
    await setup(failSettings: true);
    const tinyPng =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl6l5cAAAAASUVORK5CYII=';
    storage.images['wallpapers/existing.png'] = tinyPng;
    await expectLater(
      container
          .read(backupServiceProvider)
          .restore(
            BackupBundle(
              database: databaseWithTask('imported'),
              settings: const AppSettings(focusMinutes: 90).toJson(),
              wallpapers: {'wallpapers/new.png': tinyPng},
            ),
          ),
      throwsStateError,
    );
    expect((repository.snapshot['tasks'] as List).first['title'], 'original');
    expect(container.read(settingsProvider).focusMinutes, 25);
    expect(preferences.getStringList('goal_badges'), ['existing']);
    expect(storage.removed, ['wallpapers/new.png']);
    expect(storage.images.containsKey('wallpapers/existing.png'), isTrue);
    expect(timer.resets, 1);
  });

  test('clear removes data, goal preferences and managed images, then keeps onboarding completed', () async {
    await setup();
    await container
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(focusMinutes: 50));
    await container.read(backupServiceProvider).clear();
    expect(repository.snapshot['tasks'], isEmpty);
    expect(container.read(settingsProvider).focusMinutes, 25);
    expect(container.read(settingsProvider).onboarded, isTrue);
    expect(preferences.containsKey('goal_badges'), isFalse);
    expect(preferences.containsKey('goal_celebrated_2026-01-01'), isFalse);
    expect(storage.clears, 1);
    expect(timer.resets, 1);
  });
}
