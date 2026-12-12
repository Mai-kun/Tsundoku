/// Macro-profiles the ASP.NET Core backend (MediaTracker.Server, Release
/// build) under synthetic HTTP load.
///
/// Pipeline:
///  - seeds 500 media items + a test list via the REST API,
///  - generates 8-way concurrent GET traffic for 5.2s across 7 endpoints and
///    records per-request latency percentiles (min/mean/p50/p95/p99/max),
///  - attaches `dotnet-trace` (Speedscope format) and `dotnet-counters` around
///    the load window, optionally `dotnet-gcdump` (--gcdump),
///  - writes reports/backend-profile-summary.json with successful-request
///    statistics and paths to the raw diagnostic exports.
///
/// Usage: dart run scripts/profile_backend.dart [--gcdump]

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

String _detectRootDir() {
  try {
    final String dir = File(Platform.script.toFilePath()).parent.parent.path;
    if (Directory(dir).existsSync()) {
      return dir;
    }
  } catch (_) {
    // fall through to the current working directory
  }
  return Directory.current.path;
}

final String rootDir = _detectRootDir();
final String reportsDir = '$rootDir/reports';
final String traceDir = '$reportsDir/trace';
final String summaryPath = '$reportsDir/backend-profile-summary.json';

final HttpClient _http = HttpClient();

class _Opts {
  bool gcdump = false;
  bool help = false;
}

_Opts parseArgs(List<String> argv) {
  final opts = _Opts();
  for (var i = 0; i < argv.length; i++) {
    final a = argv[i];
    if (a == '-h' || a == '--help') {
      opts.help = true;
    } else if (a == '--gcdump') {
      opts.gcdump = true;
    } else if (a.startsWith('--gcdump=')) {
      opts.gcdump = a.substring('--gcdump='.length) == 'true';
    }
    // Unknown args are ignored, mirroring the original argv scan.
  }
  return opts;
}

void printHelp() {
  stdout.writeln('''Usage: dart run scripts/profile_backend.dart [options]

Macro-profiles the backend API under synthetic load and writes
reports/backend-profile-summary.json. Requires a Release build of the server
first (dotnet build -c Release).

Options:
  --gcdump       Also collect a dotnet-gcdump heap snapshot for the server PID
  -h, --help     Show this help message''');
}

// ---------------------------------------------------------------------------
// Numeric helpers: the original used Math.round(x * 10^n) / 10^n and
// JSON.stringify, which prints integral doubles without a trailing ".0".
// ---------------------------------------------------------------------------

num _round(num value, int digits) {
  final double factor = math.pow(10.0, digits).toDouble();
  final double x = (value * factor).roundToDouble() / factor;
  return _jsNum(x);
}

num _jsNum(double x) {
  if (x == x.truncateToDouble() && x.abs() < 1e15) {
    return x.toInt();
  }
  return x;
}

String _isoTimestamp() {
  final DateTime now = DateTime.now().toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${now.year.toString().padLeft(4, '0')}-${two(now.month)}-${two(now.day)}'
      'T${two(now.hour)}:${two(now.minute)}:${two(now.second)}'
      '.${now.millisecond.toString().padLeft(3, '0')}Z';
}

// ---------------------------------------------------------------------------
// HTTP helpers (dart:io HttpClient with keep-alive; bodies are fully drained
// and decoded as UTF-8 so connections can be reused. Dart decompresses
// gzip automatically - Accept-Encoding must not be set manually.)
// ---------------------------------------------------------------------------

Future<String> _readBody(HttpClientResponse res) async {
  final List<int> bytes = <int>[];
  await for (final List<int> chunk in res) {
    bytes.addAll(chunk);
  }
  return utf8.decode(bytes);
}

Future<void> _postJson(String url, Map<String, dynamic> body) async {
  final HttpClientRequest req = await _http.postUrl(Uri.parse(url));
  req.headers.set('Content-Type', 'application/json');
  req.write(jsonEncode(body));
  final HttpClientResponse res = await req.close();
  final response = await _readBody(res);
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw StateError(
      'Synthetic fixture POST returned ${res.statusCode}: $response',
    );
  }
}

