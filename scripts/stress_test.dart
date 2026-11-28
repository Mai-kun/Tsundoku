/// Tsundoku API stress test — Dart port of the repository's stress-test script.
///
/// Load-tests the Tsundoku API server. Per library size (`--count`):
///
///   0. generates the shared procedural cover pool once (reports/stress/covers)
///      so cover generation is not repeated between counts;
///   1. seeds `reports/stress/data-<count>/tracker.db` via MediaTracker.Benchmarks;
///   2. starts the Tsundoku server (Release build, port 5055, Production env);
///   3. measures API latency percentiles (list cold/warm, search, advanced
///      stats, progress updates) with dart:io HttpClient (keep-alive per
///      connection, latency via Stopwatch);
///   4. measures the UI data path at API level: the page shell request plus
///      the API calls the manga view triggers (virtual-scroll pagination
///      batches down and up, cover image fetches). Browser-rendering metrics
///      (fps, frame time, DOM elements, JS heap) have no API equivalent and
///      are reported as null; the UX verdict is based on API latency;
///   5. records SQLite storage metrics (size, PRAGMA integrity_check);
///   6. writes `reports/stress/result-<count>.json` and prints a UX verdict.
///
/// Dependency-free: Dart SDK libraries only, no pubspec.yaml required.
///
/// Usage:
///   dart run scripts/stress_test.dart [-h | --help] [--count=<n> | --count <n>]
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'sqlite_ffi.dart';

// ---------------------------------------------------------------------------
// CLI / constants
// ---------------------------------------------------------------------------

const int _port = 5055;
final String _base = 'http://127.0.0.1:$_port';
const Duration _procTimeout = Duration(minutes: 10);

const String _usage = '''
Tsundoku API stress test.

Usage:
  dart run scripts/stress_test.dart [options]

Options:
  -h, --help        Show this help and exit.
  --count=<n>       Test a single library size, e.g. --count=25000.
  --count <n>       Same as --count=<n>.
                    Without --count the default sizes [25000, 100000] run in
                    sequence.

What it does per size:
  - generates the shared procedural cover pool once (reports/stress/covers);
  - seeds reports/stress/data-<count>/tracker.db via MediaTracker.Benchmarks;
  - starts the Tsundoku server (port 5055) and measures API latency
    percentiles (list cold/warm, search, advanced stats, progress updates),
    the UI data path at API level (page shell, manga scroll batches, covers)
    and SQLite storage metrics (size, integrity);
  - writes reports/stress/result-<count>.json and prints a UX verdict.

Note: browser-rendering metrics (fps, frame time, DOM elements, JS heap) are
not measured by this Dart port; the UX verdict is based on API latency only.

Exit codes: 0 = ok, 2 = invalid --count, 1 = fatal error.
''';

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

