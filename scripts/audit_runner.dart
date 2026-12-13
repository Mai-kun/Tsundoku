import 'dart:convert';
import 'dart:io';

final root = File(Platform.script.toFilePath()).parent.parent.path;
final reports = '$root/reports';
final flutter = '$root/tsundoku-flutter';
final dart = Platform.resolvedExecutable;
final python = Platform.isWindows ? 'python' : 'python3';
const tests = 'MediaTracker.Tests/MediaTracker.Tests.csproj';

Future<void> auditPayload(
  String evidence,
  String server,
  Future<bool> Function(String, String, List<String>) script,
  void Function(String, String) skip,
) async {
  final output = '--reports-dir=$evidence';
  final payload = await script('api-payloads', 'measure_api_payloads', [
    '--server=$server',
    output,
  ]);
  final fixture = '$evidence/tracker.db';
  if (payload && File(fixture).existsSync()) {
    await script('sqlite-health', 'inspect_sqlite_health', [fixture, output]);
  } else {
    skip(
      'sqlite-health',
      'Payload check did not produce a verified fixture for this run',
    );
  }
}

Future<void> audit({required bool full, required bool gateOnly}) async {
  final run = Directory(reports)..createSync(recursive: true);
  final evidence = run.createTempSync('baseline-').path.replaceAll('\\', '/');
  final checks = <Map<String, Object?>>[];
  Future<bool> check(
    String name,
    String command,
    List<String> args, {
    String? cwd,
    bool testHost = false,
  }) async {
    final timer = Stopwatch()..start();
    final log = File('$evidence/$name.log');
    int? code;
    try {
      final result = await Process.run(
        command,
        args,
        workingDirectory: cwd ?? root,
        runInShell: Platform.isWindows && command == 'flutter',
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
        environment: {
          if (testHost)
            for (final entry in Platform.environment.entries)
              if (entry.key.toUpperCase() != 'ASPNETCORE_URLS')
                entry.key: entry.value,
          'HEADLESS': 'true',
          'TSUNDOKU_DART': dart,
        },
        includeParentEnvironment: !testHost,
      );
      code = result.exitCode;
      log.writeAsStringSync('${result.stdout}\n${result.stderr}');
    } on ProcessException catch (error) {
      log.writeAsStringSync(error.toString());
    }
    checks.add({
      'name': name,
      'command': [command, ...args],
      'exitCode': code,
      'status': code == 0 ? 'PASS' : 'FAIL',
      'elapsedSeconds': timer.elapsedMilliseconds / 1000,
      'log': log.uri.pathSegments.last,
    });
    stdout.writeln('${code == 0 ? 'PASS' : 'FAIL'} $name (${log.path})');
    return code == 0;
  }

  Future<bool> script(
    String name,
    String file, [
    List<String> args = const [],
  ]) => check(name, dart, ['run', 'scripts/$file.dart', ...args]);
  void skip(String name, String reason) {
    checks.add({'name': name, 'status': 'NOT RUN', 'reason': reason});
  }

  await check('dotnet-info', 'dotnet', ['--info']);
  await check('flutter-version', 'flutter', ['--version'], cwd: flutter);
  await check('flutter-restore', 'flutter', [
    'pub',
    'get',
    '--enforce-lockfile',
  ], cwd: flutter);
  final output = '--reports-dir=$evidence';
  final schemaHost = '$evidence/schema-host';
  String? jit;
  if (await check('release-build', 'dotnet', [
    'build',
    'MediaTracker.Server/MediaTracker.Server.csproj',
    '-c',
    'Release',
    '-p:PublishAot=false',
    '-o',
    schemaHost,
  ])) {
    jit = '$schemaHost/Tsundoku.dll';
    final exported = '$evidence/openapi.json';
    if (await script('openapi-export', 'export_openapi', [jit, exported])) {
      await script('openapi-freshness', 'check_openapi', [
        'docs/openapi.json',
        exported,
      ]);
    } else {
      skip('openapi-freshness', 'The schema export failed');
    }
  } else {
    skip('openapi-export', 'The JIT Release build failed');
    skip('openapi-freshness', 'The JIT Release build failed');
  }
  final backend = await check('backend-tests', 'dotnet', [
    'test',
    tests,
    '--settings',
    'MediaTracker.Tests/coverlet.runsettings',
    '--collect:XPlat Code Coverage',
    '--filter',
    'Category!=LiveExternal',
    '--logger',
    'trx',
    '--results-directory',
    '$evidence/coverage',
  ], testHost: true);
  if (backend || Directory('$evidence/coverage').existsSync()) {
    await script('backend-coverage', 'parse_backend_coverage', [
      '$evidence/coverage',
      output,
    ]);
  } else {
    skip('backend-coverage', 'Test collector produced no evidence');
  }
  await check('flutter-analyze', 'flutter', [
    'analyze',
    '--no-pub',
  ], cwd: flutter);
  // Flutter's test asset cache does not include the renderer in its cache key.
  // Rebuild this generated bundle before the software-rendered coverage run.
  final testAssets = File('$flutter/build/unit_test_assets/AssetManifest.bin');
  if (testAssets.existsSync()) testAssets.deleteSync();
  final frontend = await check('flutter-tests', python, [
    'scripts/run_flutter_tests.py',
    evidence,
    if (gateOnly) '--allow-known-goldens',
  ]);
  if (frontend || File('$evidence/lcov.info').existsSync()) {
    await script('frontend-coverage', 'parse_frontend_coverage', [
      '$evidence/lcov.info',
      output,
    ]);
  } else {
    skip('frontend-coverage', 'Flutter produced no LCOV evidence');
  }
  await check('architecture-guards', 'flutter', [
    'test',
    '--no-pub',
    '--no-enable-impeller',
    'test/architecture',
  ], cwd: flutter);
  await check('dart-format', dart, [
    'format',
    '--output=none',
    '--set-exit-if-changed',
    'scripts',
    'tsundoku-flutter/lib',
    'tsundoku-flutter/test',
    'tsundoku-flutter/tool',
  ]);
  await check('localization-guard', dart, [
    'tool/check_ui_localization.dart',
    '--all',
  ], cwd: flutter);
  await check('slang-freshness', dart, [
    'tool/generate_slang_localization_data.dart',
    '--check',
  ], cwd: flutter);
  await check('legacy-localization-freshness', dart, [
    'tool/generate_legacy_localization_data.dart',
    '--check',
  ], cwd: flutter);
  await check('dotnet-format', 'dotnet', ['format', '--verify-no-changes']);
  await check('script-analysis', dart, ['analyze', 'scripts']);
  await check('engineering-script-tests', python, [
    '-m',
    'unittest',
    'discover',
    '-s',
    'scripts',
    '-p',
    'test_*.py',
  ]);
  if (!gateOnly) {
    await check('backend-live-tests', 'dotnet', [
      'test',
      tests,
      '--no-build',
      '--filter',
      'Category=LiveExternal',
      '--logger',
      'trx',
      '--results-directory',
      '$evidence/live',
    ], testHost: true);
    await script('source-heuristics', 'inspect_code_smells', [output]);
    await script('animation-heuristics', 'audit_animations', [output]);
    await script('security', 'security_audit', [output]);
  } else {
    skip('live and advisory checks', 'Run audit for live and advisory checks');
  }

  if (full) {
    final bash = Platform.environment['TSUNDOKU_BASH'] ?? 'bash';
    final rid = Platform.isWindows ? 'win-x64' : 'linux-x64';
    final executable = Platform.isWindows ? 'Tsundoku.exe' : 'Tsundoku';
    String? nativeBinary;
    final dist = '$evidence/dist';
    if (await check('portable-package', bash, [
      './build.sh',
      '--dist-dir=$dist',
    ])) {
      nativeBinary = '$dist/Tsundoku-Portable/$executable';
      await script('artifact-smoke', 'smoke_test_artifact', [nativeBinary]);
    } else {
      skip('artifact-smoke', 'Portable package failed');
      // Packaging may fail before the server publish step is reached.
      if (await check('standalone-native-aot', 'dotnet', [
        'publish',
        'MediaTracker.Server',
        '-c',
        'Release',
        '-r',
        rid,
        '-o',
        '$evidence/native',
      ])) {
        nativeBinary = '$evidence/native/$executable';
      }
    }
    if (nativeBinary != null) {
      await check('native-storage-json', python, [
        'scripts/verify_native_storage.py',
        nativeBinary,
        '$evidence/native-storage-server.log',
      ]);
      await check('native-backup-recovery', python, [
        'scripts/verify_native_backup.py',
        nativeBinary,
        '$evidence/native-backup',
      ]);
    } else {
      skip('native-storage-json', 'NativeAOT artifact unavailable');
      skip('native-backup-recovery', 'NativeAOT artifact unavailable');
    }
    await script('benchmarks', 'run_benchmarks', [output]);
    final server = nativeBinary ?? jit;
    if (server == null) {
      for (final checkName in [
        'api-stress',
        'server-memory',
        'api-payloads',
        'sqlite-health',
      ]) {
        skip(checkName, 'No successful Release build in this run');
      }
    } else {
      await script('api-stress', 'stress_test', [
        '--count=500',
        '--server=$server',
        output,
      ]);
      await script('server-memory', 'measure_memory', [
        '--server=$server',
        output,
      ]);
      await auditPayload(evidence, server, script, skip);
    }
    if (jit == null) {
      skip('backend-profile', 'The JIT Release build failed');
    } else if (await check('dotnet-tools', 'dotnet', ['tool', 'restore'])) {
      await script('backend-profile', 'profile_backend', [
        '--server=$jit',
        output,
      ]);
    } else {
      skip('backend-profile', 'Diagnostic tools restore failed');
    }
  } else {
    skip(
      'package, smoke and performance',
      'Use --full in a clean, isolated checkout',
    );
  }
  final git = await Process.run('git', [
    'rev-parse',
    'HEAD',
  ], workingDirectory: root);
  final status = await Process.run('git', [
    'status',
    '--porcelain',
    '--untracked-files=no',
  ], workingDirectory: root);
  final record = {
    'trackedChangesPresent': status.exitCode == 0
        ? '${status.stdout}'.trim().isNotEmpty
        : null,
    'commit': git.exitCode == 0 ? '${git.stdout}'.trim() : null,
    'version': File('$root/VERSION').readAsStringSync().trim(),
    'platform': Platform.operatingSystemVersion,
    'dart': Platform.version,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'status': checks.any((step) => step['status'] == 'FAIL') ? 'FAIL' : 'PASS',
    'checks': checks,
  };
  final manifest = '$evidence/results.json';
  File(manifest)
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(record));
  await script('report', 'generate_audit_report', [manifest]);
  stdout.writeln('Evidence: $evidence');
  final failed = checks.any((step) => step['status'] == 'FAIL');
  record['status'] = failed ? 'FAIL' : 'PASS';
  record['exitCode'] = failed ? 1 : 0;
  File(manifest)
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(record));
  if (failed) exitCode = 1;
}

Future<void> main(List<String> args) async {
  if (args.length == 1 && args[0] == 'gate') {
    await audit(full: false, gateOnly: true);
  } else if (args.isEmpty || args.length == 1 && args[0] == 'audit') {
    await audit(full: false, gateOnly: false);
  } else if (args.length == 2 && args[0] == 'audit' && args[1] == '--full') {
    await audit(full: true, gateOnly: false);
  } else {
    stderr.writeln(
      'Usage: dart run scripts/audit_runner.dart [gate | audit [--full]]',
    );
    exitCode = 2;
  }
}
