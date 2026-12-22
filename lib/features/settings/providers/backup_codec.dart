import 'dart:convert';
import 'dart:typed_data';

import '../../../core/timer_limits.dart';

/// Portable transport around the repository's versioned database snapshot.
/// No file paths from an imported document are used until validation succeeds.
class BackupBundle {
  const BackupBundle({
    required this.database,
    this.settings,
    this.preferences = const {},
    this.wallpapers = const {},
    this.exportedAt,
  });

  final Map<String, dynamic> database;
  final Map<String, dynamic>? settings;
  final Map<String, dynamic> preferences;
  final Map<String, String> wallpapers;
  final DateTime? exportedAt;

  int get taskCount => (database['tasks'] as List).length;
  int get sessionCount => (database['sessions'] as List).length;
  int get goalCount => (database['goals'] as List).length;
}

class BackupCodec {
  static const maxBackupBytes = 20 * 1024 * 1024;
  static const maxImageBytes = 5 * 1024 * 1024;
  static const maxTotalImageBytes = 12 * 1024 * 1024;
  static const requiredTables = [
    'projects',
    'tasks',
    'sessions',
    'goals',
    'schedules',
    'presets',
  ];
  static const optionalTables = ['recurringSeries', 'recurrenceExceptions'];
  static const tables = [...requiredTables, ...optionalTables];

  static Uint8List encode(
    BackupBundle bundle, {
    void Function(BackupBundle)? validate,
  }) {
    final encoded = Uint8List.fromList(
      utf8.encode(
        const JsonEncoder.withIndent('  ').convert({
          'format': 'lumen-focus',
          'version': 1,
          'exportedAt': (bundle.exportedAt ?? DateTime.now())
              .toUtc()
              .toIso8601String(),
          'database': bundle.database,
          if (bundle.settings != null) 'settings': bundle.settings,
          'preferences': bundle.preferences,
          'wallpapers': bundle.wallpapers,
        }),
      ),
    );
    // Apply the same limits to locally produced files and imported files.
    final decoded = decode(encoded);
    validate?.call(decoded);
    return encoded;
  }

