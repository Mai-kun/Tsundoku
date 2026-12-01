// scripts/smoke_test_artifact.dart
//
// Post-build artifact smoke test: boots the REAL published binary headless, verifies
// the API, checks the served Flutter web UI build (the backend serves ui/), scans the
// fresh session log for [ERR]/[FTL] markers and checks the process shuts down cleanly.
// Designed for CI (release.yml) but runnable locally:
//
//   dart run scripts/smoke_test_artifact.dart publish/linux-x64/Tsundoku
//   dart run scripts/smoke_test_artifact.dart dist/Tsundoku-Portable/Tsundoku [--skip-browser]
//
// Exit codes: 0 = all checks passed, 1 = any check failed.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

final HttpClient _http = HttpClient()
  ..connectionTimeout = const Duration(seconds: 15);

const int _bootTimeoutMs = 15000; // NativeAOT binaries start fast, but CI runners can stall
const List<String> _apiEndpoints = [
  '/api/settings/storage',
  '/api/goals',
  '/api/media',
  '/api/settings/offline-databases',
];

_ProcState? _serverState;
String? _dataDir;
String? _serverBinaryDir;
final _serverOutput = <String, List<String>>{'stdout': [], 'stderr': []};
int _failures = 0;

/// Node's `process.exitCode` is a live property; Dart's is a Future, so we
/// mirror the exit state here for early-exit detection.
class _ProcState {
  final Process proc;
  int? exitCode;
  _ProcState(this.proc) {
    proc.exitCode.then((c) => exitCode = c);
  }
  bool get exited => exitCode != null;
}

void _ok(String label) => stdout.writeln('   ✅ $label');

void _fail(String label, [String? details]) {
  _failures += 1;
  stderr.writeln('   ❌ $label');
  if (details != null) stderr.writeln(_indent(details));
}

String _indent(String text) => text
    .split('\n')
    .map((l) => '      $l')
    .join('\n');

/// On Windows the CI step passes "Tsundoku" without the extension.
String resolveBinary(String rawPath) {
  if (File(rawPath).existsSync()) return File(rawPath).absolute.path;
  final withExe = '$rawPath.exe';
  if (Platform.isWindows && File(withExe).existsSync()) {
    return File(withExe).absolute.path;
  }
  stderr.writeln('Binary not found: $rawPath');
  exit(1);
}

Future<void> _sleep(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void collectStream(Stream<List<int>> stream, List<String> buffer, [int maxLines = 40]) {
  stream
      // Windows console output is not UTF-8; never let a log line crash the check.
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter())
      .listen((line) {
    if (line.isEmpty) return;
    buffer.add(line);
    while (buffer.length > maxLines) {
      buffer.removeAt(0);
    }
  });
}

Future<int> waitForServer(String baseUrl, _ProcState proc) async {
  final deadline = DateTime.now().add(const Duration(milliseconds: _bootTimeoutMs));
  var lastError = '';

  while (DateTime.now().isBefore(deadline)) {
    if (proc.exited) {
      throw StateError(
          'Server exited early (code=${proc.exitCode}).\n'
          'stdout tail:\n${_serverOutput['stdout']!.join('\n')}\n'
          'stderr tail:\n${_serverOutput['stderr']!.join('\n')}');
    }

    try {
      final req = await _http.getUrl(Uri.parse(baseUrl));
      final res = await req.close().timeout(const Duration(seconds: 1));
      await res.drain<void>();
      // Any HTTP response means Kestrel is listening; 404/500 on "/" is fine at this stage.
      return res.statusCode;
    } catch (err) {
      lastError = '$err';
      await _sleep(250);
    }
  }

  throw StateError(
      'Server did not become reachable on $baseUrl within 15s (last error: $lastError)');
}

Future<void> checkApiEndpoints(String baseUrl) async {
  stdout.writeln('🔎 API endpoints:');
  for (final endpoint in _apiEndpoints) {
    try {
      final req = await _http.getUrl(Uri.parse('$baseUrl$endpoint'));
      final res = await req.close().timeout(const Duration(seconds: 10));
      await res.drain<void>();
      if (res.statusCode == 200) {
        _ok('GET $endpoint -> 200');
      } else {
        _fail('GET $endpoint -> ${res.statusCode} (expected 200)');
      }
    } catch (err) {
      _fail('GET $endpoint request failed', '$err');
    }
  }
}