Future<int> findFreePort() async {
  final ServerSocket socket = await ServerSocket.bind(
    InternetAddress.loopbackIPv4,
    0,
  );
  final int port = socket.port;
  await socket.close();
  return port;
}

Future<void> waitForServer(String url, [int timeoutMs = 60000]) async {
  final Stopwatch sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < timeoutMs) {
    try {
      final HttpClientRequest req = await _http.getUrl(
        Uri.parse('$url/api/media'),
      );
      final HttpClientResponse res = await req.close().timeout(
        const Duration(milliseconds: 1500),
      );
      await _readBody(res);
      // Require a working application API as well as a listening socket.
      if (res.statusCode == 200) {
        return;
      }
    } on TimeoutException {
      // server still starting
    } catch (_) {
      // server still starting
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('Server at $url failed to respond within ${timeoutMs}ms');
}

// ---------------------------------------------------------------------------
// Seeding
// ---------------------------------------------------------------------------

Future<void> seed500Items(String baseUrl) async {
  stdout.writeln('Seeding test database with 500 items...');
  const List<String> genres = <String>[
    'Action',
    'Adventure',
    'RPG',
    'Sci-Fi',
    'Comedy',
    'Drama',
    'Fantasy',
    'Horror',
  ];
  const int batchSize = 25;
  const int total = 500;

  for (int b = 0; b < total; b += batchSize) {
    final List<Future<void>> promises = <Future<void>>[];
    for (int i = b; i < b + batchSize && i < total; i++) {
      final String type = i % 5 == 0
          ? 'game'
          : i % 5 == 1
          ? 'movie'
          : i % 5 == 2
          ? 'tvshow'
          : i % 5 == 3
          ? 'book'
          : 'manga';
      final int status = i % 4 == 0
          ? 2
          : i % 3 == 0
          ? 1
          : 0; // 2=Completed, 1=InProgress, 0=Planned
      final Map<String, dynamic> item = <String, dynamic>{
        'type': type,
        'title': 'Profile Test Title $i',
        'status': status,
        'score': (i % 10) + 1,
        'releaseYear': 1990 + (i % 35),
        'genres':
            '${genres[i % genres.length]}, ${genres[(i + 2) % genres.length]}',
      };
      if (type == 'game') {
        item['platform'] = 'PC';
        item['hoursPlayed'] = i % 80;
      }
      if (type == 'movie') {
        item['durationMinutes'] = 110;
      }
      if (type == 'book' || type == 'manga') {
        item['author'] = 'Author $i';
      }
      if (type == 'book') {
        item['totalPages'] = 350;
      }
      if (type == 'manga') {
        item['totalChapters'] = 120;
      }

      promises.add(_postJson('$baseUrl/api/media', item));
    }
    await Future.wait(promises);
  }

  try {
    await _postJson('$baseUrl/api/lists', <String, dynamic>{
      'name': 'Profile Load Test List',
      'description': 'Benchmark test list',
      'icon': 'flame',
      'color': '#ef4444',
    });
  } catch (_) {
    // ignore
  }

  stdout.writeln('Seeding completed successfully.');
}

// ---------------------------------------------------------------------------
// Load test
// ---------------------------------------------------------------------------

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) {
    return 0;
  }
  return sorted[(sorted.length * p).floor()];
}

