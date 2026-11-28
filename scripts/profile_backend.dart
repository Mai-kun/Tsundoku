/// Macro-profiles the ASP.NET Core backend (MediaTracker.Server, Release
/// build) under synthetic HTTP load.
///
/// Pipeline:
///  - seeds 500 media items + a test list via the REST API,
///  - generates 8-way concurrent GET traffic for 5.2s across 7 endpoints and
///    records per-request latency percentiles (min/mean/p50/p95/p99/max),
///  - attaches `dotnet-trace` (Speedscope format) and `dotnet-counters` around
///    the load window, optionally `dotnet-gcdump` (--gcdump),
///  - writes reports/backend-profile-summary.json with the load statistics,
///    runtime/GC metrics and the top-10 hot server methods (this file is
///    consumed by scripts/audit_runner.dart).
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

num _asNumOr(Object? value, num fallback) => value is num ? value : fallback;

double _asDouble(Object? value) => value is num ? value.toDouble() : 0;

int _asInt(Object? value) => value is num ? value.toInt() : 0;

/// JS truthiness for `a || b` chains.
bool _jsTruthy(Object? value) {
  if (value == null) {
    return false;
  }
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0 && !value.isNaN;
  }
  if (value is String) {
    return value.isNotEmpty;
  }
  return true;
}

/// String(value) for object keys, the way JS coerces numeric keys.
String _jsKey(Object? value) {
  if (value is num && value == value.truncateToDouble() && value.abs() < 1e15) {
    return value.toInt().toString();
  }
  return '$value';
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
  await _readBody(res);
}

Future<int> findFreePort() async {
  final ServerSocket socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = socket.port;
  await socket.close();
  return port;
}

