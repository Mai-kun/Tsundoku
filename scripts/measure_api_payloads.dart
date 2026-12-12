// scripts/measure_api_payloads.dart
//
// Measures identity and Brotli response body bytes, offline gzip size and
// loopback latency. The budgets cover offline gzip size and median latency.
//
// Brotli size is measured from the server's actual compressed response
// (Accept-Encoding: br), since the Dart SDK has no brotli encoder.
//
// Usage: dart run scripts/measure_api_payloads.dart [--calendar] [--server=<binary>] [--port <port>]

import 'dart:async';
import 'dart:convert';
import 'dart:io';

final _http = HttpClient()
  ..connectionTimeout = const Duration(seconds: 15)
  ..autoUncompress = false;

String _kib(int bytes) => (bytes / 1024).toStringAsFixed(2);

String _scriptDir() => File(Platform.script.toFilePath()).parent.path;

Future<HttpClientRequest> _get(
  String url, {
  Map<String, String>? headers,
}) async {
  final req = await _http.getUrl(Uri.parse(url));
  req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
  if (headers != null) {
    headers.forEach(req.headers.set);
  }
  return req;
}

Future<({int status, String body})> _fetchText(
  String url, {
  Map<String, String>? headers,
}) async {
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
  final String runtime;
  _ServerProc(this.process, this.baseUrl, this.dataDir, this.runtime);
}

Future<_ServerProc> startServer(
  String rootDir,
  int port,
  String? server,
) async {
  final candidates = [
    if (server != null)
      File(server).absolute.path
    else ...[
      '$rootDir/dist/Tsundoku-Portable/Tsundoku${Platform.isWindows ? '.exe' : ''}',
      if (Platform.isWindows)
        '$rootDir/MediaTracker.Server/bin/Release/net10.0/win-x64/Tsundoku.dll',
      '$rootDir/MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll',
    ],
  ];
  final binary = candidates
      .where((candidate) => File(candidate).existsSync())
      .firstOrNull;
  if (binary == null)
    throw StateError('Build or publish the Release server first');
  final jit = binary.endsWith('.dll');
  final dataDir = Directory.systemTemp.createTempSync('tsundoku-payload-').path;
  final exe = jit ? 'dotnet' : binary;
  final args = [
    if (jit) binary,
    '--headless',
    '--host',
    '127.0.0.1',
    '--data-dir',
    dataDir,
    '--port',
    '$port',
  ];

  stdout.writeln('[API Payloads] Starting Tsundoku backend on port $port...');
  final proc = await Process.start(
    exe,
    args,
    workingDirectory: File(binary).parent.path,
    environment: {
      'DOTNET_RUNNING_IN_CONTAINER': 'false',
      'ASPNETCORE_ENVIRONMENT': 'Production',
    },
    mode: ProcessStartMode.normal,
  );
  // Drain the pipes so the child never blocks on a full stdout buffer.
  proc.stdout.listen((_) {});
  proc.stderr.listen((_) {});

  final baseUrl = 'http://127.0.0.1:$port';
  const timeoutMs = 60000;
  final sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < timeoutMs) {
    try {
      final res = await _fetchText('$baseUrl/api/media');
      if (res.status == 200) {
        return _ServerProc(
          proc,
          baseUrl,
          dataDir,
          jit ? 'Release CoreCLR' : 'Release NativeAOT',
        );
      }
    } catch (_) {
      // retry
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  await stopServer(proc);
  Directory(dataDir).deleteSync(recursive: true);
  throw StateError(
    'Backend did not become ready at $baseUrl within ${timeoutMs}ms',
  );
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
      '[API Payloads] Database already contains $currentCount items (target: $targetCount).',
    );
    return currentCount;
  }

  final toAdd = targetCount - currentCount;
  stdout.writeln(
    '[API Payloads] Seeding $toAdd additional items to reach $targetCount...',
  );
  const genres = [
    'Action',
    'Adventure',
    'RPG',
    'Sci-Fi',
    'Comedy',
    'Drama',
    'Fantasy',
    'Horror',
    'Cyberpunk',
    'Mystery',
  ];
  const batchSize = 25;
  final fixtureDate = DateTime.now().toUtc();
  final releaseAnchor = DateTime.utc(
    fixtureDate.year,
    fixtureDate.month,
    fixtureDate.day,
  );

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
      final status = i % 4 == 0
          ? 2
          : i % 3 == 0
          ? 1
          : 0;
      final index = currentCount + i + 1;
      final item = <String, Object?>{
        'type': type,
        'title': 'Audit Payload Entity $index',
        'status': status,
        'score': (i % 10) + 1,
        'releaseYear': 1995 + (i % 30),
        'releaseDate': releaseAnchor
            .subtract(Duration(days: i % 60))
            .toIso8601String(),
        'genres':
            '${genres[i % genres.length]}, ${genres[(i + 3) % genres.length]}',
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
    final statuses = await Future.wait(promises);
    if (statuses.any((status) => status < 200 || status >= 300)) {
      throw StateError('Fixture creation failed: $statuses');
    }
  }

  stdout.writeln(
    '[API Payloads] Successfully reached $targetCount media entries.',
  );
  return targetCount;
}