Future<Map<String, Object?>> runLoadTest(
  String baseUrl, [
  int durationMs = 6000,
]) async {
  stdout.writeln(
    'Generating synthetic HTTP load for ${(durationMs / 1000).toStringAsFixed(1)}s...',
  );
  const List<String> endpoints = <String>[
    '/api/media',
    '/api/media?type=game&status=1',
    '/api/media/stats/advanced',
    '/api/media/stats/taste-profile',
    '/api/media/calendar',
    '/api/history',
    '/api/lists',
  ];

  final Stopwatch clock = Stopwatch()..start();
  final List<double> latencies = <double>[];
  int requestCount = 0;
  int successCount = 0;
  int errorCount = 0;

  const int concurrency = 8;
  final List<Future<void>> workers = List<Future<void>>.generate(concurrency, (
    _,
  ) async {
    int epIndex = 0;
    while (clock.elapsedMilliseconds < durationMs) {
      final String ep = endpoints[epIndex % endpoints.length];
      epIndex++;
      final Stopwatch reqClock = Stopwatch()..start();
      try {
        final HttpClientRequest req = await _http.getUrl(
          Uri.parse('$baseUrl$ep'),
        );
        final HttpClientResponse res = await req.close();
        await _readBody(res);
        reqClock.stop();
        requestCount++;
        if (res.statusCode >= 200 && res.statusCode < 300) {
          latencies.add(reqClock.elapsedMicroseconds / 1000.0);
          successCount++;
        } else {
          errorCount++;
        }
      } catch (_) {
        errorCount++;
        requestCount++;
      }
    }
  });

  await Future.wait(workers);
  clock.stop();

  final double totalTimeSec = clock.elapsedMilliseconds / 1000.0;
  if (latencies.isEmpty)
    throw StateError('No successful requests in load window');
  latencies.sort();

  final double p50 = _percentile(latencies, 0.5);
  final double p95 = _percentile(latencies, 0.95);
  final double p99 = _percentile(latencies, 0.99);
  final double mean =
      latencies.fold(0.0, (double sum, double v) => sum + v) /
      (latencies.isEmpty ? 1 : latencies.length);
  final double rps = requestCount / totalTimeSec;

  return <String, Object?>{
    'totalRequests': requestCount,
    'successRequests': successCount,
    'errorRequests': errorCount,
    'durationSec': _jsNum(totalTimeSec),
    'attemptsPerSecond': _round(rps, 1),
    'successesPerSecond': _round(successCount / totalTimeSec, 1),
    'latency': <String, Object?>{
      'minMs': _round(latencies.isEmpty ? 0 : latencies.first, 2),
      'meanMs': _round(mean, 2),
      'p50Ms': _round(p50, 2),
      'p95Ms': _round(p95, 2),
      'p99Ms': _round(p99, 2),
      'maxMs': _round(latencies.isEmpty ? 0 : latencies.last, 2),
    },
  };
}

// ---------------------------------------------------------------------------
// Keep raw Speedscope and counter exports. Their weights, thread profiles and
// units belong to the exporters and viewers; they cannot be mixed into one CPU percentage.

Future<void> main(List<String> args) async {
  final _Opts opts = parseArgs(args);
  if (opts.help) {
    printHelp();
    return;
  }
  try {
    await _profile(withGcdump: opts.gcdump);
  } catch (err, stack) {
    stderr.writeln('Profile execution failed: $err');
    stderr.writeln(stack);
    await stdout.flush();
    exit(1);
  }
}

