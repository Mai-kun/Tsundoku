// Server-only process memory and startup, with an isolated synthetic fixture.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

final _root = File(Platform.script.toFilePath()).parent.parent.path;
final _http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
const _mib = 1024 * 1024;

Future<({int status, String body})> _request(
  String url, {
  Object? payload,
  String method = 'GET',
}) async {
  final req = await _http.openUrl(method, Uri.parse(url));
  if (payload != null) {
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(payload));
  }
  final res = await req.close().timeout(const Duration(seconds: 15));
  final body = await utf8
      .decodeStream(res)
      .timeout(const Duration(seconds: 15));
  return (status: res.statusCode, body: body);
}

Future<Map<String, num?>> _snapshot(int pid) async {
  if (Platform.isWindows) {
    final res = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      '\$p=Get-Process -Id $pid -ErrorAction Stop; "\$(\$p.WorkingSet64),\$(\$p.PrivateMemorySize64)"',
    ]);
    if (res.exitCode != 0)
      throw StateError('Cannot sample server process: ${res.stderr}');
    final bytes = '${res.stdout}'.trim().split(',').map(int.parse).toList();
    return {
      'workingSetMiB': bytes[0] / _mib,
      'privateCommittedMiB': bytes[1] / _mib,
    };
  }
  if (Platform.isLinux) {
    final status = await File('/proc/$pid/status').readAsString();
    final rss = int.parse(RegExp(r'VmRSS:\s+(\d+)').firstMatch(status)![1]!);
    final rollup = File('/proc/$pid/smaps_rollup');
    int? privateKb;
    try {
      final maps = await rollup.readAsString();
      privateKb = RegExp(r'Private_(?:Clean|Dirty):\s+(\d+)')
          .allMatches(maps)
          .fold<int>(0, (total, match) => total + int.parse(match[1]!));
    } on FileSystemException {
      // Some kernels and sandboxes do not expose this per-process file.
    }
    return {
      'workingSetMiB': rss / 1024,
      'privateResidentMiB': privateKb == null ? null : privateKb / 1024,
    };
  }
  final res = await Process.run('ps', ['-o', 'rss=', '-p', '$pid']);
  if (res.exitCode != 0) throw StateError('Cannot sample server process');
  return {'workingSetMiB': int.parse('${res.stdout}'.trim()) / 1024};
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty)
    throw ArgumentError('Usage: dart run scripts/measure_memory.dart');
  final candidates = [
    '$_root/dist/Tsundoku-Portable/Tsundoku${Platform.isWindows ? '.exe' : ''}',
    if (Platform.isWindows)
      '$_root/MediaTracker.Server/bin/Release/net10.0/win-x64/Tsundoku.dll',
    '$_root/MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll',
  ];
  final binary = candidates
      .where((file) => File(file).existsSync())
      .firstOrNull;
  if (binary == null)
    throw StateError('Build or publish the Release server first');
  final jit = binary.endsWith('.dll');
  final data = Directory.systemTemp.createTempSync('tsundoku-memory-');
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  final url = 'http://127.0.0.1:$port';
  Process? server;
  try {
    final start = Stopwatch()..start();
    server = await Process.start(
      jit ? 'dotnet' : binary,
      [
        if (jit) binary,
        '--headless',
        '--host',
        '127.0.0.1',
        '--port',
        '$port',
        '--data-dir',
        data.path,
      ],
      workingDirectory: File(binary).parent.path,
      environment: {
        'DOTNET_RUNNING_IN_CONTAINER': 'false',
        'ASPNETCORE_ENVIRONMENT': 'Production',
      },
    );
    server.stdout.listen((_) {});
    server.stderr.listen((_) {});
    var ready = false;
    while (start.elapsed < const Duration(seconds: 60)) {
      try {
        if ((await _request('$url/api/media?limit=1')).status == 200) {
          ready = true;
          break;
        }
      } on SocketException {
        // Retry while the isolated process boots.
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!ready) throw StateError('Server did not return 200 during startup');
    start.stop();
    await Future<void>.delayed(const Duration(seconds: 4));
    final idle = await _snapshot(server.pid);
    const count = 500;
    for (var index = 0; index < count; index++) {
      final response = await _request(
        '$url/api/media',
        method: 'POST',
        payload: {
          'type': ['movie', 'tvshow', 'manga', 'book', 'game'][index % 5],
          'title': 'Synthetic memory item $index',
          'status': index % 5,
          if (index % 5 == 3) 'author': 'Synthetic author',
          if (index % 5 == 4) 'platform': 'PC',
        },
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(
          'Fixture creation failed: HTTP ${response.status}: ${response.body}',
        );
      }
    }
    const endpoints = [
      '/api/media',
      '/api/media?type=manga',
      '/api/media/stats/advanced',
      '/api/media/stats/taste-profile',
      '/api/lists',
    ];
    final active = <Map<String, num?>>[];
    final load = Stopwatch()..start();
    var successful = 0;
    var failed = 0;
    await Future.wait([
      for (final endpoint in endpoints)
        () async {
          while (load.elapsed < const Duration(seconds: 10)) {
            try {
              if ((await _request('$url$endpoint')).status == 200) {
                successful++;
              } else {
                failed++;
              }
            } catch (_) {
              failed++;
            }
          }
        }(),
      () async {
        while (load.elapsed < const Duration(seconds: 10)) {
          active.add(await _snapshot(server!.pid));
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }(),
    ]);
    final postLoad = await _snapshot(server.pid);
    final trim = await _request('$url/api/system/trim-memory', method: 'POST');
    if (trim.status != 200)
      throw StateError('Memory trim returned HTTP ${trim.status}');
    await Future<void>.delayed(const Duration(seconds: 2));
    final afterTrim = await _snapshot(server.pid);
    final shutdown = await _request('$url/api/system/shutdown', method: 'POST');
    if (shutdown.status < 200 ||
        shutdown.status >= 300 ||
        await server.exitCode.timeout(const Duration(seconds: 15)) != 0) {
      throw StateError('Server shutdown failed');
    }
    final report = {
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'scope': 'server process only',
      'binary': binary,
      'runtime': jit ? 'Release CoreCLR' : 'Release NativeAOT',
      'platform': Platform.operatingSystemVersion,
      'freshProcessEmptyFixtureReadyMs': start.elapsedMilliseconds,
      'initialIdleAfter4Seconds': idle,
      'successfulRequests': successful,
      'failedRequests': failed,
      'fixtureRows': count,
      'activeSamples': active,
      'postLoadBeforeTrim': postLoad,
      'afterTrimAfter2Seconds': afterTrim,
      'serverTrimSnapshots': jsonDecode(trim.body),
      'passed': successful > 0 && failed == 0 && active.isNotEmpty,
    };
    final reports = Directory('$_root/reports')..createSync(recursive: true);
    final file = File('${reports.path}/memory-benchmark.json');
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    stdout.writeln('Memory evidence: ${file.path}');
    if (report['passed'] != true) exitCode = 1;
  } finally {
    if (server != null) {
      server.kill();
      await server.exitCode.timeout(const Duration(seconds: 10));
    }
    _http.close(force: true);
    data.deleteSync(recursive: true);
  }
}
