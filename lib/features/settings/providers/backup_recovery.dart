import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/providers.dart';
import '../../timer/providers/timer_state.dart';
import 'backup_codec.dart';

const _recoveryFile = 'lumen_backup_recovery_v1.json';
const _recoveryPreference = 'lumen.backup.recovery.v1';

/// A private, local journal for interrupted imports and clears. This format is
/// separate from portable backups and can include a suspended timer.
sealed class BackupRecoveryRecord {
  const BackupRecoveryRecord();

  Map<String, Object?> _toJson();

  String encode() => jsonEncode({'version': 1, ..._toJson()});

  static BackupRecoveryRecord decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('Invalid backup recovery journal');
    }
    return switch (decoded['stage']) {
      'prepared' => PreparedBackupRecovery._fromJson(decoded),
      'committed' => CommittedBackupRecovery(
        clearPhotos: decoded['clearPhotos'] as bool,
      ),
      _ => throw const FormatException('Unknown backup recovery stage'),
    };
  }
}

final class PreparedBackupRecovery extends BackupRecoveryRecord {
  const PreparedBackupRecovery({
    required this.database,
    required this.settings,
    required this.preferences,
    required this.timer,
    this.createdImages = const [],
  });

  final Map<String, dynamic> database, settings, preferences;
  final TimerState timer;
  final List<String> createdImages;

  PreparedBackupRecovery withCreatedImages(List<String> paths) =>
      PreparedBackupRecovery(
        database: database,
        settings: settings,
        preferences: preferences,
        timer: timer,
        createdImages: List.unmodifiable(paths),
      );

  @override
  Map<String, Object?> _toJson() => {
    'stage': 'prepared',
    'database': database,
    'settings': settings,
    'preferences': preferences,
    'timer': timer.toJson(),
    'createdImages': createdImages,
  };

  factory PreparedBackupRecovery._fromJson(Map<String, dynamic> json) {
    final paths = List<String>.from(json['createdImages'] as List);
    final timer = TimerState.fromJson(json['timer'] as Map<String, dynamic>);
    final preferences = json['preferences'] as Map<String, dynamic>;
    if (timer.status == TimerStatus.running ||
        paths.length > 2 ||
        paths.any((path) => !BackupCodec.isSafeImagePath(path)) ||
        preferences.keys.any((key) => !BackupCodec.isBackupPreference(key))) {
      throw const FormatException('Invalid prepared backup recovery journal');
    }
    return PreparedBackupRecovery(
      database: json['database'] as Map<String, dynamic>,
      settings: json['settings'] as Map<String, dynamic>,
      preferences: preferences,
      timer: timer,
      createdImages: List.unmodifiable(paths),
    );
  }
}

final class CommittedBackupRecovery extends BackupRecoveryRecord {
  const CommittedBackupRecovery({required this.clearPhotos});

  final bool clearPhotos;

  @override
  Map<String, Object?> _toJson() => {
    'stage': 'committed',
    'clearPhotos': clearPhotos,
  };
}

abstract interface class BackupRecoveryStore {
  Future<BackupRecoveryRecord?> read();
  Future<void> write(BackupRecoveryRecord record);
  Future<void> clear();
}

final backupRecoveryStoreProvider = Provider<BackupRecoveryStore>((ref) {
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    return FileBackupRecoveryStore();
  }
  return PreferencesBackupRecoveryStore(ref.read(preferencesProvider));
});

class FileBackupRecoveryStore implements BackupRecoveryStore {
  FileBackupRecoveryStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async => File(
    '${(await _directory()).path}${Platform.pathSeparator}$_recoveryFile',
  );

  @override
  Future<BackupRecoveryRecord?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return BackupRecoveryRecord.decode(await file.readAsString());
  }

  @override
  Future<void> write(BackupRecoveryRecord record) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(record.encode(), flush: true);
    // Both paths are in the same directory. Publication is the final operation
    // so an interrupted write leaves the previous journal readable.
    await temporary.rename(file.path);
  }

  @override
  Future<void> clear() async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    if (await temporary.exists()) await temporary.delete();
    if (await file.exists()) await file.delete();
  }
}

class PreferencesBackupRecoveryStore implements BackupRecoveryStore {
  PreferencesBackupRecoveryStore(this._preferences);

  final SharedPreferences _preferences;

  @override
  Future<BackupRecoveryRecord?> read() async {
    // Reads use storage so another app process or a failed write cannot leave
    // the in-memory preferences cache as the source of transaction state.
    await _preferences.reload();
    final value = _preferences.getString(_recoveryPreference);
    return value == null ? null : BackupRecoveryRecord.decode(value);
  }

  @override
  Future<void> write(BackupRecoveryRecord record) async {
    if (!await _preferences.setString(_recoveryPreference, record.encode())) {
      throw StateError('Could not save the backup recovery journal');
    }
  }

  @override
  Future<void> clear() async {
    if (!await _preferences.remove(_recoveryPreference)) {
      throw StateError('Could not clear the backup recovery journal');
    }
  }
}
