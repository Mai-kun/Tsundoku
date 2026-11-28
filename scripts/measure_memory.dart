// scripts/measure_memory.dart
//
// Memory benchmark: boots a throwaway Tsundoku server, walks it through
// cold idle -> stress load -> hibernation (POST /api/system/trim-memory)
// and reports RSS / GC heap at each stage, both as a console table and as
// reports/memory-benchmark.json.
//
// Usage: dart run scripts/measure_memory.dart [--keep]
//   --keep  keep the temporary server data dir for inspection

import 'dart:async';
import 'dart:convert';
import 'dart:io';

final _http = HttpClient()..connectionTimeout = const Duration(seconds: 2);

final String _rootDir =
    Directory('${File(Platform.script.toFilePath()).parent.path}/..').absolute.path;
final String _reportsDir = '$_rootDir/reports';

Future<void> _sleep(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

/// Finds the server to measure. The published NativeAOT binary is the real desktop artifact and
/// has a completely different RSS profile (no JIT, no CoreCLR runtime), so it is preferred; the
/// framework-dependent DLL is the dev-mode fallback.
({String file, List<String> argv})? findServerBinary() {
  final candidates = [
    (file: '$_rootDir/dist/Tsundoku-Portable/Tsundoku.exe', argv: <String>[]),
    (file: '$_rootDir/dist/Tsundoku-Portable/Tsundoku', argv: <String>[]),
    (file: '$_rootDir/MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll', argv: <String>[]),
    (file: '$_rootDir/MediaTracker.Server/bin/Debug/net10.0/Tsundoku.dll', argv: <String>[]),
  ];
  for (final candidate in candidates) {
    if (File(candidate.file).existsSync()) return candidate;
  }
  return null;
}

Future<int> findFreePort() async {
  final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = srv.port;
  await srv.close();
  return port;
}

Future<void> waitForServer(String url, [int timeoutMs = 60000]) async {
  final sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < timeoutMs) {
    try {
      final req = await _http.getUrl(Uri.parse('$url/api/media'));
      final res = await req.close().timeout(const Duration(milliseconds: 1500));
      await res.drain<void>();
      if (res.statusCode >= 200 && res.statusCode < 500) return;
    } catch (_) {
      // not up yet
    }
    await _sleep(500);
  }
  throw StateError('Server did not become healthy at $url within ${timeoutMs}ms');
}

/// RSS of the process in MB: /proc on Linux, ps on macOS, PowerShell on Windows.
double? readRssMb(int pid) {
  try {
    if (Platform.isLinux) {
      final status = File('/proc/$pid/status').readAsStringSync();
      final match = RegExp(r'VmRSS:\s+(\d+)\s+kB').firstMatch(status);
      if (match != null) {
        final kb = double.parse(match.group(1)!);
        return (kb / 1024 * 10).round() / 10;
      }
    } else if (Platform.isMacOS) {
      final out =
          Process.runSync('ps', ['-o', 'rss=', '-p', '$pid']).stdout.toString().trim();
      final kb = double.tryParse(out);
      if (kb != null) return (kb / 1024 * 10).round() / 10;
    } else if (Platform.isWindows) {
      final out = Process.runSync('powershell', [
        '-NoProfile',
        '-Command',
        '(Get-Process -Id $pid -ErrorAction Stop).WorkingSet64',
      ]);
      final bytes = double.tryParse(out.stdout.toString().trim());
      if (bytes != null) return (bytes / 1024 / 1024 * 10).round() / 10;
    }
  } catch (_) {
    // process gone
  }
  return null;
}

/// GC heap + working set straight from the server itself.
Future<Map<String, dynamic>> readServerMemory(String baseUrl) async {
  final req = await _http.postUrl(Uri.parse('$baseUrl/api/system/trim-memory'));
  final res = await req.close();
  final body = await utf8.decodeStream(res);
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw StateError('trim-memory answered ${res.statusCode}');
  }
  return jsonDecode(body) as Map<String, dynamic>;
}

/// Seeds N lightweight rows so the list/stats queries have real payload to chew on.
Future<void> seedItems(String baseUrl, int count) async {
  const types = ['movie', 'tvshow', 'anime', 'manga', 'book', 'game'];
  const batchSize = 50;
  for (var offset = 0; offset < count; offset += batchSize) {
    final promises = <Future<void>>[];
    for (var i = offset; i < (offset + batchSize > count ? count : offset + batchSize); i++) {
      final type = types[i % types.length];
      promises.add(() async {
        final req = await _http.postUrl(Uri.parse('$baseUrl/api/media'));
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        req.add(utf8.encode(jsonEncode({
          'type': type,
          'title': 'Memory Bench Item $i: $type',
          'status': i % 5,
          'score': i % 10,
          if (type == 'book' || type == 'manga') 'author': 'Author $i',
          if (type == 'manga') 'totalChapters': 120,
          if (type == 'book') 'totalPages': 350,
          if (type == 'movie') 'durationMinutes': 110,
          if (type == 'game') 'platform': 'PC',
          'description':
              'Synthetic description row $i for the memory benchmark. ' * 8,
        })));
        final res = await req.close();
        await res.drain<void>();
      }());
    }
    await Future.wait(promises);
  }
}

