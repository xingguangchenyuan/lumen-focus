import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen_focus/core/app_update.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/settings/providers/update_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'https://example.com/lumen/';

UpdateManifest _parse(Map<String, dynamic> overrides) {
  final manifest = <String, dynamic>{
    'versionCode': 3,
    'versionName': '0.1.2',
    'apkUrl': 'app-release.apk',
    'sha256': 'a' * 64,
    ...overrides,
  };
  return UpdateManifest.parse(jsonEncode(manifest), base: Uri.parse(_base));
}

void main() {
  group('manifest', () {
    test('a valid manifest resolves its package relative to the channel', () {
      final manifest = _parse({
        'notes': ['Fix A', ' ', 'Fix B'],
        'mandatory': true,
      });
      expect(manifest.versionCode, 3);
      expect(manifest.versionName, '0.1.2');
      expect(
        manifest.apkUri,
        Uri.parse('https://example.com/lumen/app-release.apk'),
      );
      expect(manifest.notes, ['Fix A', 'Fix B']);
      expect(manifest.mandatory, isTrue);
      expect(manifest.isNewerThan(2), isTrue);
      expect(manifest.isNewerThan(3), isFalse);
    });

    test('plaintext download hosts are rejected', () {
      expect(
        () => _parse({'apkUrl': 'http://example.com/app.apk'}),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'update_manifest_insecure_url',
          ),
        ),
      );
    });

    test('loopback http is allowed for local publishing', () {
      final manifest = _parse({'apkUrl': 'http://127.0.0.1:8080/app.apk'});
      expect(manifest.apkUri.scheme, 'http');
    });

    test('missing or malformed checksums are rejected', () {
      expect(() => _parse({'sha256': 'abc'}), throwsFormatException);
      expect(() => _parse({'sha256': 'z' * 64}), throwsFormatException);
    });

    test('invalid version fields are rejected', () {
      expect(() => _parse({'versionCode': 0}), throwsFormatException);
      expect(() => _parse({'versionCode': '3'}), throwsFormatException);
      expect(() => _parse({'versionName': ''}), throwsFormatException);
    });

    test('notes must be strings', () {
      expect(
        () => _parse({
          'notes': [1],
        }),
        throwsFormatException,
      );
    });
  });

  group('service', () {
    late Directory cache;

    setUp(() => cache = Directory.systemTemp.createTempSync('lumen-update'));
    tearDown(() {
      if (cache.existsSync()) cache.deleteSync(recursive: true);
    });

    AppUpdateService build(
      http.Client client, {
      int buildCode = 2,
      ApkInstaller? installer,
    }) => AppUpdateService(
      client: client,
      readVersion: () async => AppVersion(buildCode: buildCode, name: '0.1.1'),
      cacheDirectory: () async => cache,
      installer: installer ?? _FakeInstaller(),
      baseUrl: _base,
    );

    test('no channel is configured for a default build', () async {
      final service = AppUpdateService(
        client: MockClient((_) async => http.Response('', 500)),
        readVersion: () async => const AppVersion(buildCode: 1, name: '0.0.1'),
        cacheDirectory: () async => cache,
        installer: _FakeInstaller(),
        baseUrl: '',
      );
      expect(service.isConfigured, isFalse);
      expect(await service.fetchManifest(), isNull);
    });

    test('http failures surface a typed error', () async {
      final service = build(
        MockClient((_) async => http.Response('nope', 503)),
      );
      await expectLater(
        service.fetchManifest(),
        throwsA(
          isA<UpdateException>().having(
            (error) => error.code,
            'code',
            'update_http_503',
          ),
        ),
      );
    });

    test('download verifies the checksum and reports progress', () async {
      final bytes = utf8.encode('fake apk payload');
      final digest = sha256.convert(bytes).toString();
      final service = build(
        MockClient((request) async {
          if (request.url.path.endsWith('version.json')) {
            return http.Response(
              jsonEncode({
                'versionCode': 3,
                'versionName': '0.1.2',
                'apkUrl': 'app.apk',
                'sha256': digest,
              }),
              200,
            );
          }
          return http.Response.bytes(bytes, 200);
        }),
      );

      final manifest = await service.fetchManifest();
      expect(manifest, isNotNull);
      final seen = <double>[];
      final path = await service.downloadApk(
        manifest!,
        onProgress: (received, total) {
          if (total != null && total > 0) seen.add(received / total);
        },
      );

      expect(File(path).readAsBytesSync(), bytes);
      expect(File('$path.part').existsSync(), isFalse);
      expect(seen, isNotEmpty);
    });

    test('a checksum mismatch deletes the download', () async {
      final service = build(
        MockClient((request) async {
          if (request.url.path.endsWith('version.json')) {
            return http.Response(
              jsonEncode({
                'versionCode': 3,
                'versionName': '0.1.2',
                'apkUrl': 'app.apk',
                'sha256': 'b' * 64,
              }),
              200,
            );
          }
          return http.Response.bytes(utf8.encode('tampered'), 200);
        }),
      );

      final manifest = (await service.fetchManifest())!;
      await expectLater(
        service.downloadApk(manifest),
        throwsA(
          isA<UpdateException>().having(
            (error) => error.code,
            'code',
            'update_checksum',
          ),
        ),
      );
      expect(
        cache.listSync().whereType<File>().where(
          (file) => file.path.endsWith('.apk') || file.path.endsWith('.part'),
        ),
        isEmpty,
      );
    });

    test('install delegates to the platform installer', () async {
      final installer = _FakeInstaller();
      final service = build(
        MockClient((_) async => http.Response('', 500)),
        installer: installer,
      );
      await service.install('/tmp/update.apk');
      expect(installer.installed, ['/tmp/update.apk']);
    });
  });

  group('controller', () {
    test('manual check publishes an available update', () async {
      final bytes = utf8.encode('apk');
      final harness = await _ControllerHarness.create(
        manifest: _manifestFor(bytes),
        packageBytes: bytes,
      );
      addTearDown(harness.dispose);

      await harness.controller.checkNow();
      expect(harness.state.phase, UpdatePhase.available);
      expect(harness.state.manifest?.versionName, '0.1.2');
      expect(harness.state.manual, isTrue);
    });

    test('an older build reports up to date without a manifest', () async {
      final bytes = utf8.encode('apk');
      final harness = await _ControllerHarness.create(
        manifest: _manifestFor(bytes, versionCode: 1),
        packageBytes: bytes,
      );
      addTearDown(harness.dispose);

      await harness.controller.checkNow();
      expect(harness.state.phase, UpdatePhase.upToDate);
      expect(harness.state.manifest, isNull);
    });

    test('silent checks are throttled to once per interval', () async {
      final bytes = utf8.encode('apk');
      final harness = await _ControllerHarness.create(
        manifest: _manifestFor(bytes),
        packageBytes: bytes,
      );
      addTearDown(harness.dispose);

      await harness.controller.checkSilently();
      expect(harness.state.phase, UpdatePhase.available);
      harness.controller.reset();
      await harness.controller.checkSilently();
      expect(
        harness.state.phase,
        UpdatePhase.idle,
        reason: 'A second silent check within a day must not run.',
      );
    });

    test('download then install reaches the platform installer', () async {
      final bytes = utf8.encode('apk payload');
      final harness = await _ControllerHarness.create(
        manifest: _manifestFor(bytes),
        packageBytes: bytes,
      );
      addTearDown(harness.dispose);

      await harness.controller.checkNow();
      await harness.controller.download();
      expect(harness.state.phase, UpdatePhase.ready);
      final path = harness.state.packagePath!;
      expect(File(path).existsSync(), isTrue);

      await harness.controller.install();
      expect(harness.installer.installed, [path]);
      expect(harness.state.phase, UpdatePhase.ready);
      expect(harness.state.packagePath, path);
    });

    test(
      'install stops at the permission step instead of failing silently',
      () async {
        final bytes = utf8.encode('apk payload');
        final harness = await _ControllerHarness.create(
          manifest: _manifestFor(bytes),
          packageBytes: bytes,
        );
        addTearDown(harness.dispose);
        harness.installer.allowed = false;

        await harness.controller.checkNow();
        await harness.controller.download();
        await harness.controller.install();

        expect(harness.state.installPermissionMissing, isTrue);
        expect(harness.state.errorCode, 'update_install_permission');
        expect(harness.installer.installed, isEmpty);

        await harness.controller.openInstallPermissionSettings();
        expect(harness.installer.settingsOpened, 1);
      },
    );

    test('skipping a version stops it from being offered again', () async {
      final bytes = utf8.encode('apk');
      final harness = await _ControllerHarness.create(
        manifest: _manifestFor(bytes),
        packageBytes: bytes,
      );
      addTearDown(harness.dispose);

      await harness.controller.checkNow();
      expect(harness.state.phase, UpdatePhase.available);
      await harness.controller.skip();
      expect(harness.state.phase, UpdatePhase.idle);

      await harness.controller.checkNow();
      expect(harness.state.phase, UpdatePhase.upToDate);
    });
  });
}