Future<void> _profile({required bool withGcdump}) async {
  await Directory(traceDir).create(recursive: true);

  stdout.writeln('=== Macro-profiling ASP.NET Core under Synthetic Load ===');
  final int port = await findFreePort();
  final String tempDir =
      '${Directory.systemTemp.path}${Platform.pathSeparator}mt-profile-db-${DateTime.now().millisecondsSinceEpoch}';
  await Directory(tempDir).create(recursive: true);

  final candidates = [
    '$rootDir/MediaTracker.Server/bin/Release/net10.0/${Platform.isWindows ? 'win-x64/' : ''}Tsundoku.dll',
    '$rootDir/MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll',
  ];
  String? dllPath;
  for (final String candidate in candidates) {
    if (File(candidate).existsSync()) {
      dllPath = candidate;
      break;
    }
  }
  if (dllPath == null) {
    stderr.writeln(
      'Release assembly not found (${candidates.join(" or ")}). Please run dotnet build -c Release first.',
    );
    await stdout.flush();
    exit(1);
  }

  stdout.writeln(
    'Starting MediaTracker.Server on port $port (Release configuration)...',
  );
  final Process serverProc = await Process.start(
    'dotnet',
    <String>[
      dllPath,
      '--headless',
      '--host',
      '127.0.0.1',
      '--port',
      port.toString(),
      '--data-dir',
      tempDir,
    ],
    workingDirectory: '$rootDir/MediaTracker.Server',
    environment: {
      'DOTNET_RUNNING_IN_CONTAINER': 'false',
      'ASPNETCORE_ENVIRONMENT': 'Production',
    },
  );
  // Drain the child pipes: with ProcessStartMode.normal the stdio streams are
  // pipes, and the server blocks once a pipe buffer fills up if nobody reads.
  serverProc.stdout.listen((_) {});
  serverProc.stderr.listen((_) {});

  final String baseUrl = 'http://127.0.0.1:$port';
  Process? tracerProc;

  try {
    await waitForServer(baseUrl, 60000);
    final int pid = serverProc.pid;
    stdout.writeln('MediaTracker.Server started with PID $pid.');

    await seed500Items(baseUrl);

    final String nettraceOutput = '$traceDir/backend.nettrace';
    final String speedscopeOutput = '$traceDir/backend.speedscope.json';
    final String countersOutput = '$traceDir/counters.json';
    final String gcdumpOutput = '$traceDir/backend.gcdump';

    for (final String path in <String>[
      nettraceOutput,
      speedscopeOutput,
      countersOutput,
      gcdumpOutput,
    ]) {
      final File file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    }

    stdout.writeln(
      'Attaching dotnet-trace to PID $pid for 6 seconds (Speedscope format)...',
    );
    final List<String> traceArgs = <String>[
      'tool',
      'run',
      'dotnet-trace',
      '--',
      'collect',
      '--process-id',
      pid.toString(),
      '--format',
      'Speedscope',
      '-o',
      nettraceOutput,
      '--duration',
      '00:00:06',
    ];

    tracerProc = await Process.start(
      'dotnet',
      traceArgs,
      workingDirectory: rootDir,
    );
    tracerProc.stdout.listen(stdout.add);
    tracerProc.stderr.listen(stderr.add);
    final counters = Process.run('dotnet', [
      'tool',
      'run',
      'dotnet-counters',
      '--',
      'collect',
      '-p',
      '$pid',
      '--format',
      'json',
      '-o',
      countersOutput,
      '--duration',
      '00:00:05',
    ], workingDirectory: rootDir);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final loadStats = await runLoadTest(baseUrl, 5200);
    final countersResult = await counters;
    if (await tracerProc.exitCode != 0 ||
        !File(speedscopeOutput).existsSync()) {
      throw StateError('dotnet-trace did not produce a Speedscope trace');
    }
    if (countersResult.exitCode != 0 || !File(countersOutput).existsSync()) {
      throw StateError('dotnet-counters failed: ${countersResult.stderr}');
    }
    if (withGcdump) {
      final result = await Process.run('dotnet', [
        'tool',
        'run',
        'dotnet-gcdump',
        '--',
        'collect',
        '-p',
        '$pid',
        '-o',
        gcdumpOutput,
      ], workingDirectory: rootDir);
      if (result.exitCode != 0 || !File(gcdumpOutput).existsSync()) {
        throw StateError('dotnet-gcdump failed: ${result.stderr}');
      }
    }

    final Map<String, Object?> summary = <String, Object?>{
      'timestamp': _isoTimestamp(),
      'processId': pid,
      'serverConfig': 'Release / net10.0',
      'itemsSeeded': 500,
      'load': loadStats,
      'speedscope': speedscopeOutput,
      'counters': countersOutput,
      'gcdump': withGcdump ? gcdumpOutput : null,
      'passed': loadStats['errorRequests'] == 0,
    };

    final JsonEncoder encoder = JsonEncoder.withIndent('  ');
    await File(summaryPath)
        .writeAsString(encoder.convert(summary), encoding: utf8);
    stdout.writeln('\n=== Backend Profile Summary saved to $summaryPath ===');

    if (summary['passed'] != true)
      throw StateError('Profiler workload returned unsuccessful responses');
  } finally {
    if (tracerProc != null) {
      tracerProc.kill();
    }
    stdout.writeln('Stopping test server PID ${serverProc.pid}...');
    serverProc.kill();
    try {
      await serverProc.exitCode.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      serverProc.kill();
    }
    try {
      final Directory dir = Directory(tempDir);
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    } catch (_) {
      // ignore
    }
    _http.close(force: true);
  }
}