const Map<String, Map<String, int>> BUDGETS = {
  '/api/media': {'maxGzipKiB': 60, 'maxLatencyMs': 80},
  '/api/media?type=game&status=1': {'maxGzipKiB': 50, 'maxLatencyMs': 100},
  '/api/media/stats/advanced': {'maxGzipKiB': 20, 'maxLatencyMs': 100},
  '/api/media/stats/taste-profile': {'maxGzipKiB': 10, 'maxLatencyMs': 100},
  '/api/media/calendar': {'maxGzipKiB': 25, 'maxLatencyMs': 100},
  '/api/history': {'maxGzipKiB': 30, 'maxLatencyMs': 100},
  '/api/lists': {'maxGzipKiB': 15, 'maxLatencyMs': 100},
};

Future<Map<String, Object?>> measureApiPayloads(
  String reportsDir,
  _ServerProc harness, {
  required bool calendarOnly,
}) async {
  var exited = false;
  try {
    final totalItems = await seedToTarget(harness.baseUrl);

    final endpoints = calendarOnly ? ['/api/media/calendar'] : BUDGETS.keys;

    stdout.writeln(
      '\n📡 [API Payloads] Auditing endpoints on ${harness.baseUrl} (Items: $totalItems)...\n',
    );

    final results = <Map<String, Object?>>[];
    var allPassed = true;

    for (final ep in endpoints) {
      final url = '${harness.baseUrl}$ep';
      final budget = BUDGETS[ep] ?? {'maxGzipKiB': 100, 'maxLatencyMs': 200};

      final latencies = <double>[];
      var lastBody = '';
      final rounds = <List<double>>[];
      final warmups = calendarOnly ? 5 : 1;
      for (var round = 0; round < (calendarOnly ? 3 : 1); round++) {
        for (var run = 0; run < warmups; run++) {
          final warmup = await _fetchText(url);
          if (warmup.status != 200)
            throw StateError('$ep warmup returned ${warmup.status}');
        }
        final samples = <double>[];
        for (var run = 0; run < (calendarOnly ? 30 : 3); run++) {
          final sw = Stopwatch()..start();
          final res = await _fetchText(url);
          if (res.status != 200)
            throw StateError('$ep returned ${res.status} during sampling');
          samples.add(sw.elapsedMicroseconds / 1000.0);
          lastBody = res.body;
        }
        rounds.add(samples);
        latencies.addAll(samples);
      }
      latencies.sort();
      double percentile(List<double> sorted, double percentile) =>
          sorted[(sorted.length * percentile).ceil() - 1];
      double median(List<double> sorted) =>
          (sorted[(sorted.length - 1) ~/ 2] + sorted[sorted.length ~/ 2]) / 2;
      final medianLatencyMs = median(latencies);

      final rawBytes = utf8.encode(lastBody);
      final gzipBytes = gzip.encode(rawBytes);

      // Brotli: ask the server for its real brotli-compressed response.
      final req = await _get(url, headers: {'Accept-Encoding': 'br'});
      final response = await req.close();
      final bytes = await response.fold<int>(
        0,
        (size, chunk) => size + chunk.length,
      );
      if (response.statusCode != 200) {
        throw StateError(
          '$ep returned ${response.statusCode} during Brotli probe',
        );
      }
      final encoding = response.headers.value(
        HttpHeaders.contentEncodingHeader,
      );
      final brotliBytes = encoding?.toLowerCase() == 'br' ? bytes : null;

      final savingsRatioPercent = rawBytes.isNotEmpty
          ? double.parse(
              ((1 - gzipBytes.length / rawBytes.length) * 100).toStringAsFixed(
                1,
              ),
            )
          : null;
      final gzipPassed = gzipBytes.length <= 1024 * budget['maxGzipKiB']!;
      final latencyPassed = medianLatencyMs <= budget['maxLatencyMs']!;
      final roundMedians = [
        for (final samples in rounds) median([...samples]..sort()),
      ];
      final passed =
          gzipPassed &&
          latencyPassed &&
          roundMedians.every((value) => value <= budget['maxLatencyMs']!);

      if (!passed) allPassed = false;

      results.add({
        'endpoint': ep,
        'method': 'GET',
        'status': 200,
        'rawBytes': rawBytes.length,
        'gzipBytes': gzipBytes.length,
        'brotliBytes': brotliBytes,
        'savingsRatioPercent': savingsRatioPercent,
        'medianLatencyMs': medianLatencyMs,
        if (calendarOnly) ...{
          'warmupsPerRound': warmups,
          'roundMediansMs': roundMedians,
          'roundSamplesMs': rounds,
          'nearestRankP95Ms': percentile(latencies, 0.95),
          'nearestRankP99Ms': percentile(latencies, 0.99),
        },
        'samples': latencies,
        'budget': budget,
        'passed': passed,
      });

      final statusBadge = passed ? '✅ PASS' : '❌ FAIL';
      stdout.writeln(
        '  $statusBadge ${ep.padRight(32)} | Identity: ${rawBytes.length} B | Offline gzip: ${gzipBytes.length} B | Brotli: ${brotliBytes == null ? 'unavailable' : '$brotliBytes B'} | Median: $medianLatencyMs ms',
      );
    }

    int totalBytes(String key) =>
        results.fold(0, (sum, result) => sum + (result[key] as int));
    final totalRawBytes = totalBytes('rawBytes');
    final totalGzipBytes = totalBytes('gzipBytes');
    final totalBrotliBytes =
        results.every((result) => result['brotliBytes'] != null)
        ? totalBytes('brotliBytes')
        : null;
    final meanOfEndpointMediansMs = double.parse(
      (results.fold<double>(0, (s, r) => s + (r['medianLatencyMs'] as double)) /
              results.length)
          .toStringAsFixed(1),
    );

    final report = <String, Object?>{
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'serverUrl': harness.baseUrl,
      'runtime': harness.runtime,
      'totalItems': totalItems,
      'endpoints': results,
      'summary': {
        'totalRawBytes': totalRawBytes,
        'totalOfflineGzipBytes': totalGzipBytes,
        'totalBrotliBytes': totalBrotliBytes,
        'meanOfEndpointMediansMs': meanOfEndpointMediansMs,
        'note':
            'Gzip is an offline encoding of the identity body. Brotli is the server-side response size (Accept-Encoding: br); '
            'null when the server did not answer with brotli.',
      },
      'passed': allPassed,
    };

    final outPath =
        '$reportsDir/${calendarOnly ? 'calendar' : 'api'}-payloads.json';

    // Copy the fixture only after successful shutdown and checkpoint.
    final req = await _http.postUrl(
      Uri.parse('${harness.baseUrl}/api/system/shutdown'),
    );
    final response = await req.close();
    await response.drain<void>();
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw StateError('Shutdown returned ${response.statusCode}');
    }
    final code = await harness.process.exitCode.timeout(
      const Duration(seconds: 15),
    );
    exited = true;
    if (code != 0) {
      throw StateError('Server exited unsuccessfully');
    }
    final source = File('${harness.dataDir}/tracker.db');
    final wal = File('${source.path}-wal');
    if (wal.existsSync() && wal.lengthSync() > 0)
      throw StateError('Fixture WAL was not checkpointed');
    if (!calendarOnly) source.copySync('$reportsDir/tracker.db');
    File(outPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );

    stdout.writeln(
      '\n[API Payloads] Identity ${_kib(totalRawBytes)} KiB, offline gzip ${_kib(totalGzipBytes)} KiB, mean of endpoint medians $meanOfEndpointMediansMs ms',
    );
    return report;
  } finally {
    if (!exited) await stopServer(harness.process);
    Directory(harness.dataDir).deleteSync(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  final scriptDir = _scriptDir();
  final rootDir = Directory('$scriptDir/..').absolute.path;
  final reportsDir = '$rootDir/reports';
  Directory(reportsDir).createSync(recursive: true);

  var port = 0;
  var calendarOnly = false;
  String? server;
  for (var i = 0; i < args.length; i++) {
    if ((args[i] == '--port' || args[i] == '-p') && i + 1 < args.length) {
      port = int.tryParse(args[++i]) ?? port;
    } else if (args[i].startsWith('--port=')) {
      port = int.tryParse(args[i].split('=')[1]) ?? port;
    } else if (args[i] == '--calendar') {
      calendarOnly = true;
    } else if (args[i].startsWith('--server=')) {
      server = args[i].substring('--server='.length);
    } else {
      stderr.writeln('Unrecognized argument: ${args[i]}');
      exitCode = 2;
      return;
    }
  }

  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
  port = socket.port;
  await socket.close();
  try {
    final harness = await startServer(rootDir, port, server);
    final report = await measureApiPayloads(
      reportsDir,
      harness,
      calendarOnly: calendarOnly,
    );
    if (report['passed'] != true) {
      exitCode = 1;
    }
  } catch (err) {
    stderr.writeln('❌ API Payload measurement failed: $err');
    exitCode = 1;
  } finally {
    _http.close(force: true);
  }
}
