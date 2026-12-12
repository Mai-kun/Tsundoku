// Synthetic server API load and SQLite integrity. This does not launch Flutter.
// Run with --count=<rows> against the isolated Release portable artifact or DLL.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'sqlite_ffi.dart';

// ---------------------------------------------------------------------------
// CLI / constants
// ---------------------------------------------------------------------------

late final int _port;
final String _base = 'http://127.0.0.1:$_port';
const Duration _procTimeout = Duration(minutes: 10);

const String _usage = '''
Usage: dart run scripts/stress_test.dart [--count=<positive integer>] [--server=<isolated Release artifact>]
Runs synthetic Release server HTTP latency and SQLite integrity checks.
Without --count, runs 25000 and 100000 rows. Each run writes to reports/stress/run-*.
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

void _copyDirSync(String src, String dst) {
  Directory(dst).createSync(recursive: true);
  for (final entity in Directory(
    src,
  ).listSync(recursive: true, followLinks: false)) {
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
  final code = await proc.exitCode.timeout(
    timeout,
    onTimeout: () {
      proc.kill();
      return -999;
    },
  );
  if (code != 0) {
    throw Exception('$executable ${args.first} failed with exit code $code');
  }
}

/// RSS (MB) of a process: /proc/<pid>/status on POSIX, WorkingSet64 on Windows.
Future<double?> _serverRssMb(int pid) async {
  try {
    if (Platform.isWindows) {
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        '(Get-Process -Id $pid).WorkingSet64',
      ], stdoutEncoding: utf8);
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
  if (Platform.isWindows) {
    await Process.run('taskkill', ['/PID', proc.pid.toString(), '/T', '/F']);
  } else {
    proc.kill();
  }
  try {
    await proc.exitCode.timeout(const Duration(seconds: 5));
  } on TimeoutException {
    proc.kill(ProcessSignal.sigkill);
    await proc.exitCode.timeout(const Duration(seconds: 5));
  }
}

// ---------------------------------------------------------------------------
// HTTP helpers (one shared dart:io HttpClient; keep-alive is automatic)
// ---------------------------------------------------------------------------

class _Http {
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5);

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
    if (status < 200 || status >= 300)
      throw StateError('$method $url returned $status');
    sw.stop();
    return (status: status, ms: sw.elapsedMicroseconds / 1000.0);
  }

  /// Untimed request returning the body; errors propagate to the caller.
  Future<String> fetchBody(String url) async {
    final req = await _client.openUrl('GET', Uri.parse(url));
    final res = await req.close();
    final body = await utf8.decodeStream(res);
    if (res.statusCode != 200)
      throw StateError('GET $url returned ${res.statusCode}');
    return body;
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

// Readiness requires a successful list request.
Future<bool> _waitForHealth(_Http http, {int retries = 60}) async {
  for (var i = 0; i < retries; i++) {
    if (await http.statusOf('$_base/api/media?limit=1') == 200) return true;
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
  print('\nGenerating shared cover pool (2000 images)...');
  final throwawayDb = '$reportsDir/tracker.pool.db';
  try {
    await _runChecked('dotnet', [
      'run',
      '-c',
      'Release',
      '--project',
      benchProject,
      '--',
      '--seed-db',
      '1',
      throwawayDb,
      '--covers-pool',
      '2000',
    ], timeout: _procTimeout);
  } catch (err) {
    throw StateError('Cover fixture generation failed: ${_errText(err)}');
  }
  for (final f in [throwawayDb, '$throwawayDb-wal', '$throwawayDb-shm']) {
    try {
      File(f).deleteSync();
    } catch (_) {}
  }
  final coverCount = _poolCoverCount(sharedCovers);
  if (coverCount != 2000)
    throw StateError('Expected 2000 covers, found $coverCount');
  print('   pool ready: $coverCount covers');
}

// Both supported fixture layouts need real files. The server rejects symlinks
// and junctions in the public media tree.
void _copyCoverTargets(String dataDir, String sharedCovers) {
  for (final rel in const ['covers', 'data/covers']) {
    _copyDirSync(sharedCovers, '$dataDir/$rel');
  }
}

// ---------------------------------------------------------------------------
// b. Start Tsundoku server (Production env -> tracker.db, not tracker.dev.db)
// ---------------------------------------------------------------------------

Future<Process?> _startServer(
  _Http http,
  String serverBin,
  String dataDir,
  List<String> logs,
) async {
  Process proc;
  try {
    proc = await Process.start(
      serverBin.endsWith('.dll') ? 'dotnet' : serverBin,
      [
        if (serverBin.endsWith('.dll')) serverBin,
        '--headless',
        '--host',
        '127.0.0.1',
        '--port',
        '$_port',
        '--data-dir',
        dataDir,
      ],
      environment: {
        'DOTNET_RUNNING_IN_CONTAINER': 'false',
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
    if (logText.length > 1500)
      logText = logText.substring(logText.length - 1500);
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
  final items = jsonDecode(body) as List<dynamic>;
  final urls = <String>{};
  for (final item in items.cast<Map<String, dynamic>>()) {
    final url = item['coverUrl'];
    if (url is String && url.startsWith('/covers/')) urls.add(url);
  }
  if (urls.isEmpty)
    throw StateError('The fixture returned no synthetic cover URLs');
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

  // Warm cache: compare paced requests against back-to-back requests.
  final paced = <double>[];
  for (var i = 0; i < 10; i++) {
    paced.add(
      (await http.timedFetch(
        '$_base/api/media?limit=50&sortBy=createdAt&sortOrder=desc',
      )).ms,
    );
    await _sleep(400);
  }

  // Verify server-side pagination returns ~50 items (not the full 500k set).
  final verifyBody = await http.fetchBody(
    '$_base/api/media?limit=50&sortBy=createdAt&sortOrder=desc',
  );
  final decodedVerify = jsonDecode(verifyBody);
  final verifyCount = decodedVerify is List ? decodedVerify.length : null;
  if (verifyCount == null || verifyCount < 1 || verifyCount > 50)
    throw StateError('Bad pagination size: $verifyCount');

  // Warm: 50 back-to-back requests.
  final warm = <double>[];
  for (var i = 0; i < 50; i++) {
    warm.add(
      (await http.timedFetch(
        '$_base/api/media?limit=50&sortBy=createdAt&sortOrder=desc',
      )).ms,
    );
  }

  // Search over the full set.
  final search = <double>[];
  for (var i = 0; i < 30; i++) {
    search.add(
      (await http.timedFetch('$_base/api/media?search=Chronicles&limit=50')).ms,
    );
  }

  // Advanced stats (cold-ish; cache may warm it, so measure twice and take p95
  // of both).
  final stats = <double>[];
  for (var i = 0; i < 10; i++) {
    stats.add((await http.timedFetch('$_base/api/media/stats/advanced')).ms);
  }

  // Grab one item id for the progress-update measurement (API returns a JSON
  // array).
  final listBody = await http.fetchBody('$_base/api/media?type=manga&limit=1');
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
  if (testId == null)
    throw StateError('No manga item available for progress samples');
  if (testId != 0 && '${testId}'.isNotEmpty) {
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

  final pacedP50 = _median(paced);
  final pacedP95 = _percentile(paced, 95);
  final warmP50 = _median(warm);
  final warmP95 = _percentile(warm, 95);
  final searchP50 = _median(search);
  final searchP95 = _percentile(search, 95);
  final statsP50 = _median(stats);
  final statsP95 = _percentile(stats, 95);

  result['apiListPacedP50'] = pacedP50;
  result['apiListPacedP95'] = pacedP95;
  result['apiListWarmP50'] = warmP50;
  result['apiListWarmP95'] = warmP95;
  result['apiSearchP50'] = searchP50;
  result['apiSearchP95'] = searchP95;
  result['apiStatsP50'] = statsP50;
  result['apiStatsP95'] = statsP95;
  result['apiProgressP50'] = progress.isEmpty ? null : _median(progress);
  result['apiProgressP95'] = progress.isEmpty
      ? null
      : _percentile(progress, 95);
  result['serverRssMb'] = rssMb;

  print(
    '      list warm p95=${warmP95.toStringAsFixed(0)}ms '
    'search p95=${searchP95.toStringAsFixed(0)}ms '
    'stats p95=${statsP95.toStringAsFixed(0)}ms '
    'rss=${_jsNum(rssMb)}MB',
  );
}

// ---------------------------------------------------------------------------
// d. Part 2: Synthetic pagination and cover HTTP requests.
// ---------------------------------------------------------------------------

Future<void> _measureUiDataPath(_Http http, Map<String, Object?> result) async {
  print('   Part 2: pagination and cover HTTP measurements...');

  // Sample an initial page and 40 fixed offset windows, including empty
  // windows when the fixture has fewer than 1,050 manga entries.
  final firstBody = await http.fetchBody(
    '$_base/api/media?type=manga&limit=50&sortBy=createdAt&sortOrder=desc',
  );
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

  final statuses = await Future.wait(coverUrls.map(http.statusOf));
  final coverSuccesses = statuses.where((s) => s == 200).length;
  final coverErrors = statuses.length - coverSuccesses;

  result['coversHttpOk'] = coverSuccesses;
  result['coversHttpErrors'] = coverErrors;
  result['paginationSamples'] = scrollMs.length;
  result['paginationP50Ms'] = _median(scrollMs);
  result['paginationP95Ms'] = _percentile(scrollMs, 95);

  print(
    'pagination samples=${scrollMs.length} '
    'p95=${_percentile(scrollMs, 95).toStringAsFixed(0)}ms '
    'covers=$coverSuccesses coverErr=$coverErrors',
  );
}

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
  final benchProject = '$root/MediaTracker.Benchmarks';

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
  if (counts.any((c) => !c.isFinite || c <= 0 || c != c.truncateToDouble())) {
    stderr.writeln('Invalid --count value. Must be a positive integer.');
    exit(2);
  }
  final candidates = [
    '$root/dist/Tsundoku-Portable/Tsundoku${Platform.isWindows ? '.exe' : ''}',
    if (Platform.isWindows)
      '$root/MediaTracker.Server/bin/Release/net10.0/win-x64/Tsundoku.dll',
    '$root/MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll',
  ];
  final specified = args
      .where((arg) => arg.startsWith('--server='))
      .firstOrNull;
  final serverBin = specified == null
      ? candidates
            .where((candidate) => File(candidate).existsSync())
            .firstOrNull
      : File(specified.substring('--server='.length)).absolute.path;
  if (serverBin == null ||
      serverBin
          .replaceAll(r'\', '/')
          .toLowerCase()
          .split('/')
          .contains('databases') ||
      !File(serverBin).existsSync()) {
    stderr.writeln('Build or publish the Release server first');
    exit(2);
  }
  final stressDir = Directory('$root/reports/stress')
    ..createSync(recursive: true);
  final reportsDir = stressDir
      .createTempSync('run-')
      .path
      .replaceAll('\\', '/');

  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  _port = socket.port;
  await socket.close();
  final http = _Http();
  final fixtures = <Directory>[];
  Process? runningServer;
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
      final fixture = Directory.systemTemp.createTempSync('tsundoku-stress-');
      fixtures.add(fixture);
      final dataDir = fixture.path.replaceAll(r'\', '/');
      final dbPath = '$dataDir/tracker.db';

      _copyCoverTargets(dataDir, '$reportsDir/covers');

      // ---------------------------------------------------------------------
      // a. Seed database
      // ---------------------------------------------------------------------
      final seedSw = Stopwatch()..start();
      await _runChecked('dotnet', [
        'run',
        '-c',
        'Release',
        '--project',
        benchProject,
        '--',
        '--seed-db',
        '$count',
        dbPath,
        '--covers-pool',
        '2000',
      ], timeout: _procTimeout);
      seedSw.stop();
      final seedMs = seedSw.elapsedMicroseconds / 1000.0;
      print('   seeded $count items in ${seedMs.toStringAsFixed(0)} ms');

      // ---------------------------------------------------------------------
      // b. Start Tsundoku server
      // ---------------------------------------------------------------------
      final logs = <String>[];
      final serverProc = await _startServer(http, serverBin, dataDir, logs);
      if (serverProc == null)
        throw StateError('Synthetic server did not start');
      runningServer = serverProc;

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
        result['error'] = _errText(err);
        exitCode = 1;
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
        result['integrityCheck'] =
            rows.length == 1 &&
            '${rows.single.values.single}'.toLowerCase() == 'ok';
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
      runningServer = null;

      // ---------------------------------------------------------------------
      // Check result and workload context.
      // ---------------------------------------------------------------------
      result['scope'] = 'Release server API and fixture only';
      result['binary'] = serverBin;
      result['runtime'] = serverBin.endsWith('.dll')
          ? 'Release CoreCLR'
          : 'Release NativeAOT';
      result['passed'] =
          result['error'] == null &&
          result['integrityCheck'] == true &&
          result['coversHttpErrors'] == 0;
      if (result['passed'] != true) exitCode = 1;

      final outPath = '$reportsDir/result-$count.json';
      const encoder = JsonEncoder.withIndent('  ');
      await File(outPath)
          .writeAsString(encoder.convert(result), encoding: utf8);

      print('   ${result['passed'] == true ? 'PASS' : 'FAIL'}');
      print('   📄 written $outPath');
    }

    print('Stress measurements finished with exit code $exitCode.');
  } catch (err) {
    stderr.writeln('❌ ${_errText(err)}');
    exitCode = 1;
  } finally {
    http.close();
    if (runningServer != null) await _stopServer(runningServer);
    for (final fixture in fixtures) {
      try {
        fixture.deleteSync(recursive: true);
      } on FileSystemException catch (error) {
        stderr.writeln('Fixture cleanup failed: $error');
        exitCode = 1;
      }
    }
  }
}
