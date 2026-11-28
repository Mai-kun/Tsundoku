// scripts/measure_api_payloads.dart
//
// Measures API wire payload sizes (Raw, Gzip, Brotli) and server latency
// against strict budgets.
//
// The retired Svelte test harness (mediatracker-ui/checks/harness) is replaced
// by starting the Tsundoku backend directly (--headless on a scratch data dir).
// Brotli size is measured from the server's actual compressed response
// (Accept-Encoding: br), since the Dart SDK has no brotli encoder.
//
// Usage: dart run scripts/measure_api_payloads.dart [--port <port>]

import 'dart:async';
import 'dart:convert';
import 'dart:io';

final _http = HttpClient()..connectionTimeout = const Duration(seconds: 15);

String _scriptDir() => File(Platform.script.toFilePath()).parent.path;

Future<HttpClientRequest> _get(String url, {Map<String, String>? headers}) async {
  final req = await _http.getUrl(Uri.parse(url));
  if (headers != null) {
    headers.forEach(req.headers.set);
  }
  return req;
}

Future<({int status, String body})> _fetchText(String url,
    {Map<String, String>? headers}) async {
  final req = await _get(url, headers: headers);
  final res = await req.close();
  final body = await utf8.decodeStream(res);
  return (status: res.statusCode, body: body);
}

Future<int> _postJson(String url, Map<String, Object?> payload) async {
  final req = await _http.postUrl(Uri.parse(url));
  req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
  req.add(utf8.encode(jsonEncode(payload)));
  final res = await req.close();
  await res.drain<void>();
  return res.statusCode;
}

class _ServerProc {
  final Process process;
  final String baseUrl;
  final String dataDir;
  _ServerProc(this.process, this.baseUrl, this.dataDir);
}

String _resolveServerCommand(String rootDir) {
  final portableExe = '$rootDir/dist/Tsundoku-Portable/Tsundoku.exe';
  if (File(portableExe).existsSync()) return portableExe;
  return 'dotnet';
}