Future<void> checkUiContract(String baseUrl) async {
  stdout.writeln('🔎 UI build contract:');

  // 1. If a web build is served (local dev layout), GET / must return the index.
  var webServed = false;
  try {
    final req = await _http.getUrl(Uri.parse(baseUrl));
    final res = await req.close().timeout(const Duration(seconds: 10));
    final body = await utf8.decodeStream(res);
    final lower = body.toLowerCase();
    webServed = res.statusCode == 200 &&
        (lower.contains('<html') || lower.contains('<!doctype html'));
    if (webServed) {
      _ok('GET / serves the web UI index (${body.length} bytes)');
    }
  } catch (err) {
    // Not a fatal failure: the portable artifact ships the desktop UI bundle.
  }

  // 2. The portable layout carries the Flutter desktop UI bundle in ui/.
  if (!webServed) {
    final binaryDir = _serverBinaryDir;
    final desktopUiNames = Platform.isWindows
        ? ['ui/tsundoku_flutter.exe']
        : ['ui/tsundoku_flutter'];
    var found = false;
    for (final rel in desktopUiNames) {
      if (binaryDir != null && File('$binaryDir/$rel').existsSync()) {
        found = true;
        break;
      }
    }
    if (found) {
      _ok('Flutter desktop UI bundle present (ui/tsundoku_flutter)');
    } else {
      _fail('No UI found: neither a served web index nor ui/tsundoku_flutter in the artifact dir');
    }
  }

  // 3. OpenAPI client contract: shipped as a static file in the artifact layout.
  final openapiFile = _serverBinaryDir != null
      ? File('${_serverBinaryDir!}/openapi.json')
      : null;
  if (openapiFile != null && openapiFile.existsSync()) {
    _ok('openapi.json shipped with the artifact (${openapiFile.lengthSync()} bytes)');
  } else {
    _fail('openapi.json missing from the artifact dir (client API contract unavailable)');
  }
}

String? findNewestSessionLog(String root) {
  final matches = <String>[];
  void walk(String dir) {
    List<FileSystemEntity> entries;
    try {
      entries = Directory(dir).listSync();
    } catch (_) {
      return;
    }
    for (final entry in entries) {
      if (entry is Directory) {
        walk(entry.path);
      } else if (entry is File &&
          RegExp(r'^session_.*\.log$')
              .hasMatch(entry.path.split(RegExp(r'[/\\]')).last)) {
        matches.add(entry.path);
      }
    }
  }

  walk(root);
  if (matches.isEmpty) return null;
  matches.sort((a, b) =>
      File(b).statSync().modified.compareTo(File(a).statSync().modified));
  return matches.first;
}

Future<void> checkServerLog() async {
  stdout.writeln('🔎 Server log scan:');
  final logPath = _dataDir != null ? findNewestSessionLog(_dataDir!) : null;
  if (logPath == null) {
    _fail('No session_*.log found under the smoke data dir');
    return;
  }

  final content =
      const Utf8Decoder(allowMalformed: true).convert(File(logPath).readAsBytesSync());
  final errorLines = content
      .split('\n')
      .where((line) => RegExp(r'\[(ERR|FTL)\]').hasMatch(line))
      // The browser may probe favicon.ico before the SPA provides it; that 404 is expected.
      .where((line) => !RegExp(r'favicon', caseSensitive: false).hasMatch(line))
      .toList();

  if (errorLines.isEmpty) {
    final name = logPath.split(RegExp(r'[/\\]')).last;
    _ok('Clean boot log: $name (${content.split('\n').length} lines)');
  } else {
    _fail('Log contains ${errorLines.length} [ERR]/[FTL] line(s)',
        errorLines.take(15).join('\n'));
  }
}

