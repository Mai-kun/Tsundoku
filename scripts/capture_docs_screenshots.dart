// scripts/capture_docs_screenshots.dart
//
// Captures all 31 full-page PNG screenshots of Tsundoku UI into docs/images/
// using a seeded Dev-DB (recreated via scripts/seed_dev_db.dart by default).

import 'dart:async';
import 'dart:io';

final String _rootDir = Directory(
  '${File(Platform.script.toFilePath()).parent.path}/..',
).absolute.path;

void printHelp() {
  stdout.writeln(
    '''Usage: dart run scripts/capture_docs_screenshots.dart [options]

Options:
  --data-dir <path>  Dev-DB directory (default: new temporary directory)
  --out-dir <path>   Output screenshot directory (default: docs/images)
  --port <port>      Backend port during capture (default: 5199)
  --skip-seed        Reuse existing <data-dir>/tracker.db if present
  -h, --help         Show this help message''',
  );
}

class _Opts {
  String? dataDir;
  String outDir = '$_rootDir/docs/images';
  int port = 5199;
  bool skipSeed = false;
  bool help = false;
}

_Opts parseArgs(List<String> argv) {
  final opts = _Opts();
  for (var i = 0; i < argv.length; i++) {
    final a = argv[i];
    if (a == '-h' || a == '--help') {
      opts.help = true;
    } else if (a == '--data-dir' && i + 1 < argv.length) {
      opts.dataDir = File(argv[++i]).absolute.path;
    } else if (a.startsWith('--data-dir=')) {
      opts.dataDir = File(a.substring('--data-dir='.length)).absolute.path;
    } else if (a == '--out-dir' && i + 1 < argv.length) {
      opts.outDir = File(argv[++i]).absolute.path;
    } else if (a.startsWith('--out-dir=')) {
      opts.outDir = File(a.substring('--out-dir='.length)).absolute.path;
    } else if (a == '--port' && i + 1 < argv.length) {
      opts.port = int.tryParse(argv[++i]) ?? opts.port;
    } else if (a.startsWith('--port=')) {
      opts.port = int.tryParse(a.substring('--port='.length)) ?? opts.port;
    } else if (a == '--skip-seed') {
      opts.skipSeed = true;
    }
  }
  return opts;
}

String resolveServerCommand() {
  final portableExe = '$_rootDir/dist/Tsundoku-Portable/Tsundoku.exe';
  final portableBin = '$_rootDir/dist/Tsundoku-Portable/Tsundoku';
  if (Platform.isWindows && File(portableExe).existsSync()) {
    return portableExe;
  }
  if (!Platform.isWindows && File(portableBin).existsSync()) {
    return portableBin;
  }
  return 'dotnet';
}