Future<void> _sleep(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

String _errText(Object err) =>
    err is ProcessException ? err.message : err.toString();

/// JS-style number serialization: integral doubles without a trailing ".0".
Object? _jsNum(num? v) {
  if (v == null) return null;
  if (v == v.truncateToDouble()) return v.toInt();
  return v;
}

double _round2(double v) => (v * 100).roundToDouble() / 100;

double _percentile(List<double> samples, int p) {
  if (samples.isEmpty) return 0;
  final sorted = [...samples]..sort((a, b) => a.compareTo(b));
  final rank = (p / 100) * (sorted.length - 1);
  final lo = rank.floor();
  final hi = rank.ceil();
  final frac = rank - lo;
  return sorted[lo] + (sorted[hi] - sorted[lo]) * frac;
}

double _median(List<double> samples) => _percentile(samples, 50);

// ---------------------------------------------------------------------------
// Path helpers (paths are joined with "/" — valid on every platform)
// ---------------------------------------------------------------------------

String _dirname(String p) {
  final i = p.lastIndexOf('/');
  return i <= 0 ? p : p.substring(0, i);
}

String _relative(String from, String to) {
  final fs = from.split('/');
  final ts = to.split('/');
  var i = 0;
  while (i < fs.length && i < ts.length && fs[i] == ts[i]) {
    i++;
  }
  final out = <String>[];
  for (var j = i; j < fs.length; j++) {
    if (fs[j].isNotEmpty) out.add('..');
  }
  for (var j = i; j < ts.length; j++) {
    out.add(ts[j]);
  }
  return out.isEmpty ? '.' : out.join(Platform.pathSeparator);
}

void _rmSync(String path) {
  final t = FileSystemEntity.typeSync(path, followLinks: false);
  if (t == FileSystemEntityType.directory) {
    Directory(path).deleteSync(recursive: true);
  } else if (t != FileSystemEntityType.notFound) {
    File(path).deleteSync();
  }
}

void _copyDirSync(String src, String dst) {
  Directory(dst).createSync(recursive: true);
  for (final entity
      in Directory(src).listSync(recursive: true, followLinks: true)) {
    if (entity is File) {
      final rel = entity.path.substring(src.length);
      final target = '$dst$rel';
      Directory(_dirname(target)).createSync(recursive: true);
      entity.copySync(target);
    }
  }
}

// ---------------------------------------------------------------------------
// Process helpers
// ---------------------------------------------------------------------------

/// Run a child process with captured output; throws on non-zero exit or timeout.
Future<void> _runChecked(
  String executable,
  List<String> args, {
  required Duration timeout,
}) async {
  final proc = await Process.start(executable, args, runInShell: false);
  // Output is captured but not echoed (stdio: 'pipe' in the original).
  proc.stdout.listen((_) {}, onError: (_) {}, cancelOnError: false);
  proc.stderr.listen((_) {}, onError: (_) {}, cancelOnError: false);
  final code = await proc.exitCode.timeout(timeout, onTimeout: () {
    proc.kill();
    return -999;
  });
  if (code != 0) {
    throw Exception('$executable ${args.first} failed with exit code $code');
  }
}

/// RSS (MB) of a process: /proc/<pid>/status on POSIX, WorkingSet64 on Windows.
Future<double?> _serverRssMb(int pid) async {
  try {
    if (Platform.isWindows) {
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-Command', '(Get-Process -Id $pid).WorkingSet64'],
        stdoutEncoding: utf8,
      );
      final bytes = double.tryParse(res.stdout.toString().trim());
      return bytes != null && bytes > 0 ? _round2(bytes / 1048576) : null;
    }
    final status = File('/proc/$pid/status').readAsStringSync();
    final m = RegExp(r'VmRSS:\s+(\d+)').firstMatch(status);
    if (m != null) return _round2(double.parse(m.group(1)!) / 1024);
  } catch (_) {}
  return null;
}

/// Stop the server: tree-kill on Windows, SIGTERM on POSIX, then wait for the
/// exit code (SIGKILL fallback if the grace period lapses).
Future<void> _stopServer(Process proc) async {
  try {
    if (Platform.isWindows) {
      await Process.run('taskkill', ['/PID', proc.pid.toString(), '/T', '/F']);
    } else {
      proc.kill();
    }
    try {
      await proc.exitCode.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      proc.kill();
    }
  } catch (_) {}
}

// ---------------------------------------------------------------------------
// HTTP helpers (one shared dart:io HttpClient; keep-alive is automatic)
// ---------------------------------------------------------------------------

class _Http {
  final HttpClient _client = HttpClient();

  /// Timed request: consumes the body fully; failures are recorded as status 0.
  Future<({int status, double ms})> timedFetch(
    String url, {
    String method = 'GET',
    Map<String, String>? headers,
    Object? body,
  }) async {
    final sw = Stopwatch()..start();
    var status = 0;
    try {
      final req = await _client.openUrl(method, Uri.parse(url));
      headers?.forEach((k, v) => req.headers.set(k, v));
      if (body != null) req.add(utf8.encode(body as String));
      final res = await req.close();
      status = res.statusCode;
      await res.drain<void>();
    } catch (_) {
      // request-level failure recorded as status 0
    }
    sw.stop();
    return (status: status, ms: sw.elapsedMicroseconds / 1000.0);
  }

  /// Untimed request returning the body; errors propagate to the caller.
  Future<String> fetchBody(String url) async {
    final req = await _client.openUrl('GET', Uri.parse(url));
    final res = await req.close();
    return utf8.decodeStream(res);
  }