class _FakeInstaller implements ApkInstaller {
  final installed = <String>[];
  bool allowed = true;
  int settingsOpened = 0;

  @override
  Future<void> install(String path) async => installed.add(path);

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallPermissionSettings() async => settingsOpened++;
}

class _ControllerHarness {
  _ControllerHarness._({
    required this.container,
    required this.cache,
    required this.installer,
  });

  static Future<_ControllerHarness> create({
    required Map<String, dynamic> manifest,
    required List<int> packageBytes,
    int buildCode = 2,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final cache = Directory.systemTemp.createTempSync('lumen-update-ctrl');
    final installer = _FakeInstaller();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        appUpdateServiceProvider.overrideWith(
          (ref) => AppUpdateService(
            client: MockClient((request) async {
              if (request.url.path.endsWith('version.json')) {
                return http.Response(jsonEncode(manifest), 200);
              }
              return http.Response.bytes(packageBytes, 200);
            }),
            readVersion: () async =>
                AppVersion(buildCode: buildCode, name: '0.1.1'),
            cacheDirectory: () async => cache,
            installer: installer,
            baseUrl: _base,
          ),
        ),
      ],
    );
    return _ControllerHarness._(
      container: container,
      cache: cache,
      installer: installer,
    );
  }

  final ProviderContainer container;
  final Directory cache;
  final _FakeInstaller installer;

  UpdateController get controller => container.read(updateProvider.notifier);
  UpdateState get state => container.read(updateProvider);

  void dispose() {
    container.dispose();
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  }
}

Map<String, dynamic> _manifestFor(List<int> bytes, {int versionCode = 3}) => {
  'versionCode': versionCode,
  'versionName': '0.1.2',
  'apkUrl': 'app.apk',
  'sha256': sha256.convert(bytes).toString(),
  'notes': ['Fix A'],
};