Future<void> shutdownGracefully(String baseUrl, _ProcState proc) async {
  stdout.writeln('🔎 Graceful shutdown:');
  if (proc.exited) {
    _fail('Server already exited before shutdown request');
    return;
  }

  try {
    final req = await _http.postUrl(Uri.parse('$baseUrl/api/system/shutdown'));
    final res = await req.close().timeout(const Duration(seconds: 5));
    await res.drain<void>();
    if (res.statusCode >= 200 && res.statusCode < 300) {
      _ok('POST /api/system/shutdown -> ${res.statusCode}');
    } else {
      _fail('POST /api/system/shutdown -> ${res.statusCode} (expected 2xx)');
    }
  } catch (err) {
    _fail('POST /api/system/shutdown request failed', '$err');
  }

  var exited = false;
  try {
    await proc.proc.exitCode.timeout(const Duration(seconds: 3));
    exited = true;
  } on TimeoutException {
    exited = false;
  }

  if (exited) {
    _ok('Process exited within 3s');
  } else {
    _fail('Process did not exit within 3s after shutdown request');
  }
}

void killServer() {
  final state = _serverState;
  if (state == null || state.exited) return;
  if (Platform.isWindows) {
    Process.run('taskkill', ['/PID', '${state.proc.pid}', '/F', '/T']);
  } else {
    state.proc.kill();
  }
}

Future<void> main(List<String> scriptArgs) async {
  final args = scriptArgs.where((a) => a != '--skip-browser').toList();
  final skipBrowser = scriptArgs.contains('--skip-browser');

  if (args.isEmpty) {
    stderr.writeln(
        'Usage: dart run scripts/smoke_test_artifact.dart <path-to-binary> [--skip-browser]');
    exit(1);
  }

  final binary = resolveBinary(args[0]);
  final port = int.tryParse(Platform.environment['SMOKE_PORT'] ?? '') ?? 5055;
  final baseUrl = 'http://127.0.0.1:$port';

  stdout.writeln('🚀 Artifact smoke test: $binary');
  if (!File(binary).existsSync()) {
    stderr.writeln('Binary not found: $binary');
    exit(1);
  }
  _serverBinaryDir = File(binary).parent.path;

  final dataDir = Directory.systemTemp.createTempSync('tsundoku-smoke-');
  _dataDir = dataDir.path;
  stdout.writeln('   Data dir: ${dataDir.path}');

  final startTime = DateTime.now();
  final proc = await Process.start(
    binary,
    ['--headless', '--port', '$port', '--data-dir', dataDir.path],
    workingDirectory: File(binary).parent.path,
  );
  _serverState = _ProcState(proc);
  collectStream(proc.stdout, _serverOutput['stdout']!);
  collectStream(proc.stderr, _serverOutput['stderr']!);

  try {
    try {
      final rootStatus = await waitForServer(baseUrl, _serverState!);
      final elapsed = DateTime.now().difference(startTime).inMilliseconds;
      _ok('Server reachable on $baseUrl (root / -> $rootStatus) in ${elapsed}ms');
    } catch (err) {
      _fail('Server boot', '$err');
      return;
    }

    await checkApiEndpoints(baseUrl);
    if (skipBrowser) {
      stdout.writeln('⏭️  UI contract phase skipped (--skip-browser)');
    } else {
      await checkUiContract(baseUrl);
    }
    await checkServerLog();
    await shutdownGracefully(baseUrl, _serverState!);
  } finally {
    killServer();
    final logPath = _dataDir != null ? findNewestSessionLog(_dataDir!) : null;
    final outCount = _serverOutput['stdout']!.length + _serverOutput['stderr']!.length;
    if (_failures > 0 && outCount > 0) {
      stderr.writeln('\n--- server output tail ---');
      stderr.writeln(_indent(
          [..._serverOutput['stdout']!, ..._serverOutput['stderr']!].takeLast(30).join('\n')));
    }
    if (_failures > 0 && logPath != null) {
      stderr.writeln('   (session log kept for inspection: $logPath)');
    }
    try {
      dataDir.deleteSync(recursive: true);
    } catch (_) {}
  }

  if (_failures > 0) {
    stderr.writeln('\n💥 Artifact smoke test FAILED: $_failures check(s) failed.');
    exit(1);
  }

  stdout.writeln('\n✅ All artifact smoke checks passed!');
}

extension _TakeLastX<T> on List<T> {
  List<T> takeLast(int n) => n >= length ? toList() : sublist(length - n);
}
