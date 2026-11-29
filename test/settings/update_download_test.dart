import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lumen_focus/core/app_update.dart';

const _idle = Duration(milliseconds: 150);

Matcher _failsWith(String code) =>
    throwsA(isA<UpdateException>().having((error) => error.code, 'code', code));

UpdateManifest _manifest(List<int> bytes) => UpdateManifest(
  versionCode: 4,
  versionName: '0.1.3',
  apkUri: Uri.parse('https://example.com/update.apk'),
  sha256: sha256.convert(bytes).toString(),
);

class _Client extends http.BaseClient {
  _Client(this.respond);
  final Future<http.StreamedResponse> Function(http.BaseRequest) respond;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests.add(request);
    return respond(request);
  }
}

class _Body {
  _Body() {
    controller = StreamController<List<int>>(
      onListen: listened.complete,
      onCancel: () {
        if (!cancelled.isCompleted) cancelled.complete();
      },
    );
  }

  late final StreamController<List<int>> controller;
  final listened = Completer<void>();
  final cancelled = Completer<void>();
  Stream<List<int>> get stream => controller.stream;

  Future<void> close() => controller.close();
}

// A byte list that exceeds the cap without allocating or writing 512 MiB.
class _OversizedChunk extends ListBase<int> {
  @override
  int get length => 512 * 1024 * 1024 + 1;
  @override
  set length(int value) => throw UnsupportedError('read only');
  @override
  int operator [](int index) => 0;
  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('read only');
}