/// Concurrent mixed load: big list reads, stats, offline search.
Future<int> stress(String baseUrl, [int seconds = 8]) async {
  const endpoints = [
    '/api/media',
    '/api/media?type=manga',
    '/api/media/stats/advanced',
    '/api/media/stats/taste-profile',
    '/api/lists',
    '/api/media/calendar',
    '/api/external/search?type=all&query=NORAGAMI%20STRESS%20PROBE',
  ];
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  var requests = 0;
  while (DateTime.now().isBefore(deadline)) {
    await Future.wait(endpoints.map((endpoint) async {
      try {
        final req = await _http.getUrl(Uri.parse('$baseUrl$endpoint'));
        final res = await req.close();
        await res.drain<void>();
      } catch (_) {
        // ignore individual failures under load
      }
    }));
    requests += endpoints.length;
  }
  return requests;
}

String mb(double? value) => (value == null) ? 'n/a' : '$value МБ';

void printTable(List<Map<String, Object?>> rows) {
  const width0 = 22, width1 = 13, width2 = 13;
  final row = (List<String> cells) =>
      '│ ${cells[0].padRight(width0)} │ ${cells[1].padLeft(width1)} │ ${cells[2].padLeft(width2)} │';
  final divider = (String left, String mid, String right) =>
      '$left${'─' * (width0 + 2)}$mid${'─' * (width1 + 2)}$mid${'─' * (width2 + 2)}$right';

  stdout.writeln(divider('┌', '┬', '┐'));
  stdout.writeln(row(['Состояние', 'RSS (МБ)', 'GC Heap (МБ)']));
  stdout.writeln(divider('├', '┼', '┤'));
  for (final entry in rows) {
    stdout.writeln(row([
      '${entry['label']}',
      '${entry['rss'] ?? 'n/a'}',
      '${entry['gc'] ?? 'n/a'}',
    ]));
  }
  stdout.writeln(divider('└', '┴', '┘'));
}

