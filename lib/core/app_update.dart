// Named parameters cannot be private, so the constructor assigns through the
// parameter names while the fields stay private.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Base URL of the update channel, for example `https://example.com/lumen`.
///
/// It is a build-time constant on purpose: a released build must never be
/// re-pointed at another host by persisted state or remote configuration.
/// Leave it empty to ship a build with updating disabled.
const updateBaseUrl = String.fromEnvironment('UPDATE_BASE_URL');

const updateManifestName = 'version.json';
const updateCheckInterval = Duration(hours: 24);
const _requestTimeout = Duration(seconds: 15);
const _maxManifestBytes = 64 * 1024;
const _maxApkBytes = 512 * 1024 * 1024;

@immutable
class AppVersion {
  const AppVersion({required this.buildCode, required this.name});
  final int buildCode;
  final String name;
}

/// A published release as described by `version.json`.
@immutable
class UpdateManifest {
  const UpdateManifest({
    required this.versionCode,
    required this.versionName,
    required this.apkUri,
    required this.sha256,
    this.notes = const [],
    this.mandatory = false,
  });

  final int versionCode;
  final String versionName;
  final Uri apkUri;
  final String sha256;
  final List<String> notes;
  final bool mandatory;

  /// Parses and validates a published manifest.
  ///
  /// Throws [FormatException] for anything that would make an automatic install
  /// unsafe: a non-HTTPS download, a missing checksum or a malformed version.
  factory UpdateManifest.parse(String source, {required Uri base}) {
    if (source.length > _maxManifestBytes) {
      throw const FormatException('update_manifest_too_large');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('update_manifest_invalid_json');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('update_manifest_not_object');
    }

    final versionCode = decoded['versionCode'];
    if (versionCode is! int || versionCode <= 0) {
      throw const FormatException('update_manifest_version_code');
    }
    final versionName = decoded['versionName'];
    if (versionName is! String ||
        versionName.trim().isEmpty ||
        versionName.length > 40) {
      throw const FormatException('update_manifest_version_name');
    }
    final rawUrl = decoded['apkUrl'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) {
      throw const FormatException('update_manifest_apk_url');
    }
    final Uri apkUri;
    try {
      apkUri = base.resolve(rawUrl.trim());
    } on FormatException {
      throw const FormatException('update_manifest_apk_url');
    }
    // Installing a package over plaintext HTTP would let any network hop swap the
    // binary. Loopback stays available for local publishing tests.
    final loopback =
        apkUri.host == 'localhost' ||
        apkUri.host == '127.0.0.1' ||
        apkUri.host == '::1';
    if (!apkUri.hasAuthority ||
        (apkUri.scheme != 'https' && !(apkUri.scheme == 'http' && loopback))) {
      throw const FormatException('update_manifest_insecure_url');
    }

    final checksum = decoded['sha256'];
    if (checksum is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(checksum.toLowerCase())) {
      throw const FormatException('update_manifest_checksum');
    }

    final notes = <String>[];
    final rawNotes = decoded['notes'];
    if (rawNotes is String) {
      if (rawNotes.trim().isNotEmpty) notes.add(rawNotes.trim());
    } else if (rawNotes is List) {
      for (final note in rawNotes) {
        if (note is! String) {
          throw const FormatException('update_manifest_notes');
        }
        final trimmed = note.trim();
        if (trimmed.isNotEmpty) notes.add(trimmed);
      }
    } else if (rawNotes != null) {
      throw const FormatException('update_manifest_notes');
    }
    if (notes.length > 12 || notes.any((note) => note.length > 500)) {
      throw const FormatException('update_manifest_notes');
    }

    final mandatory = decoded['mandatory'] ?? false;
    if (mandatory is! bool) {
      throw const FormatException('update_manifest_mandatory');
    }

    return UpdateManifest(
      versionCode: versionCode,
      versionName: versionName.trim(),
      apkUri: apkUri,
      sha256: checksum.toLowerCase(),
      notes: List.unmodifiable(notes),
      mandatory: mandatory,
    );
  }

  bool isNewerThan(int buildCode) => versionCode > buildCode;
}

/// Installs a downloaded package. Android only; iOS has no equivalent.
abstract interface class ApkInstaller {
  Future<void> install(String path);

  /// Whether the platform currently allows this app to hand packages to the
  /// system installer. Android 8+ gates this per app.
  Future<bool> canInstall();

  Future<void> openInstallPermissionSettings();
}

class PlatformApkInstaller implements ApkInstaller {
  const PlatformApkInstaller();

  static const MethodChannel _channel = MethodChannel(
    'app.lumenfocus/app_update',
  );

  @override
  Future<void> install(String path) =>
      _channel.invokeMethod<void>('installApk', {'path': path});

  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstallPackages') ?? false;

  @override
  Future<void> openInstallPermissionSettings() =>
      _channel.invokeMethod<void>('openInstallPermissionSettings');
}