  /// Status of a GET request (absolute URL, or a server-relative path).
  Future<int> statusOf(String url) async {
    try {
      final uri = url.startsWith('http://') || url.startsWith('https://')
          ? Uri.parse(url)
          : Uri.parse('$_base$url');
      final req = await _client.openUrl('GET', uri);
      final res = await req.close();
      await res.drain<void>();
      return res.statusCode;
    } catch (_) {
      return 0;
    }
  }

  void close() {
    _client.close(force: true);
  }
}

// Wait for server readiness. There is no /health route on this build: GET
// /api/media answering with any status below 500 means the server is up
// (timedFetch failures surface as status 0 and keep the loop retrying).
Future<bool> _waitForHealth(_Http http, {int retries = 60}) async {
  for (var i = 0; i < retries; i++) {
    final r = await http.timedFetch('$_base/api/media?limit=1');
    if (r.status >= 200 && r.status < 500) return true;
    await _sleep(1000);
  }
  return false;
}

// ---------------------------------------------------------------------------
// 0. Generate the shared procedural cover pool once (one-time, ~2000 images).
//    Every count reuses it via link so cover generation is not repeated.
// ---------------------------------------------------------------------------

int _poolCoverCount(String dir) {
  try {
    return Directory(dir)
        .listSync(followLinks: true)
        .where((e) => e.path.endsWith('.webp'))
        .length;
  } catch (_) {
    return 0;
  }
}

Future<void> _ensureCoverPool(String reportsDir, String benchProject) async {
  final sharedCovers = '$reportsDir/covers';
  var poolComplete = false;
  try {
    poolComplete = Directory(sharedCovers)
        .listSync(followLinks: true)
        .any((e) => e.path.endsWith('.webp'));
  } catch (_) {
    poolComplete = false;
  }
  if (poolComplete) return;

  print('\n🎨 Generating shared cover pool (one-time, 2000 images)...');
  final throwawayDb = '$reportsDir/tracker.pool.db';
  try {
    await _runChecked('dotnet', [
      'run', '-c', 'Release', '--project', benchProject, '--',
      '--seed-db', '1', throwawayDb, '--covers-pool', '2000',
    ], timeout: _procTimeout);
  } catch (err) {
    stderr.writeln('   ❌ cover pool generation failed: ${_errText(err)}');
  }
  for (final f in [throwawayDb, '$throwawayDb-wal', '$throwawayDb-shm']) {
    try {
      File(f).deleteSync();
    } catch (_) {}
  }
  print('   pool ready: ${_poolCoverCount(sharedCovers)} covers');
}

