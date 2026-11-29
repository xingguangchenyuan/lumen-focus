import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/app_update.dart';
import '../../../data/providers.dart';

const updateLastCheckKey = 'lumen.update.last_check.v1';
const updateSkippedVersionKey = 'lumen.update.skipped_version.v1';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  ready,
  failed,
}

@immutable
class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.manifest,
    this.progress = 0,
    this.packagePath,
    this.errorCode,
    this.manual = false,
    this.installPermissionMissing = false,
  });

  final UpdatePhase phase;
  final UpdateManifest? manifest;
  final double progress;
  final String? packagePath;
  final String? errorCode;

  /// A manual check always reports its outcome; a silent one stays quiet.
  final bool manual;

  /// Set when the downloaded package cannot be handed to the installer yet
  /// (Android 8+ per-app "install unknown apps" switch).
  final bool installPermissionMissing;

  bool get busy =>
      phase == UpdatePhase.checking || phase == UpdatePhase.downloading;

  UpdateState copyWith({
    UpdatePhase? phase,
    UpdateManifest? manifest,
    double? progress,
    String? packagePath,
    String? errorCode,
    bool? manual,
    bool? installPermissionMissing,
  }) => UpdateState(
    phase: phase ?? this.phase,
    manifest: manifest ?? this.manifest,
    progress: progress ?? this.progress,
    packagePath: packagePath ?? this.packagePath,
    errorCode: errorCode ?? this.errorCode,
    manual: manual ?? this.manual,
    installPermissionMissing:
        installPermissionMissing ?? this.installPermissionMissing,
  );
}

final updateHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService(
    client: ref.watch(updateHttpClientProvider),
    readVersion: () async {
      final info = await PackageInfo.fromPlatform();
      return AppVersion(
        buildCode: int.tryParse(info.buildNumber) ?? 0,
        name: info.version,
      );
    },
    cacheDirectory: () async {
      final directory = await getTemporaryDirectory();
      return Directory('${directory.path}/updates');
    },
  );
});

final updateProvider = NotifierProvider<UpdateController, UpdateState>(
  UpdateController.new,
);

class UpdateController extends Notifier<UpdateState> {
  bool _checking = false;
  bool _installing = false;
  int _generation = 0;
  int _permissionGeneration = 0;
  UpdateDownloadCancellation? _downloadCancellation;

  AppUpdateService get _service => ref.read(appUpdateServiceProvider);
  bool get isConfigured => _service.isConfigured;

  @override
  UpdateState build() {
    ref.onDispose(() => _downloadCancellation?.cancel());
    return const UpdateState();
  }

  /// Silent check, throttled to [updateCheckInterval]. Never throws.
  Future<void> checkSilently() async {
    if (!isConfigured) return;
    final preferences = ref.read(preferencesProvider);
    final last = preferences.getInt(updateLastCheckKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - last < updateCheckInterval.inMilliseconds) return;
    await _check(manual: false);
  }

  /// User-initiated check: bypasses the throttle and always reports the result.
  Future<void> checkNow() async {
    if (state.phase == UpdatePhase.downloading || state.packagePath != null) {
      state = state.copyWith(manual: true);
      return;
    }
    if (!isConfigured) {
      state = const UpdateState(
        phase: UpdatePhase.failed,
        errorCode: 'update_not_configured',
        manual: true,
      );
      return;
    }
    await _check(manual: true);
  }

  Future<void> _check({required bool manual}) async {
    if (_checking ||
        _downloadCancellation != null ||
        _installing ||
        state.packagePath != null) {
      return;
    }
    _checking = true;
    state = UpdateState(phase: UpdatePhase.checking, manual: manual);
    try {
      final manifest = await _service.fetchManifest();
      await ref
          .read(preferencesProvider)
          .setInt(updateLastCheckKey, DateTime.now().millisecondsSinceEpoch);
      final current = await _service.currentVersion();
      final skipped = ref
          .read(preferencesProvider)
          .getInt(updateSkippedVersionKey);
      final available =
          manifest != null &&
          manifest.isNewerThan(current.buildCode) &&
          manifest.versionCode != skipped;
      state = UpdateState(
        phase: available ? UpdatePhase.available : UpdatePhase.upToDate,
        manifest: available ? manifest : null,
        manual: manual,
      );
    } on UpdateException catch (error) {
      state = UpdateState(
        phase: UpdatePhase.failed,
        errorCode: error.code,
        manual: manual,
      );
    } on Object {
      state = UpdateState(
        phase: UpdatePhase.failed,
        errorCode: 'update_failed',
        manual: manual,
      );
    } finally {
      _checking = false;
    }
  }