Future<void> runCommand(
  String cmd,
  List<String> args,
  String cwd, [
  Map<String, String>? extraEnv,
]) async {
  final proc = await Process.start(
    cmd,
    args,
    workingDirectory: cwd,
    environment: extraEnv == null
        ? null
        : {...Platform.environment, ...extraEnv},
    runInShell: Platform.isWindows && (cmd == 'flutter' || cmd == 'dart'),
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await proc.exitCode;
  if (code != 0) {
    throw StateError('$cmd ${args.join(' ')} exited with code $code');
  }
}

final HttpClient _http = HttpClient()
  ..connectionTimeout = const Duration(seconds: 5);

Future<void> waitForServer(String url, [int timeoutMs = 30000]) async {
  final sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < timeoutMs) {
    try {
      final req = await _http.getUrl(Uri.parse('$url/api/media'));
      final res = await req.close();
      await res.drain<void>();
      if (res.statusCode == 200) return;
    } catch (_) {
      // retry
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  throw StateError(
    'Backend did not become ready at $url within ${timeoutMs}ms',
  );
}

Future<void> forceStopServer(Process proc) async {
  if (Platform.isWindows) {
    // SIGTERM equivalent: the backend handles tree-kill the same way everywhere.
    await Process.run('taskkill', ['/PID', '${proc.pid}', '/T', '/F']);
  } else {
    proc.kill();
  }
  try {
    await proc.exitCode.timeout(const Duration(seconds: 4));
  } on TimeoutException {
    proc.kill(ProcessSignal.sigkill);
    await proc.exitCode.timeout(const Duration(seconds: 4));
  }
}

Future<void> main(List<String> argv) async {
  final opts = parseArgs(argv);
  if (opts.help) {
    printHelp();
    return;
  }

  final dataDir =
      opts.dataDir ??
      Directory.systemTemp.createTempSync('tsundoku-screenshots-').path;
  if (dataDir
      .split(RegExp(r'[/\\]'))
      .any((part) => part.toLowerCase() == 'databases')) {
    throw ArgumentError('Use a synthetic screenshot fixture directory');
  }
  final dbPath = '${dataDir}${Platform.pathSeparator}tracker.db';
  if (!opts.skipSeed || !File(dbPath).existsSync()) {
    stdout.writeln('==> Seeding Dev-DB in ${dataDir}...');
    await runCommand('dart', [
      'run',
      'scripts/seed_dev_db.dart',
      '--data-dir',
      dataDir,
      '--port',
      '${opts.port - 1}',
    ], _rootDir);
  }

  final srvCmd = resolveServerCommand();
  final baseUrl = 'http://127.0.0.1:${opts.port}';
  stdout.writeln('==> Starting Tsundoku backend on $baseUrl...');
  final isDotnetRun = srvCmd == 'dotnet';
  final srvProc = await Process.start(
    srvCmd,
    isDotnetRun
        ? [
            'run',
            '--project',
            '$_rootDir/MediaTracker.Server',
            '--',
            '--headless',
            '--host',
            '127.0.0.1',
            '--data-dir',
            dataDir,
            '--port',
            '${opts.port}',
          ]
        : [
            '--headless',
            '--host',
            '127.0.0.1',
            '--data-dir',
            dataDir,
            '--port',
            '${opts.port}',
          ],
    workingDirectory: _rootDir,
    environment: {
      'DOTNET_RUNNING_IN_CONTAINER': 'false',
      'ASPNETCORE_ENVIRONMENT': 'Production',
    },
    mode: ProcessStartMode.inheritStdio,
  );

  final staging = Directory.systemTemp.createTempSync(
    'tsundoku-screenshot-output-',
  );
  var exited = false;
  try {
    await waitForServer(baseUrl);
    stdout.writeln('==> Running Flutter screenshot runner -> ${opts.outDir}');
    await runCommand(
      'flutter',
      ['test', 'test/screenshots/docs_screenshots_test.dart'],
      '$_rootDir/tsundoku-flutter',
      {
        'TSUNDOKU_SCREENSHOT_BASE_URL': baseUrl,
        'TSUNDOKU_SCREENSHOT_OUT_DIR': staging.path,
      },
    );

    final pngs = staging
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.png'))
        .toList();
    final indexes = pngs
        .map(
          (file) => int.tryParse(file.uri.pathSegments.last.split('_').first),
        )
        .toSet();
    final expected = {for (var index = 1; index <= 31; index++) index};
    if (pngs.length != expected.length ||
        !indexes.containsAll(expected) ||
        pngs.any((file) => file.lengthSync() <= 8)) {
      throw StateError(
        'Expected 31 fresh documentation images, found ${pngs.length} in ${staging.path}',
      );
    }
    final request = await _http.postUrl(
      Uri.parse('$baseUrl/api/system/shutdown'),
    );
    final response = await request.close().timeout(const Duration(seconds: 5));
    await response.drain<void>();
    if (response.statusCode != 204)
      throw StateError('Shutdown returned HTTP ${response.statusCode}');
    final status = await srvProc.exitCode.timeout(const Duration(seconds: 20));
    exited = true;
    if (status != 0)
      throw StateError('Screenshot server exited with code $status');

    Directory(opts.outDir).createSync(recursive: true);
    for (final image in pngs) {
      image.copySync('${opts.outDir}/${image.uri.pathSegments.last}');
    }
    stdout.writeln(
      '==> Verified ${pngs.length} PNG screenshots in ${opts.outDir}',
    );
    staging.deleteSync(recursive: true);
  } catch (_) {
    stderr.writeln('Screenshot staging kept at ${staging.path}');
    rethrow;
  } finally {
    _http.close(force: true);
    if (!exited) await forceStopServer(srvProc);
    if (opts.dataDir == null) Directory(dataDir).deleteSync(recursive: true);
  }
}