Future<_ServerProc> startServer(String rootDir, int port) async {
  final dataDir = '$rootDir/data/payload-audit';
  final dir = Directory(dataDir);
  if (dir.existsSync()) {
    dir.deleteSync(recursive: true);
  }
  dir.createSync(recursive: true);

  final exe = _resolveServerCommand(rootDir);
  final isDotnetRun = exe == 'dotnet';
  final args = isDotnetRun
      ? [
          'run',
          '--project',
          '$rootDir/MediaTracker.Server',
          '--',
          '--headless',
          '--data-dir',
          dataDir,
          '--port',
          '$port',
        ]
      : ['--headless', '--data-dir', dataDir, '--port', '$port'];

  stdout.writeln('[API Payloads] Starting Tsundoku backend on port $port...');
  final proc = await Process.start(
      exe, args,
      workingDirectory: rootDir,
      mode: ProcessStartMode.normal);
  // Drain the pipes so the child never blocks on a full stdout buffer.
  proc.stdout.listen((_) {});
  proc.stderr.listen((_) {});

  final baseUrl = 'http://127.0.0.1:$port';
  const timeoutMs = 60000;
  final sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < timeoutMs) {
    try {
      final res = await _fetchText('$baseUrl/api/media');
      if (res.status >= 200 && res.status < 500) {
        return _ServerProc(proc, baseUrl, dataDir);
      }
    } catch (_) {
      // retry
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  await stopServer(proc);
  throw StateError('Backend did not become ready at $baseUrl within ${timeoutMs}ms');
}

Future<void> stopServer(Process proc) async {
  if (Platform.isWindows) {
    await Process.run('taskkill', ['/PID', '${proc.pid}', '/T', '/F']);
  } else {
    proc.kill();
  }
  try {
    await proc.exitCode.timeout(const Duration(seconds: 5));
  } on TimeoutException {
    proc.kill();
  }
}

Future<int> seedToTarget(String baseUrl, [int targetCount = 500]) async {
  var existing = <dynamic>[];
  try {
    final res = await _fetchText('$baseUrl/api/media');
    if (res.status >= 200 && res.status < 300) {
      final parsed = jsonDecode(res.body);
      if (parsed is List) existing = parsed;
    }
  } catch (_) {
    // continue
  }

  final currentCount = existing.length;
  if (currentCount >= targetCount) {
    stdout.writeln(
        '[API Payloads] Database already contains $currentCount items (target: $targetCount).');
    return currentCount;
  }

  final toAdd = targetCount - currentCount;
  stdout.writeln('[API Payloads] Seeding $toAdd additional items to reach $targetCount...');
  const genres = [
    'Action', 'Adventure', 'RPG', 'Sci-Fi', 'Comedy', 'Drama',
    'Fantasy', 'Horror', 'Cyberpunk', 'Mystery',
  ];
  const batchSize = 25;

  for (var b = 0; b < toAdd; b += batchSize) {
    final promises = <Future<int>>[];
    for (var i = b; i < b + batchSize && i < toAdd; i++) {
      final type = i % 5 == 0
          ? 'game'
          : i % 5 == 1
              ? 'movie'
              : i % 5 == 2
                  ? 'tvshow'
                  : i % 5 == 3
                      ? 'book'
                      : 'manga';
      final status = i % 4 == 0 ? 2 : i % 3 == 0 ? 1 : 0;
      final index = currentCount + i + 1;
      final item = <String, Object?>{
        'type': type,
        'title': 'Audit Payload Entity $index',
        'status': status,
        'score': (i % 10) + 1,
        'releaseYear': 1995 + (i % 30),
        'releaseDate':
            DateTime.now().toUtc().subtract(Duration(days: i % 60)).toIso8601String(),
        'genres': '${genres[i % genres.length]}, ${genres[(i + 3) % genres.length]}',
        if (type == 'game') 'platform': i % 2 == 0 ? 'PC' : 'PlayStation 5',
        if (type == 'game') 'hoursPlayed': i % 95,
        if (type == 'movie') 'durationMinutes': 90 + (i % 60),
        if (type == 'book' || type == 'manga') 'author': 'Author $index',
        if (type == 'book') 'totalPages': 200 + (i % 400),
        if (type == 'manga') 'totalChapters': 30 + (i % 200),
        'description':
            'Detailed description for media payload benchmark item $index verifying server serialization and compression overhead.',
      };
      promises.add(_postJson('$baseUrl/api/media', item));
    }
    await Future.wait(promises);
  }

  stdout.writeln('[API Payloads] Successfully reached $targetCount media entries.');
  return targetCount;
}

const Map<String, Map<String, int>> BUDGETS = {
  '/api/media': {'maxGzipKb': 60, 'maxLatencyMs': 80},
  '/api/media?type=game&status=1': {'maxGzipKb': 50, 'maxLatencyMs': 100},
  '/api/media/stats/advanced': {'maxGzipKb': 20, 'maxLatencyMs': 100},
  '/api/media/stats/taste-profile': {'maxGzipKb': 10, 'maxLatencyMs': 100},
  '/api/media/calendar': {'maxGzipKb': 25, 'maxLatencyMs': 100},
  '/api/history': {'maxGzipKb': 30, 'maxLatencyMs': 100},
  '/api/lists': {'maxGzipKb': 15, 'maxLatencyMs': 100},
};

Future<Map<String, Object?>> measureApiPayloads(String rootDir, String reportsDir,
    _ServerProc harness) async {
  try {
    final totalItems = await seedToTarget(harness.baseUrl);

    final endpoints = [
      '/api/media',
      '/api/media?type=game&status=1',
      '/api/media/stats/advanced',
      '/api/media/stats/taste-profile',
      '/api/media/calendar',
      '/api/history',
      '/api/lists',
    ];

    stdout.writeln(
        '\n📡 [API Payloads] Auditing endpoints on ${harness.baseUrl} (Items: $totalItems)...\n');

    final results = <Map<String, Object?>>[];
    var allPassed = true;

    for (final ep in endpoints) {
      final url = '${harness.baseUrl}$ep';
      final budget = BUDGETS[ep] ?? {'maxGzipKb': 100, 'maxLatencyMs': 200};

      // Warmup request
      try {
        await _fetchText(url);
      } catch (_) {
        // ignore warmup fail
      }

      // Perform 3 measurements to get stable latency
      final latencies = <double>[];
      var lastBody = '';
      var statusCode = 200;

      for (var run = 0; run < 3; run++) {
        final sw = Stopwatch()..start();
        final res = await _fetchText(url);
        final dur = sw.elapsedMicroseconds / 1000.0;
        latencies.add(dur);
        lastBody = res.body;
        statusCode = res.status;
      }

      latencies.sort();
      final medianLatencyMs =
          ((latencies.length > 1 ? latencies[1] : latencies[0]) * 10).round() / 10;

      final rawBytes = utf8.encode(lastBody);
      final gzipBytes = gzip.encode(rawBytes);

      // Brotli: ask the server for its real brotli-compressed response.
      int? brotliBytes;
      try {
        final req = await _get(url, headers: {'Accept-Encoding': 'br'});
        final res = await req.close();
        final bytes = await res.fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
        if (res.statusCode == 200 &&
            (res.headers.value(HttpHeaders.contentEncodingHeader) ?? '').toLowerCase() ==
                'br') {
          brotliBytes = bytes.length;
        }
      } catch (_) {
        brotliBytes = null;
      }

      final rawKb = double.parse((rawBytes.length / 1024).toStringAsFixed(2));
      final gzipKb = double.parse((gzipBytes.length / 1024).toStringAsFixed(2));
      final brotliKb =
          brotliBytes == null ? null : double.parse((brotliBytes / 1024).toStringAsFixed(2));

      final savingsRatioPercent = rawBytes.isNotEmpty
          ? double.parse(((1 - gzipBytes.length / rawBytes.length) * 100).toStringAsFixed(1))
          : 0.0;
      final gzipPassed = gzipKb <= budget['maxGzipKb']!;
      final latencyPassed = medianLatencyMs <= budget['maxLatencyMs']!;
      final passed = gzipPassed && latencyPassed && statusCode == 200;

      if (!passed) allPassed = false;

      results.add({
        'endpoint': ep,
        'method': 'GET',
        'status': statusCode,
        'rawBytes': rawBytes.length,
        'rawKb': rawKb,
        'gzipBytes': gzipBytes.length,
        'gzipKb': gzipKb,
        'brotliBytes': brotliBytes,
        'brotliKb': brotliKb,
        'savingsRatioPercent': savingsRatioPercent,
        'latencyMs': medianLatencyMs,
        'budget': budget,
        'passed': passed,
      });

      final statusBadge = passed ? '✅ PASS' : '❌ FAIL';
      stdout.writeln(
          '  $statusBadge ${ep.padRight(32)} | Raw: ${rawKb.toString().padLeft(6)} KB | Gzip: ${gzipKb.toString().padLeft(5)} KB ($savingsRatioPercent% saved) | Brotli: ${(brotliKb?.toString() ?? 'N/A').padLeft(5)} KB | Latency: ${medianLatencyMs.toString().padLeft(5)} ms');
    }

    final totalRawKb = double.parse(
        (results.fold<double>(0, (s, r) => s + (r['rawKb'] as double))).toStringAsFixed(2));
    final totalGzipKb = double.parse(
        (results.fold<double>(0, (s, r) => s + (r['gzipKb'] as double))).toStringAsFixed(2));
    final totalBrotliKb = double.parse((results
            .fold<double>(0, (s, r) => s + ((r['brotliKb'] as num?) ?? 0)))
        .toStringAsFixed(2));
    final averageLatencyMs = double.parse(
        (results.fold<double>(0, (s, r) => s + (r['latencyMs'] as double)) / results.length)
            .toStringAsFixed(1));

    final report = <String, Object?>{
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'serverUrl': harness.baseUrl,
      'totalItems': totalItems,
      'endpoints': results,
      'summary': {
        'totalRawKb': totalRawKb,
        'totalGzipKb': totalGzipKb,
        'totalBrotliKb': totalBrotliKb,
        'overallCompressionRatio':
            double.parse(((1 - totalGzipKb / (totalRawKb == 0 ? 1 : totalRawKb)) * 100)
                .toStringAsFixed(1)),
        'averageLatencyMs': averageLatencyMs,
        'note': 'brotliKb is the server-side brotli response size (Accept-Encoding: br); '
            'null when the server did not answer with brotli.',
      },
      'passed': allPassed,
    };

    final outPath = '$reportsDir/api-payloads.json';
    File(outPath).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(report),
        encoding: utf8);

    // Also copy SQLite database to reports if available for inspect-sqlite-health
    final srcDb = '${harness.dataDir}/tracker.db';
    final destDb = '$reportsDir/tracker.db';
    if (File(srcDb).existsSync()) {
      File(srcDb).copySync(destDb);
    }

    stdout.writeln(
        '\n✨ [API Payloads] Summary: Raw: $totalRawKb KB -> Gzip: $totalGzipKb KB (Avg latency: $averageLatencyMs ms)');
    return report;
  } finally {
    await stopServer(harness.process);
  }
}

Future<void> main(List<String> args) async {
  final scriptDir = _scriptDir();
  final rootDir = Directory('$scriptDir/..').absolute.path;
  final reportsDir = '$rootDir/reports';
  Directory(reportsDir).createSync(recursive: true);

  var port = 5198;
  for (var i = 0; i < args.length; i++) {
    if ((args[i] == '--port' || args[i] == '-p') && i + 1 < args.length) {
      port = int.tryParse(args[++i]) ?? port;
    } else if (args[i].startsWith('--port=')) {
      port = int.tryParse(args[i].split('=')[1]) ?? port;
    }
  }

  _ServerProc? harness;
  try {
    harness = await startServer(rootDir, port);
    final report = await measureApiPayloads(rootDir, reportsDir, harness);
    harness = null; // stopped inside measureApiPayloads
    if (report['passed'] != true) {
      exit(1);
    }
  } catch (err) {
    stderr.writeln('❌ API Payload measurement failed: $err');
    if (harness != null) {
      await stopServer(harness.process);
    }
    exit(1);
  }
}
