import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _backupDomains = <String>{
  'root',
  'file',
  'database',
  'sharedpref',
  'external',
  'device_root',
  'device_file',
  'device_database',
  'device_sharedpref',
};

String _source(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

Map<String, String> _attributes(String text) => {
  for (final match in RegExp(r'([\w:]+)\s*=\s*"([^"]*)"').allMatches(text))
    match.group(1)!: match.group(2)!,
};

void _expectAllDataExcluded(String content) {
  expect(RegExp(r'<include\b').hasMatch(content), isFalse);
  final exclusions = RegExp(r'<exclude\b([^>]*)/?>')
      .allMatches(content)
      .map((match) => _attributes(match.group(1)!))
      .toList();
  expect(exclusions.length, _backupDomains.length);
  expect(exclusions.map((entry) => entry['domain']).toSet(), _backupDomains);
  expect(exclusions.every((entry) => entry['path'] == '.'), isTrue);
}

Future<ProcessResult> _scriptGate(
  Directory fixture,
  List<String> arguments, {
  Map<String, String> overrides = const {},
}) => Process.run(
  'pwsh',
  [
    '-NoProfile',
    '-NonInteractive',
    '-File',
    File('tool/build_android.ps1').absolute.path,
    ...arguments,
    '-SigningProperties',
    '${fixture.path}/absent.properties',
    '-FlutterRoot',
    '${fixture.path}/missing-flutter',
    '-JdkRoot',
    Platform.environment['LUMEN_TEST_JDK_ROOT'] ?? r'D:\dev\jdk21',
  ],
  environment: {
    for (final key in [
      'LUMEN_RELEASE_STORE_FILE',
      'LUMEN_RELEASE_STORE_PASSWORD',
      'LUMEN_RELEASE_KEY_ALIAS',
      'LUMEN_RELEASE_KEY_PASSWORD',
      'LUMEN_RELEASE_SIGNING_PROPERTIES',
    ])
      key: '',
    // Deliberately inherit a stale opt-in; -Mode release must override it.
    'ORG_GRADLE_PROJECT_allowTestSigning': 'true',
    'JAVA_TOOL_OPTIONS': '', 'JDK_JAVA_OPTIONS': '', '_JAVA_OPTIONS': '',
    ...overrides,
  },
).timeout(const Duration(seconds: 30));

void main() {
  group('R6 Android backup policy', () {
    test(
      'application explicitly disables backup and references both policies',
      () {
        final manifest = _source('android/app/src/main/AndroidManifest.xml');
        final application = RegExp(r'<application\b([^>]*)>')
            .firstMatch(manifest)!;
        final attributes = _attributes(application.group(1)!);
        expect(attributes['android:allowBackup'], 'false');
        expect(attributes['android:fullBackupContent'], '@xml/backup_rules');
        expect(
          attributes['android:dataExtractionRules'],
          '@xml/data_extraction_rules',
        );
        final replacements = attributes['tools:replace']!.split(',').toSet();
        expect(
          replacements,
          containsAll([
            'android:allowBackup',
            'android:fullBackupContent',
            'android:dataExtractionRules',
          ]),
        );
      },
    );

    test('pre-Android-12 rules exclude every app-owned storage domain', () {
      final legacy = _source('android/app/src/main/res/xml/backup_rules.xml');
      expect(legacy, contains('<full-backup-content>'));
      _expectAllDataExcluded(legacy);
    });

    test(
      'Android 12+ independently excludes cloud and device transfer data',
      () {
        final rules = _source(
          'android/app/src/main/res/xml/data_extraction_rules.xml',
        );
        final cloud = RegExp(
          r'<cloud-backup\b([^>]*)>([\s\S]*?)</cloud-backup>',
        ).firstMatch(rules)!;
        expect(
          _attributes(cloud.group(1)!)['disableIfNoEncryptionCapabilities'],
          'true',
        );
        _expectAllDataExcluded(cloud.group(2)!);
        final transfer = RegExp(
          r'<device-transfer>([\s\S]*?)</device-transfer>',
        ).firstMatch(rules)!;
        _expectAllDataExcluded(transfer.group(1)!);
      },
    );

    test(
      'privacy copy acknowledges OS and OEM boundaries in both languages',
      () {
        final en =
            jsonDecode(_source('lib/l10n/app_en.arb')) as Map<String, dynamic>;
        final zh =
            jsonDecode(_source('lib/l10n/app_zh.arb')) as Map<String, dynamic>;
        final english = en['copy755ca9630a'] as String;
        final chinese = zh['copy755ca9630a'] as String;
        expect(english, contains('device manufacturer'));
        expect(english, contains('system settings'));
        expect(english, contains('iOS system backup'));
        expect(english, isNot(contains('only when you export or share')));
        expect(chinese, contains('设备厂商'));
        expect(chinese, contains('系统设置'));
        expect(chinese, contains('iOS 系统备份'));
        expect(chinese, isNot(contains('备份只有在')));
        expect(english, isNot(contains('INTERNET')));
        expect(chinese, isNot(contains('INTERNET')));
      },
    );
  });

  group('R7 release signing policy', () {
    test(
      'formal release has no debug fallback and gates resolved Gradle tasks',
      () {
        final gradle = _source('android/app/build.gradle.kts');
        final release = gradle.substring(gradle.indexOf('        release {'));
        expect(release, isNot(contains('getByName("debug")')));
        expect(release, contains('signingConfigs.getByName("optimizedTest")'));
        expect(release, contains('signingConfigs.findByName("production")'));
        expect(
          gradle,
          contains('Formal release mode cannot enable test signing'),
        );
        expect(
          gradle,
          contains('Explicit test mode requires allowTestSigning=true'),
        );
        expect(
          gradle,
          contains('val allowTestSigning = testSigningSetting == "true"'),
        );
        expect(
          gradle,
          contains(
            'if (requestsRelease && !allowTestSigning) requireProductionSigning()',
          ),
        );
        expect(gradle, contains('gradle.taskGraph.whenReady'));
        expect(
          gradle,
          contains(
            'if (releaseTasks.isNotEmpty() && !allowTestSigning) requireProductionSigning()',
          ),
        );
        expect(gradle, contains('AAB output requires production signing'));
      },
    );

    test(
      'production credentials are validated without creating an identity',
      () {
        final validator = _source(
          'android/signing/ValidateProductionSigning.java',
        );
        expect(
          validator,
          contains('KeyStore.getInstance(storePath.toFile(), storePassword)'),
        );
        expect(validator, contains('KeyStore.PrivateKeyEntry'));
        expect(validator, contains('certificate.checkValidity()'));
        expect(validator, contains('Android Debug'));
        expect(validator, contains('androiddebugkey'));
        expect(validator, isNot(contains('generateKeyPair')));
        expect(validator, isNot(contains('keytool')));
        expect(validator, isNot(contains('System.out.println(storeSecret')));
        expect(validator, isNot(contains('System.out.println(keySecret')));
      },
    );

    test(
      'script preserves owned ASCII mirror and excludes signing material',
      () {
        final script = _source('tool/build_android.ps1');
        expect(script, contains('.lumen-build-owner'));
        expect(
          script,
          contains(
            'Refusing to reuse a staging directory owned by another project',
          ),
        );
        expect(
          script,
          contains(
            'Refusing to synchronize an unowned non-empty staging directory',
          ),
        );
        expect(
          script,
          contains('The staging path must be an owned ASCII child directory'),
        );
        for (final sensitive in [
          'key.properties',
          '*.keystore',
          '*.jks',
          '*.p12',
          '*.pfx',
          '*.pem',
        ]) {
          expect(script, contains(sensitive));
        }
        expect(script, contains(r'$excludeFiles += $signingStorePath'));
        expect(script, contains("[ValidateSet('debug', 'test', 'release')]"));
        expect(script, contains("'app-' + \$Mode + '.' + \$extension"));
        expect(script, contains('explicitTestSigning'));
        expect(script, contains("'android-debug-test-key'"));
        expect(script, contains("'user-supplied-production'"));
        expect(script, isNot(contains(r'Write-Output $env:LUMEN_RELEASE_')));
      },
    );

    test('build distribution is explicit in merged-manifest inputs', () {
      final manifest = _source('android/app/src/main/AndroidManifest.xml');
      expect(
        manifest,
        contains('android:name="app.lumenfocus.build_distribution"'),
      );
      expect(manifest, contains(r'android:value="${buildDistribution}"'));
      final gradle = _source('android/app/build.gradle.kts');
      for (final distribution in ['debug', 'optimized-test', 'production']) {
        expect(gradle, contains('"$distribution"'));
      }
      // The version itself moves with every release; the policy is that the
      // pubspec pins one semantic version plus a build number.
      expect(
        RegExp(
          r'^version: \d+\.\d+\.\d+\+\d+$',
          multiLine: true,
        ).hasMatch(_source('pubspec.yaml')),
        isTrue,
      );
      expect(_source('pubspec.yaml'), contains('crypto: ^3.0.8'));
      expect(
        _source('pubspec.lock'),
        contains('  crypto:\n    dependency: "direct main"'),
      );
    });

    test('every environment mutation is scoped and no script exit bypasses cleanup', () {
      final script = _source('tool/build_android.ps1');
      final snapshotList = script.substring(
        script.indexOf(r'$modifiedEnvironmentNames'),
        script.indexOf(r'$environmentSnapshot'),
      );
      final assignments = RegExp(r'\$env:([A-Za-z0-9_]+)\s*=')
          .allMatches(script);
      for (final assignment in assignments) {
        expect(snapshotList, contains("'${assignment.group(1)}'"));
      }
      expect(
        RegExp(r'^\s*exit(?:\s|$)', multiLine: true).hasMatch(script),
        isFalse,
      );
      expect(
        script.indexOf('try {'),
        lessThan(script.indexOf(r'$env:LUMEN_BUILD_MODE =')),
      );
      expect(
        script,
        contains(
          "Remove-Item -LiteralPath ('Env:' + \$name) -ErrorAction SilentlyContinue",
        ),
      );
    });

    test('same-process invocation restores absent and original environment after failures', () async {
      final result = await Process.run('pwsh', [
        '-NoProfile',
        '-NonInteractive',
        '-File',
        File('test/platform/check_build_environment.ps1').absolute.path,
      ]).timeout(const Duration(seconds: 30));
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(
        result.stdout,
        contains('Same-process build environment checks: passed'),
      );
    }, skip: !Platform.isWindows);

    test(
      'formal release fails before Flutter or staging when keys are missing',
      () async {
        final fixture = await Directory.systemTemp.createTemp(
          'lumen-signing-missing-',
        );
        try {
          final result = await _scriptGate(fixture, ['-Mode', 'release']);
          final output = '${result.stdout}\n${result.stderr}';
          expect(result.exitCode, isNot(0));
          expect(output, contains('Formal release blocked'));
          expect(output, isNot(contains('Build dependency not found')));
          expect(output, isNot(contains('Build source mirrored')));
        } finally {
          await fixture.delete(recursive: true);
        }
      },
      skip: !Platform.isWindows,
    );

    test('test mode cannot create a test-signed AAB', () async {
      final fixture = await Directory.systemTemp.createTemp(
        'lumen-signing-aab-',
      );
      try {
        final result = await _scriptGate(fixture, [
          '-Mode',
          'test',
          '-Artifact',
          'aab',
        ]);
        expect(result.exitCode, isNot(0));
        expect(
          '${result.stdout}\n${result.stderr}',
          contains('AAB output requires formal release signing'),
        );
      } finally {
        await fixture.delete(recursive: true);
      }
    }, skip: !Platform.isWindows);

    test(
      'invalid supplied signing material fails without echoing password values',
      () async {
        final fixture = await Directory.systemTemp.createTemp(
          'lumen-signing-redaction-',
        );
        try {
          // Deliberately invalid bytes, not a generated keystore or identity.
          final invalidStore = await File('${fixture.path}/invalid.store')
              .writeAsBytes([0, 1, 2]);
          const storeSecret = 'DO_NOT_LOG_store_8af9';
          const keySecret = 'DO_NOT_LOG_key_3bc1';
          final result = await _scriptGate(
            fixture,
            ['-Mode', 'release'],
            overrides: {
              'LUMEN_RELEASE_STORE_FILE': invalidStore.path,
              'LUMEN_RELEASE_STORE_PASSWORD': storeSecret,
              'LUMEN_RELEASE_KEY_ALIAS': 'fixture-alias',
              'LUMEN_RELEASE_KEY_PASSWORD': keySecret,
            },
          );
          final output = '${result.stdout}\n${result.stderr}';
          expect(result.exitCode, isNot(0));
          expect(output, contains('Formal release blocked'));
          expect(output, isNot(contains(storeSecret)));
          expect(output, isNot(contains(keySecret)));
          expect(output, isNot(contains('Build source mirrored')));
        } finally {
          await fixture.delete(recursive: true);
        }
      },
      skip: !Platform.isWindows,
    );
  });
}