  static BackupBundle decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxBackupBytes) {
      throw const FormatException('backup_size');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on Object {
      throw const FormatException('backup_json');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('backup_structure');
    }
    _validateTree(decoded);
    // Repository-only snapshots are accepted as data-only backups.
    if (decoded['format'] == null && decoded['database'] == null) {
      _validateDatabase(decoded);
      return BackupBundle(database: decoded);
    }
    if (decoded['format'] != 'lumen-focus' || decoded['version'] != 1) {
      throw const FormatException('backup_version');
    }
    final database = decoded['database'];
    if (database is! Map<String, dynamic>) {
      throw const FormatException('backup_structure');
    }
    _validateDatabase(database);
    final settings = decoded['settings'];
    if (settings != null && settings is! Map<String, dynamic>) {
      throw const FormatException('backup_settings');
    }
    if (settings != null) validateSettings(settings as Map<String, dynamic>);
    final preferenceData = decoded['preferences'] ?? <String, dynamic>{};
    if (preferenceData is! Map<String, dynamic>) {
      throw const FormatException('backup_preferences');
    }
    for (final entry in preferenceData.entries) {
      if (!isBackupPreference(entry.key)) {
        throw const FormatException('backup_preferences');
      }
      if (entry.key.startsWith('goal_celebrated_')) {
        if (entry.value is! bool) {
          throw const FormatException('backup_preferences');
        }
      } else if (entry.value is! List ||
          (entry.value as List).length > 1000 ||
          (entry.value as List).any(
            (value) => value is! String || value.length > 240,
          )) {
        throw const FormatException('backup_preferences');
      }
    }
    final imageData = decoded['wallpapers'] ?? <String, dynamic>{};
    if (imageData is! Map<String, dynamic> || imageData.length > 2) {
      throw const FormatException('backup_images');
    }
    final images = <String, String>{};
    var totalBytes = 0;
    for (final entry in imageData.entries) {
      if (!isSafeImagePath(entry.key) || entry.value is! String) {
        throw const FormatException('backup_image_path');
      }
      final encodedImage = entry.value as String;
      if (encodedImage.length > ((maxImageBytes + 2) ~/ 3) * 4) {
        throw const FormatException('backup_image_size');
      }
      final Uint8List image;
      try {
        image = base64Decode(encodedImage);
      } on Object {
        throw const FormatException('backup_image_encoding');
      }
      if (image.isEmpty || image.length > maxImageBytes) {
        throw const FormatException('backup_image_size');
      }
      totalBytes += image.length;
      if (totalBytes > maxTotalImageBytes ||
          !_hasImageSignature(image, entry.key)) {
        throw const FormatException('backup_images');
      }
      images[entry.key] = encodedImage;
    }
    if (settings is Map<String, dynamic>) {
      for (final key in ['focusWallpaper', 'restWallpaper']) {
        final choice = settings[key];
        if (choice is Map &&
            choice['kind'] == 'photo' &&
            !images.containsKey(choice['value'])) {
          throw const FormatException('backup_image_missing');
        }
      }
    }
    final timestamp = decoded['exportedAt'];
    if (timestamp != null &&
        (timestamp is! String || DateTime.tryParse(timestamp) == null)) {
      throw const FormatException('backup_structure');
    }
    return BackupBundle(
      database: database,
      settings: settings as Map<String, dynamic>?,
      preferences: preferenceData,
      wallpapers: images,
      exportedAt: timestamp == null
          ? null
          : DateTime.parse(timestamp as String),
    );
  }

  static bool isBackupPreference(String key) =>
      key == 'goal_badges' ||
      key == 'goal_badge_dates' ||
      RegExp(r'^goal_celebrated_\d{4}-\d{2}-\d{2}$').hasMatch(key);

  static bool isSafeImagePath(String path) => RegExp(
    r'^wallpapers/[A-Za-z0-9_-]{1,128}\.(?:png|jpg|jpeg)$',
    caseSensitive: false,
  ).hasMatch(path);

  static void _validateDatabase(Map<String, dynamic> database) {
    final version = database['version'];
    if (version != 1 && version != 2) {
      throw const FormatException('backup_version');
    }
    for (final table in requiredTables) {
      final rows = database[table];
      if (rows is! List ||
          rows.length > 50000 ||
          rows.any((row) => row is! Map<String, dynamic>)) {
        throw const FormatException('backup_structure');
      }
    }
    for (final table in optionalTables) {
      if (!database.containsKey(table)) continue;
      final rows = database[table];
      if (rows is! List ||
          rows.length > 50000 ||
          rows.any((row) => row is! Map<String, dynamic>)) {
        throw const FormatException('backup_structure');
      }
    }
  }

  static void validateSettings(Map<String, dynamic> settings) {
    void number(String key, num min, num max, {bool integer = false}) {
      if (!settings.containsKey(key)) return;
      final value = settings[key];
      if (value is! num ||
          !value.isFinite ||
          value < min ||
          value > max ||
          (integer && value is! int)) {
        throw const FormatException('backup_settings');
      }
    }

    number('focusMinutes', minTimerMinutes, maxFocusMinutes, integer: true);
    number('shortBreakMinutes', 1, 60, integer: true);
    number('longBreakMinutes', 1, 120, integer: true);
    number('longBreakEvery', 1, 12, integer: true);
    number('noiseVolume', 0, 1);
    number('wallpaperBlur', 0, 20);
    number('wallpaperShade', 0, .6);
    number('glassOpacity', .2, 1);
    number('backgroundVisibilityFocus', 0, 1);
    number('backgroundVisibilityRest', 0, 1);
    number('backgroundBlurFocus', 0, 20);
    number('backgroundBlurRest', 0, 20);
    number('backgroundDimFocus', 0, .6);
    number('backgroundDimRest', 0, .6);
    number('glassStrength', .2, 1);
    number('themeColor', 0, 0xffffffff, integer: true);
    for (final key in [
      'autoStartBreak',
      'autoStartFocus',
      'strictMode',
      'immersiveWakelock',
      'showSeconds',
      'vibration',
      'tickSound',
      'whiteNoiseEnabled',
      'noisePauseOnBreak',
      'onboarded',
      'followWallpaper',
      'androidTimerDisplayChosen',
      'monetFlow',
    ]) {
      if (settings.containsKey(key) && settings[key] is! bool) {
        throw const FormatException('backup_settings');
      }
    }
    final enums = {
      'fontStyle': ['system', 'dial', 'mono', 'serif'],
      'ringStyle': ['thin', 'thick', 'digits', 'flip'],
      'themeMode': ['system', 'light', 'dark'],
      'glassQuality': ['off', 'standard', 'ultra'],
      'androidTimerDisplay': ['off', 'floating', 'capsule'],
      'alertSound': ['bell', 'chime', 'bowl'],
      'backgroundFocusMode': ['monet', 'photo'],
      'backgroundRestMode': ['monet', 'photo'],
    };
    for (final entry in enums.entries) {
      if (settings.containsKey(entry.key) &&
          !entry.value.contains(settings[entry.key])) {
        throw const FormatException('backup_settings');
      }
    }
    if (settings['locale'] != null &&
        !['zh', 'en'].contains(settings['locale'])) {
      throw const FormatException('backup_settings');
    }
    for (final key in ['titleTask', 'titleFocus']) {
      final title = settings[key];
      if (title != null && (title is! String || !_validDisplayTitle(title))) {
        throw const FormatException('backup_settings');
      }
    }
    final mix = settings['noiseMix'];
    if (mix != null &&
        (mix is! Map ||
            mix.length > 20 ||
            mix.entries.any(
              (entry) =>
                  entry.key is! String ||
                  (entry.key as String).length > 60 ||
                  entry.value is! num ||
                  !(entry.value as num).isFinite ||
                  (entry.value as num) < 0 ||
                  (entry.value as num) > 1,
            ))) {
      throw const FormatException('backup_settings');
    }
    final soundMixPresets = settings['soundMixPresets'];
    if (soundMixPresets != null) {
      if (soundMixPresets is! List || soundMixPresets.length > 6) {
        throw const FormatException('backup_settings');
      }
      final ids = <String>{};
      for (final preset in soundMixPresets) {
        if (preset is! Map<String, dynamic>) {
          throw const FormatException('backup_settings');
        }
        final id = preset['id'];
        final name = preset['name'];
        final presetMix = preset['mix'];
        if (id is! String ||
            id.isEmpty ||
            id.length > 80 ||
            !ids.add(id) ||
            name is! String ||
            name.trim().isEmpty ||
            name.runes.length > 40 ||
            presetMix is! Map ||
            presetMix.length > 20 ||
            presetMix.entries.any(
              (entry) =>
                  entry.key is! String ||
                  (entry.key as String).length > 60 ||
                  entry.value is! num ||
                  !(entry.value as num).isFinite ||
                  (entry.value as num) < 0 ||
                  (entry.value as num) > 1,
            )) {
          throw const FormatException('backup_settings');
        }
      }
    }
    for (final key in ['focusWallpaper', 'restWallpaper']) {
      final choice = settings[key];
      if (choice == null) continue;
      if (choice is! Map ||
          !['builtin', 'photo', 'solid', 'gradient'].contains(choice['kind']) ||
          choice['value'] is! String ||
          (choice['value'] as String).length > 240) {
        throw const FormatException('backup_settings');
      }
      final colors = choice['colors'];
      if (colors is! List ||
          colors.length > 8 ||
          colors.any(
            (color) => color is! int || color < 0 || color > 0xffffffff,
          )) {
        throw const FormatException('backup_settings');
      }
      if (choice['kind'] == 'photo' &&
          !isSafeImagePath(choice['value'] as String)) {
        throw const FormatException('backup_image_path');
      }
    }
  }

  static bool _validDisplayTitle(String value) {
    if (value.contains('\n') || value.contains('\r')) return false;
    var width = 0.0;
    for (final rune in value.runes) {
      width += rune <= 0x7f ? .5 : 1;
      if (width > 16) return false;
    }
    return true;
  }

  static bool _hasImageSignature(Uint8List bytes, String path) {
    final extension = path.split('.').last.toLowerCase();
    if (extension == 'png') {
      const png = [137, 80, 78, 71, 13, 10, 26, 10];
      return bytes.length >= 8 &&
          List.generate(8, (i) => bytes[i] == png[i]).every((value) => value);
    }
    if (extension == 'jpg' || extension == 'jpeg') {
      return bytes.length >= 3 &&
          bytes[0] == 255 &&
          bytes[1] == 216 &&
          bytes[2] == 255;
    }
    return bytes.length >= 12 &&
        ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP';
  }

  static void _validateTree(Object? root) {
    final stack = <(Object?, int)>[(root, 0)];
    var nodes = 0;
    while (stack.isNotEmpty) {
      final (node, depth) = stack.removeLast();
      if (++nodes > 1200000 || depth > 32) {
        throw const FormatException('backup_structure');
      }
      if (node is Map) {
        if (node.keys.any((key) => key is! String || key.length > 240)) {
          throw const FormatException('backup_structure');
        }
        for (final value in node.values) {
          stack.add((value, depth + 1));
        }
      } else if (node is List) {
        for (final value in node) {
          stack.add((value, depth + 1));
        }
      } else if (node is num && !node.isFinite) {
        throw const FormatException('backup_structure');
      }
    }
  }
}