// Reuse the shared cover pool. The seeder writes to <dataDir>/covers/ (matching
// the requirement), while the server's AppPaths resolves CoversDirectory to
// <dataDir>/data/covers/ in production mode. Both are linked to the same shared
// pool, replacing any empty directory the server or a previous run created.
// Windows fallback chain: symlink -> directory junction (no elevation needed)
// -> plain copy.
Future<void> _linkCoverTargets(String dataDir, String sharedCovers) async {
  for (final rel in const ['covers', 'data/covers']) {
    final target = '$dataDir/$rel';
    Directory(_dirname(target)).createSync(recursive: true);

    // Usable = resolves to a real directory (dart:io Link on Windows creates a
    // FILE symlink that .NET refuses to treat as a directory, so a link alone
    // is not enough — it must pass Directory.existsSync).
    if (Directory(target).existsSync()) continue;
    _rmSync(target);

    var linked = false;
    if (Platform.isWindows) {
      // Directory junction: no elevation needed, always a directory link.
      try {
        final res = await Process.run('cmd', [
          '/c', 'mklink', '/J',
          target.replaceAll('/', r'\'),
          sharedCovers.replaceAll('/', r'\'),
        ], stdoutEncoding: utf8, stderrEncoding: utf8);
        linked = res.exitCode == 0 && Directory(target).existsSync();
      } catch (_) {}
    }
    if (!linked) {
      try {
        Link(target).createSync(_relative(_dirname(target), sharedCovers));
        linked = Directory(target).existsSync();
      } catch (_) {}
    }
    if (!linked) {
      try {
        _copyDirSync(sharedCovers, target);
        print('   ⚠ link unavailable, copied cover pool to $rel/');
      } catch (_) {}
    }
  }
}

// ---------------------------------------------------------------------------
// b. Start Tsundoku server (Production env -> tracker.db, not tracker.dev.db)
// ---------------------------------------------------------------------------

String _resolveServerBin(String bin) {
  if (Platform.isWindows && !File(bin).existsSync()) {
    final exe = '$bin.exe';
    if (File(exe).existsSync()) return exe;
  }
  return bin;
}

Future<Process?> _startServer(
  _Http http,
  String serverBin,
  String dataDir,
  List<String> logs,
) async {
  Process proc;
  try {
    proc = await Process.start(
      serverBin,
      ['--headless', '--port', '$_port', '--data-dir', dataDir],
      environment: {
        ...Platform.environment,
        'ASPNETCORE_ENVIRONMENT': 'Production',
      },
      mode: ProcessStartMode.normal,
    );
  } catch (err) {
    stderr.writeln('   ❌ failed to start server: ${_errText(err)}');
    return null;
  }
  // Drain the pipes immediately so the child never blocks on a full stdout
  // buffer (chunks are kept for the failure log tail).
  proc.stdout.transform(utf8.decoder).listen(logs.add, onError: (_) {});
  proc.stderr.transform(utf8.decoder).listen(logs.add, onError: (_) {});
  try {
    proc.stdin.close();
  } catch (_) {}

  final ready = await _waitForHealth(http);
  if (!ready) {
    stderr.writeln('   ❌ server did not become healthy');
    var logText = logs.join();
    if (logText.length > 1500) logText = logText.substring(logText.length - 1500);
    stderr.writeln(logText);
    await _stopServer(proc);
    return null;
  }
  print('   server ready (pid ${proc.pid})');
  return proc;
}

// ---------------------------------------------------------------------------
// c. Part 1: API & database stress
// ---------------------------------------------------------------------------

Set<String> _collectCoverUrls(String body) {
  final urls = <String>{};
  try {
    final decoded = jsonDecode(body);
    if (decoded is List) {
      for (final item in decoded) {
        if (item is Map) {
          final u = item['coverUrl'];
          if (u is String && u.isNotEmpty) urls.add(u);
        }
      }
    }
  } catch (_) {}
  return urls;
}

Future<void> _measureApi(
  _Http http,
  Map<String, Object?> result,
  int serverPid,
) async {
  print('   Part 1: API measurements...');

  // Warm up.
  await http.timedFetch('$_base/api/media?limit=1');
  await http.timedFetch('$_base/api/media/stats/advanced');

  // Cold: 10 requests spaced apart.
  final cold = <double>[];
  for (var i = 0; i < 10; i++) {
    cold.add((await http
            .timedFetch('$_base/api/media?limit=50&sortBy=createdAt&sortOrder=desc'))
        .ms);
    await _sleep(400);
  }

  // Verify server-side pagination returns ~50 items (not the full 500k set).
  final verifyBody =
      await http.fetchBody('$_base/api/media?limit=50&sortBy=createdAt&sortOrder=desc');
  final decodedVerify = jsonDecode(verifyBody);
  final verifyCount = decodedVerify is List ? decodedVerify.length : null;
  print('      pagination verify: ${verifyCount ?? 'undefined'} items (expected ~50)');

  // Warm: 50 back-to-back requests.
  final warm = <double>[];
  for (var i = 0; i < 50; i++) {
    warm.add((await http
            .timedFetch('$_base/api/media?limit=50&sortBy=createdAt&sortOrder=desc'))
        .ms);
  }

  // Search over the full set.
  final search = <double>[];
  for (var i = 0; i < 30; i++) {
    search.add(
        (await http.timedFetch('$_base/api/media?search=Chronicles&limit=50')).ms);
  }

  // Advanced stats (cold-ish; cache may warm it, so measure twice and take p95
  // of both).
  final stats = <double>[];
  for (var i = 0; i < 10; i++) {
    stats.add((await http.timedFetch('$_base/api/media/stats/advanced')).ms);
  }

  // Grab one item id for the progress-update measurement (API returns a JSON
  // array).
  final listBody = await http.fetchBody('$_base/api/media?limit=1');
  final listJson = jsonDecode(listBody);
  Object? testId;
  if (listJson is List && listJson.isNotEmpty) {
    final first = listJson[0];
    if (first is Map) testId = first['id'];
  } else if (listJson is Map) {
    final items = listJson['items'];
    if (items is List && items.isNotEmpty && items[0] is Map) {
      testId = (items[0] as Map)['id'];
    }
  }

  final progress = <double>[];
  if (testId != null && testId != 0 && '${testId}'.isNotEmpty) {
    for (var i = 0; i < 20; i++) {
      final r = await http.timedFetch(
        '$_base/api/media/$testId/progress',
        method: 'PUT',
        headers: const {'content-type': 'application/json'},
        body: json.encode({'currentProgress': (i % 50) + 1}),
      );
      progress.add(r.ms);
    }
  }

  // Server RSS snapshot (mid-test).
  final rssMb = await _serverRssMb(serverPid);

  final coldP50 = _median(cold);
  final coldP95 = _percentile(cold, 95);
  final warmP50 = _median(warm);
  final warmP95 = _percentile(warm, 95);
  final searchP50 = _median(search);
  final searchP95 = _percentile(search, 95);
  final statsP50 = _median(stats);
  final statsP95 = _percentile(stats, 95);

  result['apiListColdP50'] = coldP50;
  result['apiListColdP95'] = coldP95;
  result['apiListWarmP50'] = warmP50;
  result['apiListWarmP95'] = warmP95;
  result['apiSearchP50'] = searchP50;
  result['apiSearchP95'] = searchP95;
  result['apiStatsP50'] = statsP50;
  result['apiStatsP95'] = statsP95;
  result['apiProgressP50'] = progress.isEmpty ? null : _median(progress);
  result['apiProgressP95'] = progress.isEmpty ? null : _percentile(progress, 95);
  result['serverRssMb'] = rssMb;

  print(
    '      list warm p95=${warmP95.toStringAsFixed(0)}ms '
    'search p95=${searchP95.toStringAsFixed(0)}ms '
    'stats p95=${statsP95.toStringAsFixed(0)}ms '
    'rss=${_jsNum(rssMb)}MB',
  );
}

// ---------------------------------------------------------------------------
// d. Part 2: UI data path at API level (page shell + the API calls the manga
//    view triggers: virtual-scroll pagination batches and cover fetches).
//    Browser-rendering metrics have no API equivalent and stay null.
// ---------------------------------------------------------------------------

Future<void> _measureUiDataPath(
  _Http http,
  Map<String, Object?> result,
) async {
  print('   Part 2: UI data-loading measurements (API-level)...');

  // The page shell the browser would navigate to (?view=manga).
  final page = await http.timedFetch('$_base/?view=manga');

  // The data requests the manga view issues: an initial batch, then virtual
  // scroll pagination windows — down 20 steps and back up 20 steps, ~100 ms
  // apart (mirroring the smooth 10000 px scroll of the original run).
  final firstBody = await http
      .fetchBody('$_base/api/media?type=manga&limit=50&sortBy=createdAt&sortOrder=desc');
  final coverUrls = _collectCoverUrls(firstBody);

  final scrollMs = <double>[];
  for (var i = 1; i <= 20; i++) {
    final r = await http.timedFetch(
      '$_base/api/media?type=manga&limit=50&offset=${50 * i}&sortBy=createdAt&sortOrder=desc',
    );
    scrollMs.add(r.ms);
    await _sleep(100);
  }
  for (var i = 19; i >= 0; i--) {
    final r = await http.timedFetch(
      '$_base/api/media?type=manga&limit=50&offset=${50 * i}&sortBy=createdAt&sortOrder=desc',
    );
    scrollMs.add(r.ms);
    await _sleep(100);
  }

  // Cover image fetches (the grid renders cover <img> elements): HTTP-level
  // success/failure stands in for image load/decode tracking.
  var uniqueImagesLoaded = 0;
  var imageDecodeErrors = 0;
  if (coverUrls.isNotEmpty) {
    final statuses = await Future.wait(coverUrls.map(http.statusOf));
    uniqueImagesLoaded = statuses.where((s) => s == 200).length;
    imageDecodeErrors = statuses.where((s) => s != 200).length;
  }

  result['avgScrollFps'] = null;
  result['frameTimeP95Ms'] = null;
  result['droppedFrames144Count'] = null;
  result['droppedFrames60Count'] = null;
  result['minFps1PercentLow'] = null;
  result['jankFrameCount'] = null;
  result['domNodesAlive'] = null;
  result['layoutTimeMs'] = null;
  result['recalcStyleTimeMs'] = null;
  result['jsExecutionTimeMs'] = null;
  result['longTasksCount'] = null;
  result['maxLongTaskMs'] = null;
  result['browserJsHeapUsedMb'] = null;
  result['browserJsHeapTotalMb'] = null;
  result['browserHeapDeltaMb'] = null;
  result['uniqueImagesLoaded'] = uniqueImagesLoaded;
  result['imageDecodeErrors'] = imageDecodeErrors;
  result['uiPageLoadMs'] = page.ms;
  result['uiScrollBatches'] = scrollMs.length;
  result['uiScrollBatchP50Ms'] = scrollMs.isEmpty ? null : _median(scrollMs);
  result['uiScrollBatchP95Ms'] =
      scrollMs.isEmpty ? null : _percentile(scrollMs, 95);

  print(
    '      page=${page.ms.toStringAsFixed(0)}ms '
    'scroll batches=${scrollMs.length} '
    'p95=${scrollMs.isEmpty ? '-' : _percentile(scrollMs, 95).toStringAsFixed(0)}ms '
    'covers=$uniqueImagesLoaded coverErr=$imageDecodeErrors',
  );
  print(
    '      note: browser-rendering metrics (fps/frame time/DOM/heap) are not '
    'measured; UX verdict uses API latency',
  );
}

// ---------------------------------------------------------------------------
// Executive UX verdict (API-only: browser-rendering metrics are null here)
// ---------------------------------------------------------------------------

String _uxVerdict(Object? apiListWarmP95) {
  if (apiListWarmP95 is! num) return '🔴 DEGRADED UX (no API measurements)';
  final apiP95 = apiListWarmP95.toDouble();
  // Tier thresholds follow the original verdict matrix (fps/DOM conditions are
  // unavailable, so only the API latency tiers remain).
  if (apiP95 < 100) return '🟢 EXCELLENT UX';
  if (apiP95 < 300) return '🟡 ACCEPTABLE UX';
  final reason = <String>[];
  if (apiP95 > 500) reason.add('api p95 ${apiP95.toStringAsFixed(0)}ms > 500ms');
  return '🔴 DEGRADED UX${reason.isEmpty ? '' : ' (${reason.join(', ')})'}';
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

String _repoRoot() {
  try {
    final scriptPath = File(Platform.script.toFilePath()).parent.parent.path;
    if (Directory('$scriptPath/MediaTracker.Server').existsSync()) {
      return scriptPath.replaceAll(r'\', '/');
    }
  } catch (_) {}
  return Directory.current.path.replaceAll(r'\', '/');
}

num _numParse(String s) => num.tryParse(s) ?? double.nan;

Future<void> main(List<String> args) async {
  if (args.contains('-h') || args.contains('--help')) {
    print(_usage);
    return;
  }

  // Paths.
  final root = _repoRoot();
  final reportsDir = '$root/reports/stress';
  final benchProject = '$root/MediaTracker.Benchmarks';
  final serverBin =
      _resolveServerBin('$root/MediaTracker.Server/bin/Release/net10.0/Tsundoku');
  Directory(reportsDir).createSync(recursive: true);

  // CLI: --count <n> (default: [25000, 100000]).
  List<num> counts;
  final countsEq = args.where((a) => a.startsWith('--count=')).toList();
  if (countsEq.isNotEmpty) {
    counts = [_numParse(countsEq.first.split('=')[1])];
  } else if (args.contains('--count')) {
    final i = args.indexOf('--count');
    counts = [i + 1 < args.length ? _numParse(args[i + 1]) : double.nan];
  } else {
    counts = const [25000, 100000];
  }
  if (counts.any((c) => !c.isFinite || c <= 0)) {
    stderr.writeln('Invalid --count value. Must be a positive integer.');
    exit(2);
  }

  final http = _Http();
  try {
    // -----------------------------------------------------------------------
    // 0. Shared procedural cover pool (one-time).
    // -----------------------------------------------------------------------
    await _ensureCoverPool(reportsDir, benchProject);

    // -----------------------------------------------------------------------
    // Per-count run
    // -----------------------------------------------------------------------
    for (final count in counts) {
      print('\n🧪 Stress test: $count items');
      final dataDir = '$reportsDir/data-$count';
      Directory(dataDir).createSync(recursive: true);
      final dbPath = '$dataDir/tracker.db';

      await _linkCoverTargets(dataDir, '$reportsDir/covers');

      // ---------------------------------------------------------------------
      // a. Seed database
      // ---------------------------------------------------------------------
      final seedSw = Stopwatch()..start();
      await _runChecked('dotnet', [
        'run', '-c', 'Release', '--project', benchProject, '--',
        '--seed-db', '$count', dbPath, '--covers-pool', '2000',
      ], timeout: _procTimeout);
      seedSw.stop();
      final seedMs = seedSw.elapsedMicroseconds / 1000.0;
      print('   seeded $count items in ${seedMs.toStringAsFixed(0)} ms');

      // ---------------------------------------------------------------------
      // b. Start Tsundoku server
      // ---------------------------------------------------------------------
      final logs = <String>[];
      final serverProc = await _startServer(http, serverBin, dataDir, logs);
      if (serverProc == null) continue;

      final result = <String, Object?>{
        'count': count,
        'seedMs': seedMs,
        'port': _port,
        'dataDir': dataDir,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      };

      // ---------------------------------------------------------------------
      // c. Part 1: API & database stress
      // d. Part 2: UI data path at API level
      // ---------------------------------------------------------------------
      try {
        await _measureApi(http, result, serverProc.pid);
        await _measureUiDataPath(http, result);
      } catch (err) {
        stderr.writeln('   ❌ Part 2 failed: ${_errText(err)}');
        // Leave metrics unset/null if not measured.
      }

      // ---------------------------------------------------------------------
      // e. Part 3: SQLite storage metrics
      // ---------------------------------------------------------------------
      try {
        final sizeBytes = File(dbPath).lengthSync();
        result['databaseSizeMb'] = _jsNum(_round2(sizeBytes / 1048576));
        // Native sqlite via the project's e_sqlite3.dll (no sqlite3 CLI needed).
        final db = SqliteDb.open(dbPath, readOnly: true);
        final rows = db.query('PRAGMA integrity_check;');
        db.close();
        final integrity =
            rows.isEmpty ? '' : (rows.first.values.first ?? '').toString();
        result['integrityCheck'] = integrity.toLowerCase() == 'ok';
        print(
          '   Part 3: db=${result['databaseSizeMb']}MB '
          'integrity=${result['integrityCheck']}',
        );
      } catch (err) {
        result['databaseSizeMb'] = null;
        result['integrityCheck'] = null;
        stderr.writeln('   ❌ Part 3 failed: ${_errText(err)}');
      }

      // ---------------------------------------------------------------------
      // f. Stop server
      // ---------------------------------------------------------------------
      await _stopServer(serverProc);

      // ---------------------------------------------------------------------
      // Executive UX verdict
      // ---------------------------------------------------------------------
      result['uxMetricsNote'] =
          'UI metrics are measured at API level: page shell, virtual-scroll '
          'pagination batches and cover fetches (HTTP status). '
          'Browser-rendering metrics (fps, frame time, DOM elements, JS heap) '
          'have no API equivalent and stay null; uxVerdict is based on API '
          'latency only.';
      result['uxVerdict'] = _uxVerdict(result['apiListWarmP95']);

      final outPath = '$reportsDir/result-$count.json';
      const encoder = JsonEncoder.withIndent('  ');
      await File(outPath).writeAsString(encoder.convert(result), encoding: utf8);

      print('   ${result['uxVerdict']}');
      print('   📄 written $outPath');
    }

    print('\n✅ Stress tests completed.');
  } catch (err) {
    stderr.writeln('❌ ${_errText(err)}');
    exit(1);
  } finally {
    http.close();
  }
}