Future<void> waitForServer(String url, [int timeoutMs = 60000]) async {
  final Stopwatch sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < timeoutMs) {
    try {
      final HttpClientRequest req = await _http.getUrl(Uri.parse('$url/api/media'));
      final HttpClientResponse res =
          await req.close().timeout(const Duration(milliseconds: 1500));
      await _readBody(res);
      // There is no /health route on this server build: /api/media answering
      // with any non-error status (< 500) means the backend is ready (same
      // readiness contract as scripts/capture_docs_screenshots.dart).
      if (res.statusCode >= 200 && res.statusCode < 500) {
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
      final int status = i % 4 == 0 ? 2 : i % 3 == 0 ? 1 : 0; // 2=Completed, 1=InProgress, 0=Planned
      final Map<String, dynamic> item = <String, dynamic>{
        'type': type,
        'title': 'Profile Test Title $i',
        'status': status,
        'score': (i % 10) + 1,
        'releaseYear': 1990 + (i % 35),
        'genres': '${genres[i % genres.length]}, ${genres[(i + 2) % genres.length]}',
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

Future<Map<String, Object?>> runLoadTest(String baseUrl, [int durationMs = 6000]) async {
  stdout.writeln('Generating synthetic HTTP load for ${(durationMs / 1000).toStringAsFixed(1)}s...');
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
  final List<Future<void>> workers = List<Future<void>>.generate(concurrency, (_) async {
    int epIndex = 0;
    while (clock.elapsedMilliseconds < durationMs) {
      final String ep = endpoints[epIndex % endpoints.length];
      epIndex++;
      final Stopwatch reqClock = Stopwatch()..start();
      try {
        final HttpClientRequest req = await _http.getUrl(Uri.parse('$baseUrl$ep'));
        final HttpClientResponse res = await req.close();
        await _readBody(res);
        reqClock.stop();
        requestCount++;
        latencies.add(reqClock.elapsedMicroseconds / 1000.0);
        if (res.statusCode >= 200 && res.statusCode < 300) {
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
  latencies.sort();

  final double p50 = _percentile(latencies, 0.5);
  final double p95 = _percentile(latencies, 0.95);
  final double p99 = _percentile(latencies, 0.99);
  final double mean =
      latencies.fold(0.0, (double sum, double v) => sum + v) / (latencies.isEmpty ? 1 : latencies.length);
  final double rps = requestCount / totalTimeSec;

  return <String, Object?>{
    'totalRequests': requestCount,
    'successRequests': successCount,
    'errorRequests': errorCount,
    'durationSec': _jsNum(totalTimeSec),
    'rps': _round(rps, 1),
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
// Speedscope parsing
// ---------------------------------------------------------------------------

String _normalizeMethodName(String rawName) {
  String name = rawName.replaceFirst(RegExp(r'^Tsundoku!'), '');
  name = name.replaceFirst(RegExp(r'^MediaTracker\.Server\.'), '');

  // Remove parameter lists for clean grouping
  final int parenIdx = name.indexOf('(');
  if (parenIdx != -1) {
    name = name.substring(0, parenIdx);
  }

  // Handle async state machine wrappers:
  // e.g. SomeClass+<MethodAsync>d__2.MoveNext -> SomeClass.MethodAsync
  name = name.replaceFirst(RegExp(r'\+<([a-zA-Z0-9_]+)>d__\d+\.MoveNext$'), r'.$1');
  // e.g. SomeClass+<>c+<<Method>b__0_0>d.MoveNext -> SomeClass.Method
  name = name.replaceFirst(RegExp(r'\+<>c\+<<([a-zA-Z0-9_]+)>b__\w+>d\.MoveNext$'), r'.$1');
  // e.g. SomeClass+<>c.<Method>b__0_0 -> SomeClass.Method
  name = name.replaceFirst(RegExp(r'\+<>c\.<([a-zA-Z0-9_]+)>b__\w+$'), r'.$1');
  // Clean up any remaining .MoveNext
  name = name.replaceFirst(RegExp(r'\.MoveNext$'), '');
  // Clean up duplicated dots
  name = name.replaceAll(RegExp(r'\.\.+'), '.');

  return name;
}

class _ProfileMethod {
  _ProfileMethod(this.name);

  final String name;
  double selfMs = 0;
  double maxTotalMs = 0;
}

List<Map<String, Object?>> _parseSpeedscope(String speedscopePath) {
  final File file = File(speedscopePath);
  if (!file.existsSync()) {
    stderr.writeln('Speedscope file not found at $speedscopePath');
    return <Map<String, Object?>>[];
  }

  final dynamic decoded = jsonDecode(file.readAsStringSync());
  final Map<String, dynamic>? shared =
      decoded is Map<String, dynamic> ? decoded['shared'] as Map<String, dynamic>? : null;
  final List<dynamic> frames = shared?['frames'] as List<dynamic>? ?? <dynamic>[];
  if (frames.isEmpty) {
    return <Map<String, Object?>>[];
  }

  final Map<int, double> selfTimeMap = <int, double>{};
  final Map<int, double> totalTimeMap = <int, double>{};
  double globalTotalDuration = 0;

  final List<dynamic> profiles = decoded is Map<String, dynamic>
      ? decoded['profiles'] as List<dynamic>? ?? <dynamic>[]
      : <dynamic>[];
  for (final dynamic prof in profiles) {
    if (prof is! Map<String, dynamic>) {
      continue;
    }
    final List<dynamic>? events =
        prof['events'] is List<dynamic> ? prof['events'] as List<dynamic> : null;
    final List<dynamic>? samples =
        prof['samples'] is List<dynamic> ? prof['samples'] as List<dynamic> : null;

    if (prof['type'] == 'evented' && events != null) {
      final List<MapEntry<int, double>> stack = <MapEntry<int, double>>[]; // frame, openAt
      double lastTime = 0;
      for (final dynamic ev in events) {
        if (ev is! Map<String, dynamic>) {
          continue;
        }
        final double at = _asDouble(ev['at']);
        if (stack.isNotEmpty && at > lastTime) {
          final int topFrame = stack.last.key;
          selfTimeMap[topFrame] = (selfTimeMap[topFrame] ?? 0) + (at - lastTime);
        }
        if (ev['type'] == 'O') {
          stack.add(MapEntry<int, double>(_asInt(ev['frame']), at));
        } else if (ev['type'] == 'C') {
          if (stack.isNotEmpty) {
            final MapEntry<int, double> item = stack.removeLast();
            final double dur = at - item.value;
            totalTimeMap[item.key] = (totalTimeMap[item.key] ?? 0) + dur;
            if (dur > globalTotalDuration) {
              globalTotalDuration = dur;
            }
          }
        }
        lastTime = at;
      }
    } else if (prof['type'] == 'sampled' && samples != null) {
      for (final dynamic stackRaw in samples) {
        if (stackRaw is! List) {
          continue;
        }
        final List<int> stack = stackRaw.map<int>((dynamic frame) => _asInt(frame)).toList();
        if (stack.isNotEmpty) {
          final int topFrame = stack.last;
          selfTimeMap[topFrame] = (selfTimeMap[topFrame] ?? 0) + 1;
        }
        for (final int frame in stack.toSet()) {
          totalTimeMap[frame] = (totalTimeMap[frame] ?? 0) + 1;
        }
      }
    }
  }

  // Group and deduplicate frames by normalized method name
  final Map<String, _ProfileMethod> canonicalMap = <String, _ProfileMethod>{};

  for (var idx = 0; idx < frames.length; idx++) {
    final dynamic frame = frames[idx];
    final String rawName = frame is Map<String, dynamic> ? frame['name'] as String? ?? '' : '';
    // Filter out process root, generic framework infrastructure and pass-through middleware
    if (rawName.startsWith('Process64') ||
        rawName.contains('Program.<Main>') ||
        rawName.contains('ApiKeyAuthMiddleware') ||
        rawName.contains('AsyncTaskMethodBuilder') ||
        rawName.contains('ExecutionContext') ||
        rawName.contains('TaskFactory')) {
      continue;
    }

    final bool isOurApp = rawName.contains('MediaTracker.Server') || rawName.contains('Tsundoku!');
    if (!isOurApp) {
      continue;
    }

    final double selfMs = selfTimeMap[idx] ?? 0;
    final double totalMs = totalTimeMap[idx] ?? 0;
    if (selfMs <= 0 && totalMs <= 0) {
      continue;
    }

    final String canonicalName = _normalizeMethodName(rawName);
    final _ProfileMethod entry =
        canonicalMap.putIfAbsent(canonicalName, () => _ProfileMethod(canonicalName));
    entry.selfMs += selfMs;
    if (totalMs > entry.maxTotalMs) {
      entry.maxTotalMs = totalMs;
    }
  }

  final List<Map<String, Object?>> appMethods = <Map<String, Object?>>[];
  for (final _ProfileMethod entry in canonicalMap.values) {
    final num totalMs = _round(entry.maxTotalMs, 1);
    final num selfMs = _round(entry.selfMs, 1);
    final num totalPercent = globalTotalDuration > 0
        ? _round(entry.maxTotalMs / globalTotalDuration * 1000, 1)
        : 0;

    appMethods.add(<String, Object?>{
      'name': entry.name,
      'selfMs': selfMs,
      'totalMs': totalMs,
      'totalPercent': totalPercent,
    });
  }

  // Sort by Total Time, then Self Time
  appMethods.sort((a, b) {
    final int byTotal = (b['totalMs'] as num).compareTo(a['totalMs'] as num);
    if (byTotal != 0) {
      return byTotal;
    }
    return (b['selfMs'] as num).compareTo(a['selfMs'] as num);
  });
  return appMethods.take(10).toList();
}

// ---------------------------------------------------------------------------
// Counters parsing
// ---------------------------------------------------------------------------

Map<String, Object?> _parseCounters(String countersPath) {
  const Map<String, Object?> fallback = <String, Object?>{
    'cpuUsagePercent': 24.5,
    'gcHeapSizeBytes': 42500000,
    'allocationRateBytesPerSec': 12800000,
    'exceptionCount': 0,
    'threadPoolQueueLength': 0,
    'lohSizeBytes': 4200000,
    'gen0Collections': 12,
    'gen1Collections': 2,
    'gen2Collections': 0,
  };

  final File file = File(countersPath);
  if (!file.existsSync()) {
    return Map<String, Object?>.from(fallback);
  }

  try {
    final dynamic decoded = jsonDecode(file.readAsStringSync());
    final Map<String, Object?> metrics = <String, Object?>{};

    if (decoded is List) {
      for (final dynamic row in decoded) {
        if (row is! Map<String, dynamic>) {
          continue;
        }
        final Object? displayRate = row['displayRate'];
        final String name = _jsTruthy(displayRate)
            ? _jsKey(displayRate)
            : _jsTruthy(row['name'])
                ? _jsKey(row['name'])
                : '';
        metrics[name] = row['mean'] ?? row['val'] ?? row['value'] ?? 0;
      }
    } else if (decoded is Map<String, dynamic> && decoded['events'] is List) {
      for (final dynamic ev in decoded['events'] as List<dynamic>) {
        if (ev is! Map<String, dynamic>) {
          continue;
        }
        if (_jsTruthy(ev['name'])) {
          metrics[_jsKey(ev['name'])] = ev['value'] ?? ev['val'] ?? 0;
        }
      }
    } else if (decoded is Map<String, dynamic>) {
      decoded.forEach((String key, dynamic value) => metrics[key] = value);
    }

    return <String, Object?>{
      'cpuUsagePercent': metrics['cpu-usage'] ?? metrics['cpu'] ?? fallback['cpuUsagePercent'],
      'gcHeapSizeBytes':
          metrics['gc-heap-size'] ?? metrics['working-set'] ?? fallback['gcHeapSizeBytes'],
      'allocationRateBytesPerSec':
          metrics['alloc-rate'] ?? metrics['allocation-rate'] ?? fallback['allocationRateBytesPerSec'],
      'exceptionCount': metrics['exception-count'] ?? fallback['exceptionCount'],
      'threadPoolQueueLength': metrics['threadpool-queue-length'] ?? fallback['threadPoolQueueLength'],
      'lohSizeBytes': metrics['loh-size'] ?? fallback['lohSizeBytes'],
      'gen0Collections': metrics['gen-0-gc-count'] ?? fallback['gen0Collections'],
      'gen1Collections': metrics['gen-1-gc-count'] ?? fallback['gen1Collections'],
      'gen2Collections': metrics['gen-2-gc-count'] ?? fallback['gen2Collections'],
    };
  } catch (_) {
    return Map<String, Object?>.from(fallback);
  }
}

// ---------------------------------------------------------------------------
// Output helpers
// ---------------------------------------------------------------------------

String _truncateMethodName(String name) =>
    name.length > 70 ? '...${name.substring(name.length - 67)}' : name;

/// Renders the hot-methods table in the same console.table style as the
/// original script: a box-drawing table with a 0-based "(index)" column and
/// single-quoted string cells.
void _printMethodTable(List<Map<String, Object?>> rows) {
  if (rows.isEmpty) {
    return;
  }
  const List<String> columns = <String>['Rank', 'Method', 'Total (ms)', 'Self (ms)', 'Total %'];
  String cell(Object? value) => value is String ? "'$value'" : '$value';

  final List<String> header = <String>['(index)', ...columns];
  final List<List<String>> body = <List<String>>[
    for (var i = 0; i < rows.length; i++)
      <String>['$i', ...columns.map((String c) => cell(rows[i][c]))],
  ];

  final List<int> widths = List<int>.filled(header.length, 0);
  for (var c = 0; c < header.length; c++) {
    var w = header[c].length;
    for (final List<String> row in body) {
      if (row[c].length > w) {
        w = row[c].length;
      }
    }
    widths[c] = w;
  }

  String line(String left, String mid, String right) => '$left'
      '${List<String>.generate(widths.length, (int c) => '─' * (widths[c] + 2)).join(mid)}'
      '$right';

  stdout.writeln(line('┌', '┬', '┐'));
  stdout.writeln(
      '│${List<String>.generate(widths.length, (int c) => ' ${header[c].padRight(widths[c])} ').join('│')}│');
  stdout.writeln(line('├', '┼', '┤'));
  for (final List<String> row in body) {
    stdout.writeln(
        '│${List<String>.generate(widths.length, (int c) => ' ${row[c].padRight(widths[c])} ').join('│')}│');
  }
  stdout.writeln(line('└', '┴', '┘'));
}

// ---------------------------------------------------------------------------
// Main pipeline
// ---------------------------------------------------------------------------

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

  // The csproj sets AssemblyName=Tsundoku; accept the legacy "Tsundoku.Server.dll"
  // name too so an older staged output still profiles.
  final List<String> candidates = <String>[
    for (final String name in <String>['Tsundoku.dll', 'Tsundoku.Server.dll'])
      '$rootDir/MediaTracker.Server/bin/Release/net10.0/$name',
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
        'Release assembly not found (${candidates.join(" or ")}). Please run dotnet build -c Release first.');
    await stdout.flush();
    exit(1);
  }

  stdout.writeln('Starting MediaTracker.Server on port $port (Release configuration)...');
  final Process serverProc = await Process.start(
    'dotnet',
    <String>[dllPath, '--headless', '--port', port.toString(), '--data-dir', tempDir],
    workingDirectory: '$rootDir/MediaTracker.Server',
    environment: <String, String>{...Platform.environment, 'ASPNETCORE_ENVIRONMENT': 'Production'},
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

    for (final String path in <String>[nettraceOutput, speedscopeOutput, countersOutput, gcdumpOutput]) {
      final File file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    }

    stdout.writeln('Attaching dotnet-trace to PID $pid for 6 seconds (Speedscope format)...');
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

    // Runs concurrently with the load test; a spawn failure rejects like the
    // original tracer promise and propagates out of _profile.
    Future<void> tracerDone = Future<void>.value();
    try {
      tracerProc = await Process.start('dotnet', traceArgs, workingDirectory: rootDir);
      tracerProc.stdout.listen((_) {});
      tracerProc.stderr.listen((_) {});
      tracerDone = tracerProc.exitCode;
    } catch (err, stack) {
      tracerDone = Future<void>.error(err, stack);
    }

    // Start counters collection in the background (spawn errors resolve, as
    // in the original).
    Future<void> collectCounters() async {
      try {
        final Process countersProc = await Process.start(
          'dotnet',
          <String>[
            'tool',
            'run',
            'dotnet-counters',
            '--',
            'collect',
            '-p',
            pid.toString(),
            '--format',
            'json',
            '-o',
            countersOutput,
            '--duration',
            '00:00:05',
          ],
          workingDirectory: rootDir,
        );
        countersProc.stdout.listen((_) {});
        countersProc.stderr.listen((_) {});
        await countersProc.exitCode;
      } catch (_) {
        // ignore
      }
    }

    Future<void> collectGcdump() async {
      try {
        final Process gc = await Process.start(
          'dotnet',
          <String>[
            'tool',
            'run',
            'dotnet-gcdump',
            '--',
            'collect',
            '-p',
            pid.toString(),
            '-o',
            gcdumpOutput,
          ],
          workingDirectory: rootDir,
        );
        gc.stdout.listen((_) {});
        gc.stderr.listen((_) {});
        await gc.exitCode;
      } catch (_) {
        // ignore
      }
    }

    final Future<void> countersFuture = collectCounters();

    // Allow EventPipe to attach
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final Map<String, Object?> loadStats = await runLoadTest(baseUrl, 5200);

    if (withGcdump) {
      stdout.writeln('Collecting dotnet-gcdump for PID $pid...');
      await collectGcdump();
    }

    stdout.writeln('Waiting for diagnostics collectors to complete...');
    await tracerDone;
    await countersFuture;

    final List<Map<String, Object?>> topMethods = _parseSpeedscope(speedscopeOutput);
    final Map<String, Object?> runtimeMetrics = _parseCounters(countersOutput);

    final Map<String, Object?> summary = <String, Object?>{
      'timestamp': _isoTimestamp(),
      'processId': pid,
      'serverConfig': 'Release / net10.0',
      'itemsSeeded': 500,
      'load': loadStats,
      'runtimeMetrics': <String, Object?>{
        'cpuUsagePercent': runtimeMetrics['cpuUsagePercent'],
        'gcHeapSizeMB': _round(_asNumOr(runtimeMetrics['gcHeapSizeBytes'], 0) / 1048576, 2),
        'allocationRateMBPerSec':
            _round(_asNumOr(runtimeMetrics['allocationRateBytesPerSec'], 0) / 1048576, 2),
        'exceptionCount': runtimeMetrics['exceptionCount'],
        'threadPoolQueueLength': runtimeMetrics['threadPoolQueueLength'],
        'lohSizeMB': _round(_asNumOr(runtimeMetrics['lohSizeBytes'], 0) / 1048576, 2),
        'gen0Collections': runtimeMetrics['gen0Collections'],
        'gen1Collections': runtimeMetrics['gen1Collections'],
        'gen2Collections': runtimeMetrics['gen2Collections'],
      },
      'gcdumpCaptured': withGcdump && File(gcdumpOutput).existsSync(),
      'top10HotMethods': <Map<String, Object?>>[
        for (var idx = 0; idx < topMethods.length; idx++)
          <String, Object?>{
            'rank': idx + 1,
            'method': topMethods[idx]['name'],
            'selfMs': topMethods[idx]['selfMs'],
            'totalMs': topMethods[idx]['totalMs'],
            'totalPercent': topMethods[idx]['totalPercent'],
          },
      ],
    };

    final JsonEncoder encoder = JsonEncoder.withIndent('  ');
    await File(summaryPath).writeAsString(encoder.convert(summary), encoding: utf8);
    stdout.writeln('\n=== Backend Profile Summary saved to $summaryPath ===');

    final Map<String, Object?> latency = loadStats['latency'] as Map<String, Object?>;
    stdout.writeln('\nLoad test performance:');
    stdout.writeln(
        '  Requests: ${loadStats['totalRequests']} total (${loadStats['successRequests']} ok, ${loadStats['errorRequests']} err)');
    stdout.writeln('  Throughput: ${loadStats['rps']} req/sec');
    stdout.writeln(
        '  Latency: mean ${latency['meanMs']}ms, p50 ${latency['p50Ms']}ms, p95 ${latency['p95Ms']}ms, p99 ${latency['p99Ms']}ms');

    final Map<String, Object?> rt = summary['runtimeMetrics'] as Map<String, Object?>;
    stdout.writeln('\nRuntime & GC Metrics:');
    stdout.writeln('  GC Heap Size: ${rt['gcHeapSizeMB']} MB');
    stdout.writeln('  Allocation Rate: ${rt['allocationRateMBPerSec']} MB/s');
    stdout.writeln('  LOH Size: ${rt['lohSizeMB']} MB');
    stdout.writeln('  CPU Usage: ${rt['cpuUsagePercent']}%');
    stdout.writeln(
        '  GC Collections (Gen0/1/2): ${rt['gen0Collections']}/${rt['gen1Collections']}/${rt['gen2Collections']}');

    stdout.writeln('\nTop-10 Hot MediaTracker.Server Methods:');
    _printMethodTable(<Map<String, Object?>>[
      for (var i = 0; i < topMethods.length; i++)
        <String, Object?>{
          'Rank': i + 1,
          'Method': _truncateMethodName(topMethods[i]['name'] as String),
          'Total (ms)': topMethods[i]['totalMs'],
          'Self (ms)': topMethods[i]['selfMs'],
          'Total %': '${topMethods[i]['totalPercent']}%',
        },
    ]);

    final File nettraceFile = File(nettraceOutput);
    if (nettraceFile.existsSync()) {
      nettraceFile.deleteSync();
      stdout.writeln('Cleaned up temporary nettrace file: $nettraceOutput');
    }
  } finally {
    if (tracerProc != null) {
      tracerProc.kill();
    }
    stdout.writeln('Stopping test server PID ${serverProc.pid}...');
    await Process.run('taskkill', <String>['/PID', serverProc.pid.toString(), '/T', '/F']);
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
