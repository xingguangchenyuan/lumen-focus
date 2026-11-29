// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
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
import 'package:lumen_focus/features/settings/view/update_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _path = '/verified/downloaded.apk';
final _manifest = UpdateManifest(
  versionCode: 4,
  versionName: '0.1.3',
  apkUri: Uri.parse('https://example.com/app.apk'),
  sha256: 'a' * 64,
);

class _PermissionService extends AppUpdateService {
  _PermissionService()
    : super(
        client: MockClient((_) async => http.Response('', 500)),
        readVersion: () async => const AppVersion(buildCode: 3, name: '0.1.2'),
        cacheDirectory: () async => Directory.systemTemp,
        baseUrl: 'https://example.com/',
      );

  bool allowed = false;
  bool failInstall = false;
  bool failSettings = false;
  bool stallFirstDownload = false;
  bool failFirstDownload = false;
  bool failPermissionCheck = false;
  Completer<bool>? nextPermissionCheck;
  int permissionChecks = 0;
  int settingsOpened = 0;
  int downloads = 0;
  int checks = 0;
  final installs = <String>[];

  @override
  Future<bool> canInstall() async {
    permissionChecks++;
    final pending = nextPermissionCheck;
    nextPermissionCheck = null;
    if (pending != null) return pending.future;
    if (failPermissionCheck) throw StateError('permission IPC unavailable');
    return allowed;
  }

  @override
  Future<void> openInstallPermissionSettings() async {
    settingsOpened++;
    if (failSettings) throw StateError('settings unavailable');
  }

  @override
  Future<void> install(String path) async {
    installs.add(path);
    if (failInstall) throw StateError('installer unavailable');
  }

  @override
  Future<UpdateManifest?> fetchManifest() async {
    checks++;
    return _manifest;
  }

  @override
  Future<String> downloadApk(
    UpdateManifest manifest, {
    void Function(int received, int? total)? onProgress,
    UpdateDownloadCancellation? cancellation,
  }) async {
    downloads++;
    if (downloads == 1 && stallFirstDownload) {
      await cancellation!.whenCancelled;
      throw const UpdateException('update_cancelled');
    }
    if (downloads == 1 && failFirstDownload) {
      throw const UpdateException('update_timeout');
    }
    return _path;
  }
}

class _ReadyController extends UpdateController {
  @override
  UpdateState build() => UpdateState(
    phase: UpdatePhase.ready,
    manifest: _manifest,
    packagePath: _path,
    progress: 1,
  );
}

class _AvailableController extends UpdateController {
  @override
  UpdateState build() =>
      UpdateState(phase: UpdatePhase.available, manifest: _manifest);
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  _PermissionService service, {
  bool available = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      appUpdateServiceProvider.overrideWithValue(service),
      updateProvider.overrideWith(
        available ? _AvailableController.new : _ReadyController.new,
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });
  await _show(tester, container);
  return container;
}

Future<void> _show(WidgetTester tester, ProviderContainer container) =>
    tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: UpdateSheet())),
      ),
    );