Future<void> main(List<String> scriptArgs) async {
  final keepData = scriptArgs.contains('--keep');
  final server = findServerBinary();
  if (server == null) {
    stderr.writeln(
        'Server binary not found. Run: dotnet publish MediaTracker.Server -c Release -r win-x64');
    exit(1);
  }
  final isNative = !server.file.endsWith('.dll');

  final port = await findFreePort();
  final dataDir = Directory.systemTemp.createTempSync('tsundoku-membench-');
  final baseUrl = 'http://127.0.0.1:$port';

  stdout.writeln(
      'Starting MediaTracker.Server on port $port (data: ${dataDir.path}, '
      '${isNative ? "NativeAOT binary" : "JIT dll"})...');
  final serverProc = await Process.start(
    isNative ? server.file : 'dotnet',
    [...(isNative ? <String>[] : [server.file]), '--headless', '--port', '$port', '--data-dir', dataDir.path],
    workingDirectory: '$_rootDir/MediaTracker.Server',
    mode: ProcessStartMode.normal,
    environment: {
      'ASPNETCORE_ENVIRONMENT': 'Production',
      // Same glibc arena caps the real AppRun exports; without them the measured RSS is
      // not representative of the shipped desktop binary.
      'MALLOC_ARENA_MAX': '2',
      'MALLOC_TRIM_THRESHOLD_': '131072',
    },
  );
  // Drain the pipes: without listeners the child blocks once its stdout
  // buffer fills (the Node original attached empty handlers for this).
  serverProc.stdout.listen((_) {});
  serverProc.stderr.listen((_) {});

  final result = <String, Object?>{
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'platform': '${Platform.operatingSystem}/${Platform.operatingSystemVersion}',
    'binary': isNative ? 'NativeAOT' : 'JIT dll',
    'pid': serverProc.pid,
    'stages': <String, Object?>{},
  };

  try {
    await waitForServer(baseUrl);

    // ── 1. Старт (Cold Idle) ────────────────────────────────────────────────
    // 4s: the server runs its own post-startup baseline trim 3s after ApplicationStarted, so
    // sampling at 2s measured the pre-trim peak and Cold Idle could never show the new floor.
    await _sleep(4000);
    var rss = readRssMb(serverProc.pid);
    var mem = await readServerMemory(baseUrl);
    final after = mem['after'] as Map<String, dynamic>? ?? {};
    (result['stages'] as Map<String, Object?>)['coldIdle'] = {
      'rssMb': rss,
      'gcHeapMb': after['gcHeapMb'],
      'workingSetMb': after['workingSetMb'],
    };
    stdout.writeln('Старт: RSS ${mb(rss)}, GC heap ${mb((after['gcHeapMb'] as num?)?.toDouble())}');

    // ── 2. Нагрузка (Stress) ────────────────────────────────────────────────
    stdout.writeln('Seeding 500 items...');
    await seedItems(baseUrl, 500);
    stdout.writeln('Stress load for 10s...');
    final requests = await stress(baseUrl, 10);
    rss = readRssMb(serverProc.pid);
    mem = await readServerMemory(baseUrl);
    final before = mem['before'] as Map<String, dynamic>? ?? {};
    result['stressRequests'] = requests;
    (result['stages'] as Map<String, Object?>)['peakLoad'] = {
      'rssMb': rss,
      'gcHeapMb': before['gcHeapMb'],
      'workingSetMb': before['workingSetMb'],
    };
    stdout.writeln('Нагрузка ($requests req): RSS ${mb(rss)}, GC heap ${mb((before['gcHeapMb'] as num?)?.toDouble())}');

    // ── 3. Режим сна (Sleep) — trim уже выполнен запросом выше ─────────────
    // Второй проход с паузой: часть страниц ядро возвращает с задержкой (madvise/finalizers),
    // поэтому фиксируем дно, а не первый после трима замер.
    await _sleep(2500);
    mem = await readServerMemory(baseUrl);
    final after2 = mem['after'] as Map<String, dynamic>? ?? {};
    rss = readRssMb(serverProc.pid);
    (result['stages'] as Map<String, Object?>)['sleepMode'] = {
      'rssMb': rss,
      'gcHeapMb': after2['gcHeapMb'],
      'workingSetMb': after2['workingSetMb'],
    };
    stdout.writeln('Сон: RSS ${mb(rss)}, GC heap ${mb((after2['gcHeapMb'] as num?)?.toDouble())}');

    // ── 4. Мгновенность ответа после сна ───────────────────────────────────
    final sw = Stopwatch()..start();
    final listReq = await _http.getUrl(Uri.parse('$baseUrl/api/media'));
    final list = await listReq.close();
    await utf8.decodeStream(list);
    result['firstRequestAfterSleepMs'] = sw.elapsedMilliseconds;

    final freed = {
      'workingSetMb': mem['freedWorkingSetMb'],
      'gcHeapMb': mem['freedGcHeapMb'],
    };
    final stages = result['stages'] as Map<String, Object?>;
    final coldIdle = stages['coldIdle'] as Map<String, Object?>;
    final peakLoad = stages['peakLoad'] as Map<String, Object?>;
    final sleepMode = stages['sleepMode'] as Map<String, Object?>;
    printTable([
      {
        'label': 'Старт (Cold Idle)',
        'rss': coldIdle['rssMb'],
        'gc': coldIdle['gcHeapMb'],
      },
      {
        'label': 'Нагрузка (Stress)',
        'rss': peakLoad['rssMb'],
        'gc': peakLoad['gcHeapMb'],
      },
      {
        'label': 'Режим сна (Sleep)',
        'rss': sleepMode['rssMb'],
        'gc': sleepMode['gcHeapMb'],
      },
    ]);
    stdout.writeln(
        '\nОсвобождено тримом: working set ${mb((freed['workingSetMb'] as num?)?.toDouble())}, GC heap ${mb((freed['gcHeapMb'] as num?)?.toDouble())}. '
        'Первый запрос после сна: ${result['firstRequestAfterSleepMs']} мс.');

    final reportPath = '$_reportsDir/memory-benchmark.json';
    File(reportPath).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(result),
        encoding: utf8);
    stdout.writeln('\nОтчёт: $reportPath');
  } finally {
    // stop server (graceful attempt, then tree-kill on Windows)
    if (Platform.isWindows) {
      await Process.run('taskkill', ['/PID', '${serverProc.pid}', '/T', '/F']);
    } else {
      serverProc.kill();
    }
    try {
      await serverProc.exitCode.timeout(const Duration(milliseconds: 1500));
    } on TimeoutException {
      serverProc.kill();
    }
    if (!keepData) {
      try {
        dataDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}