class UpdateException implements Exception {
  const UpdateException(this.code);
  final String code;
  @override
  String toString() => 'UpdateException($code)';
}

/// A cancellation signal for one package download. Cancelling also aborts the
/// HTTP request; the download future completes after its temporary file is gone.
class UpdateDownloadCancellation {
  final _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!isCancelled) _cancelled.complete();
  }
}

/// Fetches release metadata and downloads the package.
///
/// Every collaborator is injectable so the whole flow can be tested without a
/// network, a device or a real installer.
class AppUpdateService {
  AppUpdateService({
    required http.Client client,
    required Future<AppVersion> Function() readVersion,
    required Future<Directory> Function() cacheDirectory,
    ApkInstaller installer = const PlatformApkInstaller(),
    String baseUrl = updateBaseUrl,
    Duration downloadIdleTimeout = _requestTimeout,
  }) : _client = client,
       _readVersion = readVersion,
       _cacheDirectory = cacheDirectory,
       _installer = installer,
       _baseUrl = baseUrl,
       _downloadIdleTimeout = downloadIdleTimeout;

  final http.Client _client;
  final Future<AppVersion> Function() _readVersion;
  final Future<Directory> Function() _cacheDirectory;
  final ApkInstaller _installer;
  final String _baseUrl;
  final Duration _downloadIdleTimeout;

  bool get isConfigured => _baseUrl.trim().isNotEmpty;

  Future<AppVersion> currentVersion() => _readVersion();