Future<void> _pressPrimary(WidgetTester tester) async {
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'returning from install settings refreshes the button without restarting or downloading',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      await _pressPrimary(tester);
      expect(service.settingsOpened, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      service.allowed = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(container.read(updateProvider).installPermissionMissing, isFalse);
      expect(container.read(updateProvider).errorCode, isNull);
      expect(find.widgetWithText(FilledButton, 'Install now'), findsOneWidget);
      expect(
        service.installs,
        isEmpty,
        reason: 'Returning should not install without a user tap.',
      );
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
      expect(service.settingsOpened, 1);
      expect(service.downloads, 0);
    },
  );

  testWidgets(
    'returning without granting permission never reopens settings automatically',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      await _pressPrimary(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(service.settingsOpened, 1);
      expect(service.installs, isEmpty);
      expect(container.read(updateProvider).packagePath, _path);
      expect(
        find.widgetWithText(FilledButton, 'Allow installs'),
        findsOneWidget,
      );
      service.allowed = true;
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
      expect(service.settingsOpened, 1);
    },
  );

  testWidgets(
    'cancelling the system installer retains the package for another explicit install',
    (tester) async {
      final service = _PermissionService()..allowed = true;
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      expect(container.read(updateProvider).phase, UpdatePhase.ready);
      expect(container.read(updateProvider).packagePath, _path);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(service.installs, [
        _path,
      ], reason: 'Resume must not loop into the installer.');
      await _pressPrimary(tester);
      expect(service.installs, [_path, _path]);
      expect(service.downloads, 0);
    },
  );

  testWidgets(
    'stale denied refresh cannot overwrite a newer successful manual permission check',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      final controller = container.read(updateProvider.notifier);
      final gate = Completer<bool>();
      service.nextPermissionCheck = gate;
      final pending = controller.refreshInstallPermission();
      service.allowed = true;
      await controller.install();
      gate.complete(false);
      await pending;
      expect(container.read(updateProvider).installPermissionMissing, isFalse);
      expect(container.read(updateProvider).errorCode, isNull);
      expect(service.installs, [_path]);
    },
  );

  testWidgets(
    'reset during a permission refresh never restores a stale package',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      final controller = container.read(updateProvider.notifier);
      final gate = Completer<bool>();
      service.nextPermissionCheck = gate;
      final pending = controller.refreshInstallPermission();
      controller.reset();
      gate.complete(false);
      await pending;
      expect(container.read(updateProvider).phase, UpdatePhase.idle);
      expect(container.read(updateProvider).packagePath, isNull);
      expect(service.settingsOpened, 0);
    },
  );

  testWidgets(
    'reset during manual permission checking never launches a stale installer',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      final controller = container.read(updateProvider.notifier);
      final gate = Completer<bool>();
      service.nextPermissionCheck = gate;
      final pending = controller.install();
      controller.reset();
      gate.complete(true);
      await pending;
      expect(container.read(updateProvider).phase, UpdatePhase.idle);
      expect(service.installs, isEmpty);
    },
  );

  testWidgets(
    'permission refresh IPC failure keeps the APK and manual install remains retryable',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      service.failPermissionCheck = true;
      await container.read(updateProvider.notifier).refreshInstallPermission();
      expect(container.read(updateProvider).packagePath, _path);
      expect(service.settingsOpened, 0);
      service
        ..failPermissionCheck = false
        ..allowed = true;
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
      expect(container.read(updateProvider).installPermissionMissing, isFalse);
    },
  );

  testWidgets(
    'resume without a downloaded APK never asks for install permission',
    (tester) async {
      final service = _PermissionService();
      await _open(tester, service, available: true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(service.permissionChecks, 0);
      expect(service.settingsOpened, 0);
    },
  );

  // Migrated from artifacts/audit-20261125/review_regressions_test.dart A4.
  testWidgets(
    'A4 granting permission makes the next primary click install the same APK',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      expect(container.read(updateProvider).installPermissionMissing, isTrue);
      expect(service.installs, isEmpty);
      await _pressPrimary(tester);
      expect(service.settingsOpened, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      service.allowed = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
      expect(service.settingsOpened, 1);
      expect(service.permissionChecks, 4);
      expect(service.downloads, 0);
      expect(container.read(updateProvider).phase, UpdatePhase.ready);
    },
  );

  testWidgets(
    'denying permission again remains actionable and checks each click',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      await _pressPrimary(tester);
      await _pressPrimary(tester);
      expect(service.settingsOpened, 2);
      expect(service.permissionChecks, 3);
      expect(service.installs, isEmpty);
      expect(container.read(updateProvider).packagePath, _path);
      service.allowed = true;
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
    },
  );

  testWidgets(
    'reopening the sheet preserves the ready package and permission flow',
    (tester) async {
      final service = _PermissionService();
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await container.read(updateProvider.notifier).checkNow();
      expect(container.read(updateProvider).packagePath, _path);
      expect(service.checks, 0);
      await _show(tester, container);
      service.allowed = true;
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
      expect(service.downloads, 0);
      expect(service.settingsOpened, 0);
    },
  );

  testWidgets(
    'installer launch failure keeps the same package ready for retry',
    (tester) async {
      final service = _PermissionService()
        ..allowed = true
        ..failInstall = true;
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      expect(container.read(updateProvider).phase, UpdatePhase.ready);
      expect(container.read(updateProvider).errorCode, 'update_install_failed');
      expect(container.read(updateProvider).packagePath, _path);
      service.failInstall = false;
      await _pressPrimary(tester);
      expect(service.installs, [_path, _path]);
      expect(container.read(updateProvider).phase, UpdatePhase.ready);
    },
  );

  testWidgets(
    'settings launch failure still permits installation once granted',
    (tester) async {
      final service = _PermissionService()..failSettings = true;
      final container = await _open(tester, service);
      await _pressPrimary(tester);
      await _pressPrimary(tester);
      expect(container.read(updateProvider).phase, UpdatePhase.ready);
      expect(container.read(updateProvider).packagePath, _path);
      service.allowed = true;
      await _pressPrimary(tester);
      expect(service.installs, [_path]);
    },
  );

  testWidgets(
    'A5 downloading exposes cancel and retries without checking metadata again',
    (tester) async {
      final service = _PermissionService()..stallFirstDownload = true;
      final container = await _open(tester, service, available: true);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(container.read(updateProvider).phase, UpdatePhase.downloading);
      expect(find.text('Cancel download'), findsOneWidget);
      await tester.tap(find.text('Cancel download'));
      await tester.pumpAndSettle();
      expect(container.read(updateProvider).phase, UpdatePhase.available);
      expect(container.read(updateProvider).progress, 0);
      expect(find.text('Download cancelled'), findsOneWidget);
      await _pressPrimary(tester);
      expect(service.downloads, 2);
      expect(service.checks, 0);
      expect(container.read(updateProvider).phase, UpdatePhase.ready);
    },
  );

  testWidgets('download failure retry uses the retained manifest', (
    tester,
  ) async {
    final service = _PermissionService()..failFirstDownload = true;
    final container = await _open(tester, service, available: true);
    await _pressPrimary(tester);
    expect(container.read(updateProvider).phase, UpdatePhase.failed);
    await _pressPrimary(tester);
    expect(service.downloads, 2);
    expect(service.checks, 0);
    expect(container.read(updateProvider).phase, UpdatePhase.ready);
    expect(container.read(updateProvider).errorCode, isNull);
  });

  test('A4 authorization installs the previously checksum-verified file without redownload', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final cache = Directory.systemTemp.createTempSync(
      'lumen-update-permission-',
    );
    final bytes = utf8.encode('checksum verified apk');
    final installer = _Installer();
    var packageRequests = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('version.json')) {
        return http.Response(
          jsonEncode({
            'versionCode': 4,
            'versionName': '0.1.3',
            'apkUrl': 'app.apk',
            'sha256': sha256.convert(bytes).toString(),
          }),
          200,
        );
      }
      packageRequests++;
      return http.Response.bytes(bytes, 200);
    });
    final service = AppUpdateService(
      client: client,
      readVersion: () async => const AppVersion(buildCode: 3, name: '0.1.2'),
      cacheDirectory: () async => cache,
      installer: installer,
      baseUrl: 'https://example.com/',
    );
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        appUpdateServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(() {
      container.dispose();
      client.close();
      if (cache.existsSync()) cache.deleteSync(recursive: true);
    });
    final controller = container.read(updateProvider.notifier);
    await controller.checkNow();
    await controller.download();
    final path = container.read(updateProvider).packagePath!;
    expect(File(path).readAsBytesSync(), bytes);
    await controller.install();
    await controller.install();
    expect(installer.settingsOpened, 1);
    expect(container.read(updateProvider).packagePath, path);
    await controller.checkNow();
    installer.allowed = true;
    await controller.install();
    expect(installer.installs, [path]);
    expect(packageRequests, 1);
  });
}

class _Installer implements ApkInstaller {
  bool allowed = false;
  int settingsOpened = 0;
  final installs = <String>[];
  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<void> install(String path) async => installs.add(path);
  @override
  Future<void> openInstallPermissionSettings() async => settingsOpened++;
}