  Future<void> download() async {
    final manifest = state.manifest;
    if (manifest == null ||
        _downloadCancellation != null ||
        state.packagePath != null ||
        (state.phase != UpdatePhase.available &&
            state.phase != UpdatePhase.failed)) {
      return;
    }
    final manual = state.manual;
    final generation = _generation;
    final cancellation = UpdateDownloadCancellation();
    _downloadCancellation = cancellation;
    state = UpdateState(
      phase: UpdatePhase.downloading,
      manifest: manifest,
      manual: manual,
    );
    try {
      final path = await _service.downloadApk(
        manifest,
        cancellation: cancellation,
        onProgress: (received, total) {
          if (!ref.mounted ||
              generation != _generation ||
              cancellation.isCancelled ||
              total == null ||
              total <= 0) {
            return;
          }
          state = state.copyWith(
            progress: (received / total).clamp(0, 1).toDouble(),
          );
        },
      );
      if (!ref.mounted || generation != _generation) return;
      state = UpdateState(
        phase: UpdatePhase.ready,
        manifest: manifest,
        packagePath: path,
        progress: 1,
        manual: manual,
      );
    } on UpdateException catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = UpdateState(
        phase: error.code == 'update_cancelled'
            ? UpdatePhase.available
            : UpdatePhase.failed,
        manifest: manifest,
        errorCode: error.code,
        manual: manual,
      );
    } on Object {
      if (!ref.mounted || generation != _generation) return;
      state = UpdateState(
        phase: UpdatePhase.failed,
        manifest: manifest,
        errorCode: 'update_download_failed',
        manual: manual,
      );
    } finally {
      if (identical(_downloadCancellation, cancellation)) {
        _downloadCancellation = null;
      }
    }
  }

  void cancelDownload() => _downloadCancellation?.cancel();

  Future<void> retry() => state.manifest != null ? download() : checkNow();

  /// Refresh after returning from Android settings, without reopening settings
  /// or launching an installer automatically. Ignore stale reads after a reset,
  /// another permission check, or a user-initiated installation.
  Future<void> refreshInstallPermission() async {
    final path = state.packagePath;
    if (path == null || state.phase != UpdatePhase.ready || _installing) return;
    final generation = _generation;
    final permissionGeneration = ++_permissionGeneration;
    try {
      final allowed = await _service.canInstall();
      if (!ref.mounted ||
          generation != _generation ||
          permissionGeneration != _permissionGeneration ||
          state.packagePath != path ||
          state.phase != UpdatePhase.ready ||
          _installing) {
        return;
      }
      state = UpdateState(
        phase: UpdatePhase.ready,
        manifest: state.manifest,
        packagePath: path,
        progress: 1,
        manual: state.manual,
        installPermissionMissing: !allowed,
        errorCode: !allowed
            ? 'update_install_permission'
            : state.errorCode == 'update_install_permission'
            ? null
            : state.errorCode,
      );
    } on Object {
      // A failed IPC is not a denial. Keep the package and allow a fresh check
      // on the next primary-button press instead of opening settings in a loop.
    }
  }

  /// Every primary-button press checks the current platform permission. The
  /// previous denial only controls the message, never whether installation runs.
  Future<void> install() async {
    final path = state.packagePath;
    if (path == null || _installing) return;
    _installing = true;
    ++_permissionGeneration;
    final generation = _generation;
    try {
      final allowed = await _service.canInstall();
      if (!ref.mounted ||
          generation != _generation ||
          state.packagePath != path) {
        return;
      }
      if (!allowed) {
        final openSettings = state.installPermissionMissing;
        state = state.copyWith(
          phase: UpdatePhase.ready,
          installPermissionMissing: true,
          errorCode: 'update_install_permission',
        );
        if (openSettings) await openInstallPermissionSettings();
        return;
      }
      state = UpdateState(
        phase: UpdatePhase.ready,
        manifest: state.manifest,
        packagePath: path,
        progress: 1,
        manual: state.manual,
      );
      await _service.install(path);
      // Starting Android's installer does not mean the update was installed:
      // the user may cancel. Keep the verified package available for retry.
    } on Object {
      if (!ref.mounted ||
          generation != _generation ||
          state.packagePath != path) {
        return;
      }
      state = state.copyWith(
        phase: UpdatePhase.ready,
        errorCode: 'update_install_failed',
      );
    } finally {
      _installing = false;
    }
  }

  /// Opens the per-app "install unknown apps" switch after the user asked for it.
  Future<void> openInstallPermissionSettings() async {
    try {
      await _service.openInstallPermissionSettings();
    } on Object {
      if (ref.mounted) {
        state = state.copyWith(errorCode: 'update_install_permission');
      }
    }
  }

  Future<void> skip() async {
    final manifest = state.manifest;
    if (manifest != null) {
      await ref
          .read(preferencesProvider)
          .setInt(updateSkippedVersionKey, manifest.versionCode);
    }
    reset();
  }

  void reset() {
    _generation++;
    _downloadCancellation?.cancel();
    state = const UpdateState();
  }
}