  /// Downloads and validates `version.json`, or returns null when this build has
  /// no update channel configured.
  Future<UpdateManifest?> fetchManifest() async {
    if (!isConfigured) return null;
    final base = Uri.parse(_baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/');
    final manifestUri = base.resolve(updateManifestName);
    if (manifestUri.scheme != 'https' && manifestUri.scheme != 'http') {
      throw const UpdateException('update_insecure_base');
    }
    final http.Response response;
    try {
      response = await _client
          .get(manifestUri, headers: const {'Accept': 'application/json'})
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw const UpdateException('update_timeout');
    } on http.ClientException {
      throw const UpdateException('update_network');
    } on SocketException {
      throw const UpdateException('update_network');
    }
    if (response.statusCode != 200) {
      throw UpdateException('update_http_${response.statusCode}');
    }
    if (response.bodyBytes.length > _maxManifestBytes) {
      throw const UpdateException('update_manifest_too_large');
    }
    final String body;
    try {
      body = utf8.decode(response.bodyBytes);
    } on FormatException {
      throw const UpdateException('update_manifest_encoding');
    }
    try {
      return UpdateManifest.parse(body, base: manifestUri);
    } on FormatException catch (error) {
      throw UpdateException(error.message);
    }
  }

  /// Streams the package into the cache directory and verifies its checksum
  /// before returning the local path. The timeout measures time without bytes,
  /// so a large package that keeps making progress can finish at any speed.
  Future<String> downloadApk(
    UpdateManifest manifest, {
    void Function(int received, int? total)? onProgress,
    UpdateDownloadCancellation? cancellation,
  }) async {
    final abort = Completer<void>();
    final stopped = Completer<void>();
    Object? failure;
    StackTrace? failureStack;
    Timer? timer;
    var finished = false;
    var published = false;
    var succeeded = false;
    File? partial;
    File? target;
    IOSink? sink;
    ByteConversionSink? hasher;
    http.StreamedResponse? response;
    StreamSubscription<List<int>>? subscription;

    void stop(Object error, [StackTrace? stack]) {
      if (finished || failure != null) return;
      failure = error is TimeoutException
          ? const UpdateException('update_timeout')
          : error is http.ClientException || error is SocketException
          ? const UpdateException('update_network')
          : error;
      failureStack = stack ?? StackTrace.current;
      timer?.cancel();
      if (!abort.isCompleted) abort.complete();
      stopped.complete();
    }

    void throwIfStopped() {
      if (failure case final error?) {
        Error.throwWithStackTrace(error, failureStack!);
      }
    }

    Future<T> whileActive<T>(Future<T> future) => Future.any([
      future,
      stopped.future.then<T>((_) {
        throwIfStopped();
        throw StateError('download_stopped');
      }),
    ]);

    void startIdleTimer() {
      timer?.cancel();
      timer = Timer(
        _downloadIdleTimeout,
        () => stop(const UpdateException('update_timeout')),
      );
    }

    if (cancellation != null) {
      if (cancellation.isCancelled) {
        stop(const UpdateException('update_cancelled'));
      } else {
        unawaited(
          cancellation.whenCancelled.then((_) {
            stop(const UpdateException('update_cancelled'));
          }),
        );
      }
    }

    try {
      throwIfStopped();
      final directory = await _cacheDirectory();
      await directory.create(recursive: true);
      target = File(
        '${directory.path}/lumen-focus-${manifest.versionCode}.apk',
      );
      partial = File('${target.path}.part');
      if (await partial.exists()) await partial.delete();
      // Permission screens or process recreation must not require another APK
      // transfer. Trust a cached file only after checking the current manifest's
      // size limit and SHA-256 again; a partial or corrupt file is never reused.
      if (await target.exists()) {
        try {
          final length = await target.length();
          if (length > 0 && length <= _maxApkBytes) {
            final digest = await whileActive(
              sha256.bind(target.openRead().timeout(_requestTimeout)).first,
            );
            throwIfStopped();
            if (digest.toString() == manifest.sha256) {
              onProgress?.call(length, length);
              if (cancellation?.isCancelled ?? false) {
                throw const UpdateException('update_cancelled');
              }
              throwIfStopped();
              succeeded = true;
              return target.path;
            }
          }
        } on FileSystemException {
          // Cache eviction/read failure falls back to a fresh verified download.
        }
      }
      throwIfStopped();

      final request = http.AbortableRequest(
        'GET',
        manifest.apkUri,
        abortTrigger: abort.future,
      );
      timer = Timer(
        _requestTimeout,
        () => stop(const UpdateException('update_timeout')),
      );
      final incoming = await whileActive(
        _client.send(request).then((value) {
          // A custom client may deliver headers even after abortion. Dispose that
          // late response instead of leaving a live connection behind.
          if (failure != null) {
            unawaited(
              value.stream
                  .listen(null, onError: (Object _) {})
                  .cancel()
                  .catchError((Object _) {}),
            );
            throwIfStopped();
          }
          return value;
        }),
      );
      response = incoming;
      timer?.cancel();
      throwIfStopped();
      if (incoming.statusCode != 200) {
        throw UpdateException('update_http_${incoming.statusCode}');
      }
      final total = incoming.contentLength;
      if (total != null && total > _maxApkBytes) {
        throw const UpdateException('update_package_too_large');
      }

      final digestSink = _DigestSink();
      final digest = sha256.startChunkedConversion(digestSink);
      hasher = digest;
      final output = partial.openWrite();
      sink = output;
      // IOSink reports asynchronous disk errors through done, even before close.
      // Listen immediately so these failures also stop the network subscription.
      unawaited(
        output.done.then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) => stop(error, stack),
        ),
      );
      // Opening an IOSink is lazy: start its consumer and observe opening errors
      // before waiting for network bytes, even if the server never sends any.
      output.add(const <int>[]);
      await output.flush();
      throwIfStopped();
      var received = 0;
      final bodyDone = Completer<void>();
      startIdleTimer();
      subscription = incoming.stream.listen(
        (chunk) {
          if (failure != null || chunk.isEmpty) return;
          startIdleTimer();
          received += chunk.length;
          if (received > _maxApkBytes) {
            stop(const UpdateException('update_package_too_large'));
            return;
          }
          try {
            digest.add(chunk);
            output.add(chunk);
            onProgress?.call(received, total);
          } on Object catch (error, stack) {
            stop(error, stack);
          }
        },
        onError: (Object error, StackTrace stack) => stop(error, stack),
        onDone: () => bodyDone.complete(),
      );
      await whileActive(bodyDone.future);
      timer?.cancel();
      throwIfStopped();
      if (total != null && received != total) {
        throw const UpdateException('update_network');
      }
      await output.flush();
      await output.close();
      sink = null;
      digest.close();
      hasher = null;
      throwIfStopped();
      if (digestSink.value.toString() != manifest.sha256) {
        throw const UpdateException('update_checksum');
      }
      if (await target.exists()) await target.delete();
      throwIfStopped();
      await partial.rename(target.path);
      published = true;
      throwIfStopped();
      succeeded = true;
      return target.path;
    } on Object catch (error, stack) {
      throwIfStopped();
      if (error is TimeoutException) {
        throw const UpdateException('update_timeout');
      }
      if (error is http.ClientException || error is SocketException) {
        throw const UpdateException('update_network');
      }
      Error.throwWithStackTrace(error, stack);
    } finally {
      finished = true;
      timer?.cancel();
      if (!abort.isCompleted) abort.complete();
      if (subscription != null) {
        await subscription.cancel().catchError((Object _) {});
      } else if (response != null) {
        await response.stream
            .listen(null, onError: (Object _) {})
            .cancel()
            .catchError((Object _) {});
      }
      await sink?.close().catchError((Object _) {});
      hasher?.close();
      if (!succeeded) {
        if (partial != null && await partial.exists()) {
          await partial.delete().catchError((Object _) => partial!);
        }
        if (published && target != null && await target.exists()) {
          await target.delete().catchError((Object _) => target!);
        }
      }
    }
  }

  Future<void> install(String path) => _installer.install(path);

  Future<bool> canInstall() => _installer.canInstall();

  Future<void> openInstallPermissionSettings() =>
      _installer.openInstallPermissionSettings();
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
