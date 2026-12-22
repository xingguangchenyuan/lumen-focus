import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/features/settings/providers/backup_codec.dart';

Map<String, dynamic> emptyDatabase() => {
  'version': 1,
  for (final table in BackupCodec.tables) table: <Map<String, dynamic>>[],
};

List<int> jsonBytes(Object? value) => utf8.encode(jsonEncode(value));

Map<String, dynamic> envelope({Map<String, dynamic>? settings}) => {
  'format': 'lumen-focus',
  'version': 1,
  'database': emptyDatabase(),
  'settings': ?settings,
};

void main() {
  const tinyPng =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl6l5cAAAAASUVORK5CYII=';

  test('portable backup round trips data, settings, badges and photos', () {
    final bundle = BackupBundle(
      database: emptyDatabase(),
      settings: {
        'focusMinutes': 50,
        'focusWallpaper': {
          'kind': 'photo',
          'value': 'wallpapers/photo_123.png',
          'colors': <int>[],
        },
      },
      preferences: {
        'goal_badges': ['first-focus'],
        'goal_badge_dates': ['first-focus|2026-01-01'],
        'goal_celebrated_2026-01-01': true,
      },
      wallpapers: {'wallpapers/photo_123.png': tinyPng},
      exportedAt: DateTime.utc(2026, 1, 1),
    );
    final restored = BackupCodec.decode(BackupCodec.encode(bundle));
    expect(restored.database, bundle.database);
    expect(restored.settings, bundle.settings);
    expect(restored.preferences, bundle.preferences);
    expect(restored.wallpapers, bundle.wallpapers);
    expect(restored.exportedAt, bundle.exportedAt);
  });

  test('accepts a repository-only v1 backup without changing settings', () {
    final bundle = BackupCodec.decode(jsonBytes(emptyDatabase()));
    expect(bundle.settings, isNull);
    expect(bundle.taskCount, 0);
    expect(bundle.sessionCount, 0);
    expect(bundle.goalCount, 0);
  });

  test('glass quality and strength survive a backup round trip', () {
    for (final quality in GlassQuality.values) {
      final settings = AppSettings(glassQuality: quality, glassStrength: .65);
      final backup = BackupBundle(
        database: emptyDatabase(),
        settings: settings.toJson(),
      );
      final decoded = BackupCodec.decode(BackupCodec.encode(backup));
      final restored = AppSettings.fromJson(decoded.settings!);
      expect(restored.glassQuality, quality);
      expect(restored.glassStrength, .65);
    }
  });

  test(
    'saved sound scenes survive settings and portable backup round trips',
    () {
      final original = AppSettings(
        soundMixPresets: [
          const SoundMixPreset(
            id: 'rain-reading',
            name: 'Rainy reading',
            mix: {'rain': .7, 'cafe': .2},
          ),
        ],
      );
      final local = AppSettings.fromJson(original.toJson());
      expect(local.soundMixPresets.single.name, 'Rainy reading');
      expect(local.soundMixPresets.single.mix, {'rain': .7, 'cafe': .2});

      final backup = BackupCodec.decode(
        BackupCodec.encode(
          BackupBundle(database: emptyDatabase(), settings: original.toJson()),
        ),
      );
      final restored = AppSettings.fromJson(backup.settings!);
      expect(restored.soundMixPresets.single.name, 'Rainy reading');
      expect(restored.soundMixPresets.single.mix, {'rain': .7, 'cafe': .2});
    },
  );

  test('rejects malformed saved sound scenes in imported settings', () {
    for (final presets in [
      [
        {
          'id': 'one',
          'name': 'Rain',
          'mix': {'rain': 1.1},
        },
      ],
      [
        {'id': 'duplicate', 'name': 'Rain', 'mix': {}},
        {'id': 'duplicate', 'name': 'Cafe', 'mix': {}},
      ],
      List.generate(7, (index) => {'id': '$index', 'name': 'Scene', 'mix': {}}),
    ]) {
      expect(
        () => BackupCodec.decode(
          jsonBytes(envelope(settings: {'soundMixPresets': presets})),
        ),
        throwsFormatException,
      );
    }
  });

  test('legacy and unknown local glass settings retain strength', () {
    final legacy = BackupCodec.decode(
      jsonBytes(envelope(settings: {'glassOpacity': .45})),
    );
    for (final data in [
      legacy.settings!,
      {'glassQuality': 'unknown', 'glassStrength': .45},
      {'glassQuality': 1, 'glassStrength': .45},
    ]) {
      final settings = AppSettings.fromJson(data);
      expect(settings.glassQuality, GlassQuality.standard);
      expect(settings.glassStrength, .45);
    }
  });

  test('rejects a future version and missing or non-list database tables', () {
    final future = envelope()..['version'] = 2;
    expect(() => BackupCodec.decode(jsonBytes(future)), throwsFormatException);
    final missing = emptyDatabase()..remove('sessions');
    expect(() => BackupCodec.decode(jsonBytes(missing)), throwsFormatException);
    final malformed = emptyDatabase()..['tasks'] = {'id': 'one'};
    expect(
      () => BackupCodec.decode(jsonBytes(malformed)),
      throwsFormatException,
    );
  });

  test('rejects oversized, empty, invalid UTF-8 and non-object documents', () {
    expect(() => BackupCodec.decode([]), throwsFormatException);
    expect(
      () => BackupCodec.decode(List.filled(BackupCodec.maxBackupBytes + 1, 32)),
      throwsFormatException,
    );
    expect(() => BackupCodec.decode([255, 254]), throwsFormatException);
    expect(() => BackupCodec.decode(jsonBytes([])), throwsFormatException);
  });

  test('rejects unsafe paths before a file system operation is possible', () {
    for (final path in [
      '../outside.png',
      'wallpapers/../outside.png',
      '/wallpapers/photo.png',
      r'C:\wallpapers\photo.png',
      r'wallpapers\photo.png',
      'wallpapers/%2e%2e.png',
      'wallpapers/nested/photo.png',
      'wallpapers/photo.svg',
    ]) {
      expect(BackupCodec.isSafeImagePath(path), isFalse, reason: path);
      final data = envelope()..['wallpapers'] = {path: tinyPng};
      expect(
        () => BackupCodec.decode(jsonBytes(data)),
        throwsFormatException,
        reason: path,
      );
    }
    expect(BackupCodec.isSafeImagePath('wallpapers/photo_123.png'), isTrue);
  });

  test('rejects a missing photo and image bytes disguised as a PNG', () {
    final data = envelope(
      settings: {
        'focusWallpaper': {
          'kind': 'photo',
          'value': 'wallpapers/photo.png',
          'colors': <int>[],
        },
      },
    );
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
    data['wallpapers'] = {
      'wallpapers/photo.png': base64Encode(utf8.encode('not an image')),
    };
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
    data['wallpapers'] = {'wallpapers/photo.png': '%%%'};
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
  });

  test('rejects an image over the individual limit', () {
    final bytes = List<int>.filled(BackupCodec.maxImageBytes + 1, 0);
    bytes.setRange(0, 8, [137, 80, 78, 71, 13, 10, 26, 10]);
    final data = envelope()
      ..['wallpapers'] = {'wallpapers/photo.png': base64Encode(bytes)};
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
  });

  test(
    'rejects invalid settings instead of silently clamping imported values',
    () {
      for (final settings in [
        {'focusMinutes': 0},
        {'focusMinutes': 12 * 60 + 1},
        {'focusMinutes': 25.5},
        {'glassOpacity': 1.5},
        {'glassQuality': 'unknown'},
        {'glassQuality': 1},
        {'glassStrength': .1},
        {'glassStrength': 1.1},
        {'longBreakEvery': 13},
        {'noiseVolume': 1.1},
        {'showSeconds': 'true'},
        {'fontStyle': 'untrusted'},
        {'ringStyle': 'untrusted'},
        {'androidTimerDisplay': 'untrusted'},
        {'locale': 'unknown'},
        {
          'noiseMix': {'rain': -1},
        },
      ]) {
        expect(
          () => BackupCodec.decode(jsonBytes(envelope(settings: settings))),
          throwsFormatException,
          reason: '$settings',
        );
      }
    },
  );

  test('only allows badge and celebration preferences', () {
    final data = envelope()..['preferences'] = {'timer_state': 'injected'};
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
    data['preferences'] = {'goal_badges': 'not a list'};
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
    data['preferences'] = {'goal_celebrated_2026-01-01': 'not a bool'};
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
  });

  test('rejects excessive nesting', () {
    Object nested = 1;
    for (var i = 0; i < 35; i++) {
      nested = [nested];
    }
    final data = envelope()..['extra'] = nested;
    expect(() => BackupCodec.decode(jsonBytes(data)), throwsFormatException);
  });
}