void main() {
  late Directory cache;
  late List<http.Client> clients;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('lumen-update-download-');
    clients = [];
  });
  tearDown(() {
    for (final client in clients) {
      client.close();
    }
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  AppUpdateService service(http.Client client, {Duration idle = _idle}) {
    clients.add(client);
    return AppUpdateService(
      client: client,
      readVersion: () async => const AppVersion(buildCode: 3, name: '0.1.2'),
      cacheDirectory: () async => cache,
      downloadIdleTimeout: idle,
    );
  }

  void expectNoPackageFiles() {
    expect(cache.listSync().whereType<File>(), isEmpty);
  }

  test('a new updater reuses the same checksum-verified APK without another HTTP request', () async {
    final bytes = utf8.encode('previously downloaded and verified APK');
    final firstClient = _Client(
      (_) async => http.StreamedResponse(Stream.value(bytes), 200),
    );
    final path = await service(firstClient).downloadApk(_manifest(bytes));
    expect(firstClient.requests, hasLength(1));
    File('$path.part').writeAsStringSync('stale partial transfer');
    final reopenedClient = _Client(
      (_) async => throw StateError('must not download again'),
    );
    final progress = <(int, int?)>[];
    final reused = await service(reopenedClient).downloadApk(
      _manifest(bytes),
      onProgress: (received, total) => progress.add((received, total)),
    );
    expect(reused, path);
    expect(reopenedClient.requests, isEmpty);
    expect(File(path).readAsBytesSync(), bytes);
    expect(File('$path.part').existsSync(), isFalse);
    expect(progress, [(bytes.length, bytes.length)]);
  });

  test(
    'a corrupt or outdated same-version cache is re-downloaded and verified',
    () async {
      final bytes = utf8.encode('current server package');
      final path = '${cache.path}/lumen-focus-4.apk';
      File(path).writeAsStringSync('old or corrupt cached package');
      final client = _Client(
        (_) async => http.StreamedResponse(Stream.value(bytes), 200),
      );
      expect(await service(client).downloadApk(_manifest(bytes)), path);
      expect(client.requests, hasLength(1));
      expect(File(path).readAsBytesSync(), bytes);
    },
  );

  test('cancelling cache reuse never returns an APK or deletes the previously verified file', () async {
    final bytes = utf8.encode('verified cache');
    final path = '${cache.path}/lumen-focus-4.apk';
    File(path).writeAsBytesSync(bytes);
    final client = _Client(
      (_) async => throw StateError('no transfer expected'),
    );
    final cancellation = UpdateDownloadCancellation();
    await expectLater(
      service(client).downloadApk(
        _manifest(bytes),
        cancellation: cancellation,
        onProgress: (_, _) => cancellation.cancel(),
      ),
      _failsWith('update_cancelled'),
    );
    expect(client.requests, isEmpty);
    expect(File(path).readAsBytesSync(), bytes);
  });

  test('A5 headers without bytes time out, abort, and remove part', () async {
    final body = _Body();
    addTearDown(body.close);
    var aborted = false;
    final client = _Client((request) async {
      expect(request, isA<http.Abortable>());
      unawaited(
        (request as http.Abortable).abortTrigger!.then((_) {
          aborted = true;
        }),
      );
      return http.StreamedResponse(body.stream, 200);
    });
    final result = expectLater(
      service(client).downloadApk(_manifest([1])),
      _failsWith('update_timeout'),
    );
    await body.listened.future;
    await result;
    expect(body.cancelled.isCompleted, isTrue);
    expect(aborted, isTrue);
    expectNoPackageFiles();
  });

  test(
    'A5 a stall after progress times out and closes the partial file',
    () async {
      final body = _Body();
      addTearDown(body.close);
      final progressed = Completer<void>();
      final updater = service(
        _Client((_) async => http.StreamedResponse(body.stream, 200)),
      );
      final result = expectLater(
        updater.downloadApk(
          _manifest([1, 2]),
          onProgress: (_, _) {
            if (!progressed.isCompleted) progressed.complete();
          },
        ),
        _failsWith('update_timeout'),
      );
      await body.listened.future;
      body.controller.add([1]);
      await progressed.future;
      await result;
      expect(body.cancelled.isCompleted, isTrue);
      expectNoPackageFiles();
    },
  );

  test('empty chunks do not keep a stalled download alive', () async {
    final body = _Body();
    addTearDown(body.close);
    final updater = service(
      _Client((_) async => http.StreamedResponse(body.stream, 200)),
    );
    final result = expectLater(
      updater.downloadApk(_manifest([1])),
      _failsWith('update_timeout'),
    );
    await body.listened.future;
    final timer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      body.controller.add([]);
    });
    try {
      await result;
    } finally {
      timer.cancel();
    }
    expect(body.cancelled.isCompleted, isTrue);
    expectNoPackageFiles();
  });

  test(
    'continuous slow bytes outlive the idle window and still verify',
    () async {
      final bytes = utf8.encode('slow apk');
      const idle = Duration(milliseconds: 500);
      Stream<List<int>> slowBody() async* {
        for (final byte in bytes) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          yield [byte];
        }
      }

      final updater = service(
        _Client(
          (_) async => http.StreamedResponse(
            slowBody(),
            200,
            contentLength: bytes.length,
          ),
        ),
        idle: idle,
      );
      final received = <int>[];
      final elapsed = Stopwatch()..start();
      final path = await updater.downloadApk(
        _manifest(bytes),
        onProgress: (count, _) => received.add(count),
      );
      expect(elapsed.elapsed, greaterThan(idle));
      expect(File(path).readAsBytesSync(), bytes);
      expect(File('$path.part').existsSync(), isFalse);
      expect(received, List.generate(bytes.length, (i) => i + 1));
    },
  );

  test(
    'cancel after bytes closes subscription, removes part, and allows retry',
    () async {
      final bytes = utf8.encode('verified retry');
      final body = _Body();
      addTearDown(body.close);
      final progressed = Completer<void>();
      var requests = 0;
      final client = _Client((_) async {
        requests++;
        return http.StreamedResponse(
          requests == 1 ? body.stream : Stream.value(bytes),
          200,
          contentLength: bytes.length,
        );
      });
      final updater = service(client);
      final cancellation = UpdateDownloadCancellation();
      final result = expectLater(
        updater.downloadApk(
          _manifest(bytes),
          cancellation: cancellation,
          onProgress: (_, _) {
            if (!progressed.isCompleted) progressed.complete();
          },
        ),
        _failsWith('update_cancelled'),
      );
      await body.listened.future;
      body.controller.add(bytes.sublist(0, 2));
      await progressed.future;
      cancellation.cancel();
      cancellation.cancel();
      await result;
      expect(body.cancelled.isCompleted, isTrue);
      expectNoPackageFiles();

      final path = await updater.downloadApk(_manifest(bytes));
      expect(requests, 2);
      expect(File(path).readAsBytesSync(), bytes);
      expect(File('$path.part').existsSync(), isFalse);
    },
  );

  test(
    'cancel before headers completes promptly and disposes late response',
    () async {
      final headers = Completer<http.StreamedResponse>();
      final requested = Completer<void>();
      final body = _Body();
      addTearDown(body.close);
      final client = _Client((request) {
        requested.complete();
        return headers.future;
      });
      final updater = service(client);
      final cancellation = UpdateDownloadCancellation();
      final result = expectLater(
        updater.downloadApk(_manifest([1]), cancellation: cancellation),
        _failsWith('update_cancelled'),
      );
      await requested.future;
      cancellation.cancel();
      await result;
      expectNoPackageFiles();
      headers.complete(http.StreamedResponse(body.stream, 200));
      await body.cancelled.future.timeout(const Duration(seconds: 2));
    },
  );

  test('an already cancelled download never sends a request', () async {
    final client = _Client(
      (_) async => http.StreamedResponse(Stream.value([1]), 200),
    );
    final cancellation = UpdateDownloadCancellation()..cancel();
    await expectLater(
      service(client).downloadApk(_manifest([1]), cancellation: cancellation),
      _failsWith('update_cancelled'),
    );
    expect(client.requests, isEmpty);
    expectNoPackageFiles();
  });

  test(
    'network interruption removes part and the same service can retry',
    () async {
      final bytes = utf8.encode('retry network');
      final body = _Body();
      addTearDown(body.close);
      var attempts = 0;
      final updater = service(
        _Client((_) async {
          attempts++;
          return http.StreamedResponse(
            attempts == 1 ? body.stream : Stream.value(bytes),
            200,
          );
        }),
      );
      final result = expectLater(
        updater.downloadApk(_manifest(bytes)),
        _failsWith('update_network'),
      );
      await body.listened.future;
      body.controller.add([1]);
      body.controller.addError(const SocketException('connection lost'));
      await result;
      expect(body.cancelled.isCompleted, isTrue);
      expectNoPackageFiles();
      final path = await updater.downloadApk(_manifest(bytes));
      expect(File(path).readAsBytesSync(), bytes);
    },
  );

  for (final testCase in [
    (name: 'HTTP error', status: 503, length: null, error: 'update_http_503'),
    (
      name: 'oversized header',
      status: 200,
      length: 512 * 1024 * 1024 + 1,
      error: 'update_package_too_large',
    ),
  ]) {
    test(
      '${testCase.name} cancels unread response without a package',
      () async {
        final body = _Body();
        addTearDown(body.close);
        final updater = service(
          _Client(
            (_) async => http.StreamedResponse(
              body.stream,
              testCase.status,
              contentLength: testCase.length,
            ),
          ),
        );
        await expectLater(
          updater.downloadApk(_manifest([1])),
          _failsWith(testCase.error),
        );
        expect(body.cancelled.isCompleted, isTrue);
        expectNoPackageFiles();
      },
    );
  }

  test('stream size is checked even without a content length', () async {
    final body = _Body();
    addTearDown(body.close);
    final updater = service(
      _Client((_) async => http.StreamedResponse(body.stream, 200)),
    );
    final result = expectLater(
      updater.downloadApk(_manifest([1])),
      _failsWith('update_package_too_large'),
    );
    await body.listened.future;
    body.controller.add(_OversizedChunk());
    await result;
    expect(body.cancelled.isCompleted, isTrue);
    expectNoPackageFiles();
  });

  test(
    'truncated and corrupt packages never become installable files',
    () async {
      final bytes = utf8.encode('expected apk');
      for (final length in [bytes.length + 1, null]) {
        final updater = service(
          _Client(
            (_) async => http.StreamedResponse(
              Stream.value([1]),
              200,
              contentLength: length,
            ),
          ),
        );
        await expectLater(
          updater.downloadApk(_manifest(bytes)),
          _failsWith(length == null ? 'update_checksum' : 'update_network'),
        );
        expectNoPackageFiles();
      }
    },
  );

  for (final cancel in [false, true]) {
    test(
      'real HTTP stalled body ${cancel ? 'cancels' : 'times out'} and cleans cache',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final connection = server.listen((request) {
          request.response
            ..bufferOutput = false
            ..contentLength = 2
            ..add([1]);
          unawaited(request.response.done.catchError((Object _) {}));
          unawaited(request.response.flush().catchError((Object _) {}));
        });
        addTearDown(() async {
          await server.close(force: true);
          await connection.cancel();
        });
        final updater = service(http.Client());
        final manifest = UpdateManifest(
          versionCode: 4,
          versionName: '0.1.3',
          apkUri: Uri.parse('http://127.0.0.1:${server.port}/update.apk'),
          sha256: sha256.convert([1, 2]).toString(),
        );
        final cancellation = UpdateDownloadCancellation();
        final progressed = Completer<void>();
        final result = expectLater(
          updater.downloadApk(
            manifest,
            cancellation: cancellation,
            onProgress: (_, _) {
              if (!progressed.isCompleted) progressed.complete();
            },
          ),
          _failsWith(cancel ? 'update_cancelled' : 'update_timeout'),
        );
        await progressed.future.timeout(const Duration(seconds: 2));
        if (cancel) cancellation.cancel();
        await result;
        expectNoPackageFiles();
      },
    );
  }

  test('a file write error cancels a response that has not finished', () async {
    // An existing directory cannot be opened as the temporary package file.
    Directory('${cache.path}/lumen-focus-4.apk.part').createSync();
    final body = _Body();
    addTearDown(body.close);
    final updater = service(
      _Client((_) async => http.StreamedResponse(body.stream, 200)),
    );
    await expectLater(
      updater.downloadApk(_manifest([1])),
      throwsA(isA<FileSystemException>()),
    );
    expect(body.cancelled.isCompleted, isTrue);
    expectNoPackageFiles();
  });
}
