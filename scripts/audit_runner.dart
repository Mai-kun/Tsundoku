// scripts/audit_runner.dart
//
// Cross-platform task orchestrator with checksum-based caching for C# benchmarks
// and profiling. The Svelte/mediatracker-ui npm checks are retired; the frontend
// phases now drive the Flutter app (tsundoku-flutter).
// Commands: fix | test | security | audit | visual | visual:approve | report
//
// Usage: dart run scripts/audit_runner.dart [command] [--with-ai]

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

final String rootDir =
    Directory('${File(Platform.script.toFilePath()).parent.path}/..').absolute.path;
final String reportsDir = '$rootDir/reports';
final String manifestPath = '$reportsDir/.cache-manifest.json';

// ---------------------------------------------------------------------------
// Pure-Dart SHA-256 (no package:crypto available without a pubspec)
// ---------------------------------------------------------------------------

const List<int> _k = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xFFFFFFFF;

/// Computes SHA-256 of [data] and returns the lowercase hex digest.
String sha256Hex(List<int> data) {
  var h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
  var h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;

  final bitLen = data.length * 8;
  final padded = <int>[...data, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  for (var i = 7; i >= 0; i--) {
    padded.add((bitLen >> (i * 8)) & 0xFF);
  }

  final w = List<int>.filled(64, 0);
  for (var chunkStart = 0; chunkStart < padded.length; chunkStart += 64) {
    for (var t = 0; t < 16; t++) {
      final i = chunkStart + t * 4;
      w[t] = (padded[i] << 24) | (padded[i + 1] << 16) | (padded[i + 2] << 8) | padded[i + 3];
    }
    for (var t = 16; t < 64; t++) {
      final s0 = _rotr(w[t - 15], 7) ^ _rotr(w[t - 15], 18) ^ (w[t - 15] >> 3);
      final s1 = _rotr(w[t - 2], 17) ^ _rotr(w[t - 2], 19) ^ (w[t - 2] >> 10);
      w[t] = (w[t - 16] + s0 + w[t - 7] + s1) & 0xFFFFFFFF;
    }

    var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, hh = h7;
    for (var t = 0; t < 64; t++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
      final temp1 = (hh + s1 + ch + _k[t] + w[t]) & 0xFFFFFFFF;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xFFFFFFFF;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xFFFFFFFF;
    }

    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
    h5 = (h5 + f) & 0xFFFFFFFF;
    h6 = (h6 + g) & 0xFFFFFFFF;
    h7 = (h7 + hh) & 0xFFFFFFFF;
  }

  final digest = StringBuffer();
  for (final h in [h0, h1, h2, h3, h4, h5, h6, h7]) {
    digest.write(h.toRadixString(16).padLeft(8, '0'));
  }
  return digest.toString();
}

// ---------------------------------------------------------------------------
// Orchestration helpers
// ---------------------------------------------------------------------------

Future<void> run(String command, List<String> args, {bool shell = false, String? cwd}) async {
  final displayCmd = '$command ${args.join(' ')}';
  stdout.writeln('\n🚀 [run] $displayCmd');
  final startTime = DateTime.now();
  final proc = await Process.start(command, args,
      workingDirectory: cwd ?? rootDir,
      runInShell: shell,
      mode: ProcessStartMode.inheritStdio);
  final status = await proc.exitCode;
  final duration =
      (DateTime.now().difference(startTime).inMilliseconds / 1000).toStringAsFixed(2);
  if (status != 0) {
    stderr.writeln(
        '❌ [fail] Command failed with exit code $status (${duration}s): $displayCmd');
    exit(status == 0 ? 1 : status);
  }
  stdout.writeln('✅ [done] Finished in ${duration}s: $displayCmd');
}

Future<void> runAsync(String command, List<String> args,
    {bool shell = false, String? cwd}) async {
  final displayCmd = '$command ${args.join(' ')}';
  final startTime = DateTime.now();
  final res = await Process.run(command, args,
      workingDirectory: cwd ?? rootDir,
      runInShell: shell,
      stdoutEncoding: utf8,
      stderrEncoding: utf8);
  final output = '${res.stdout}${res.stderr}';
  final duration =
      (DateTime.now().difference(startTime).inMilliseconds / 1000).toStringAsFixed(2);
  if (res.exitCode == 0) {
    stdout.writeln('  ✅ [parallel] $displayCmd (${duration}s)');
    return;
  }
  stderr.writeln('  ❌ [parallel-fail] $displayCmd (${duration}s):\n$output');
  throw StateError('Command failed with code ${res.exitCode}: $displayCmd');
}

String getCsharpChecksum() {
  final dirs = [
    '$rootDir/MediaTracker.Server',
    '$rootDir/MediaTracker.Benchmarks',
  ];

  final files = <String>[];
  void scan(String dir) {
    final d = Directory(dir);
    if (!d.existsSync()) return;
    for (final ent in d.listSync()) {
      final name = ent.path.split(RegExp(r'[/\\]')).last;
      if (name == 'bin' || name == 'obj' || name == '.git') continue;
      if (ent is Directory) {
        scan(ent.path);
      } else if (name.endsWith('.cs') || name.endsWith('.csproj')) {
        files.add(ent.path);
      }
    }
  }

  for (final d in dirs) {
    scan(d);
  }
  files.sort();

  final hashInput = BytesBuilder();
  final rootPrefix = rootDir.replaceAll('\\', '/');
  for (final f in files) {
    final rel = f.replaceAll('\\', '/').replaceFirst('$rootPrefix/', '');
    hashInput.add(utf8.encode(rel));
    hashInput.add(File(f).readAsBytesSync());
  }
  return sha256Hex(hashInput.takeBytes());
}

Map<String, dynamic> loadCacheManifest() {
  final f = File(manifestPath);
  if (!f.existsSync()) return {};
  try {
    return jsonDecode(f.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
  } catch (_) {
    return {};
  }
}

void saveCacheManifest(Map<String, dynamic> manifest) {
  File(manifestPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(manifest),
      encoding: utf8);
}

// ---------------------------------------------------------------------------
// Commands
// ---------------------------------------------------------------------------

Future<void> cmdFix() async {
  stdout.writeln('\n▶ Запуск быстрого контура автофикса и статических проверок...');

  // 0. Micro-optimization code smells auto-fix (C# + Flutter)
  await run('dart', ['run', 'scripts/inspect_code_smells.dart', '--fix'], shell: true);

  // 1. Flutter format fix
  await run('dart', ['format', 'lib', 'test'], cwd: '$rootDir/tsundoku-flutter');

  // 2. C# checks with checksum caching
  final csharpHash = getCsharpChecksum();
  final manifest = loadCacheManifest();

  Future<void> selfcheck() => run(
      'dotnet',
      [
        'run',
        '--project',
        'MediaTracker.Server/MediaTracker.Server.csproj',
        '--no-build',
        '--',
        '--selfcheck',
      ],
      shell: false);

  if (manifest['csharpFixChecksum'] != csharpHash) {
    final formatCheck = await Process.run('dotnet', ['format', '--verify-no-changes'],
        workingDirectory: rootDir);
    if (formatCheck.exitCode != 0) {
      stdout.writeln('⚠️ Formatting changes needed, running dotnet format...');
      await run('dotnet', ['format']);
    }
    await selfcheck();
    manifest['csharpFixChecksum'] = csharpHash;
    saveCacheManifest(manifest);
  } else {
    stdout.writeln('⚡ [CACHE HIT] C# код не менялся. Быстрый selfcheck без пересборки...');
    await selfcheck();
  }

  // 3. Parallel execution of the independent static checks
  stdout.writeln('\n🚀 [parallel] Запуск статических проверок Flutter параллельно...');
  final pStart = DateTime.now();
  try {
    await Future.wait(<Future<void>>[
      runAsync('flutter', ['analyze'], shell: true, cwd: '$rootDir/tsundoku-flutter'),
      runAsync('dart', ['format', '--output=none', '--set-exit-if-changed', 'lib', 'test'],
          cwd: '$rootDir/tsundoku-flutter'),
    ]);
    final pDur =
        (DateTime.now().difference(pStart).inMilliseconds / 1000).toStringAsFixed(2);
    stdout.writeln('✨ [parallel-done] Все статические проверки Flutter завершены за $pDur');
  } catch (err) {
    stderr.writeln('❌ Ошибка в параллельных проверках: $err');
    exit(1);
  }
}

Future<void> cmdTest() async {
  stdout.writeln('\n▶ Запуск тестового контура бэкенда и фронтенда с покрытием...');
  // 1. C# unit & integration tests with coverlet
  await run('dotnet', [
    'test',
    'MediaTracker.Tests/MediaTracker.Tests.csproj',
    '--settings',
    'MediaTracker.Tests/coverlet.runsettings',
    '--collect:XPlat Code Coverage',
    '--results-directory',
    './reports/coverage',
  ]);
  await run('dart', ['run', 'scripts/parse_backend_coverage.dart'], shell: true);

  // 2. Flutter unit tests with coverage
  await run('flutter', ['test', '--coverage'], shell: true, cwd: '$rootDir/tsundoku-flutter');
  await run('dart', ['run', 'scripts/parse_frontend_coverage.dart'], shell: true);
}

Future<void> cmdSecurity() async {
  stdout.writeln('\n▶ Запуск контура аудита безопасности (NuGet, Flutter deps, Secrets)...');
  await run('dart', ['run', 'scripts/security_audit.dart'], shell: true);
}

Future<void> cmdAudit(bool withAi) async {
  stdout.writeln('\n▶ Запуск полного автономного комбайна аудита...');

  if (withAi) {
    await run('dart', ['run', 'scripts/ai_ui_review.dart'], shell: true);
  }

  // 1. Fast checks
  await run('dart', ['run', 'scripts/audit_runner.dart', 'fix'], shell: true);

  // 2. Micro-optimizations code smells inspection
  await run('dart', ['run', 'scripts/inspect_code_smells.dart'], shell: true);

  // 3. Animation audit (Flutter widgets, replaces the retired browser suite)
  await run('dart', ['run', 'scripts/audit_animations.dart'], shell: true);

  // 4. Security audit (NuGet, Flutter deps, Secrets)
  await run('dart', ['run', 'scripts/security_audit.dart'], shell: true);

  // 5. Network API wire payload & compression measurement (500 items)
  await run('dart', ['run', 'scripts/measure_api_payloads.dart'], shell: true);

  // 6. SQLite health & fragmentation inspection
  await run('dart', ['run', 'scripts/inspect_sqlite_health.dart'], shell: true);

  // 7. Checksum check for C# benchmarks and macroprofiling
  final csharpHash = getCsharpChecksum();
  final manifest = loadCacheManifest();
  final cachedHash = manifest['csharpChecksum'];

  final benchmarksExist =
      File('$reportsDir/benchmarks-summary.json').existsSync() &&
          File('$reportsDir/sqlite-query-plans.json').existsSync();
  final backendProfileExists =
      File('$reportsDir/backend-profile-summary.json').existsSync();

  if (benchmarksExist && cachedHash == csharpHash) {
    stdout.writeln(
        '\n⚡ [CACHE HIT] C# код не менялся (SHA-256: ${csharpHash.substring(0, 12)}). Пропускаем BenchmarkDotNet & SQLite план.');
  } else {
    stdout.writeln(
        '\n🔨 [CACHE MISS] Изменение в C# или отчеты отсутствуют. Запуск BenchmarkDotNet...');
    await run('dart', ['run', 'scripts/run_benchmarks.dart'], shell: true);
    manifest['benchmarksGeneratedAt'] = DateTime.now().toUtc().toIso8601String();
  }

  if (backendProfileExists && cachedHash == csharpHash) {
    stdout.writeln(
        '\n⚡ [CACHE HIT] C# код не менялся (SHA-256: ${csharpHash.substring(0, 12)}). Пропускаем макропрофилирование бэкенда.');
  } else {
    stdout.writeln(
        '\n🔨 [CACHE MISS] Изменение в C# или отчеты отсутствуют. Запуск profile_backend.dart...');
    await run('dart', ['run', 'scripts/profile_backend.dart'], shell: true);
    manifest['backendProfileGeneratedAt'] = DateTime.now().toUtc().toIso8601String();
  }

  manifest['csharpChecksum'] = csharpHash;
  manifest['csharpFixChecksum'] = csharpHash;
  saveCacheManifest(manifest);

  // 8. Test Suite & Code Coverage
  await run('dart', ['run', 'scripts/audit_runner.dart', 'test'], shell: true);

  // 9. Generate summary report
  await run('dart', ['run', 'scripts/generate_audit_report.dart'], shell: true);
}

Future<void> cmdVisual() async {
  stdout.writeln('\n▶ Запуск визуальной фиксации скриншотов Flutter-приложения...');
  await run('dart', ['run', 'scripts/capture_docs_screenshots.dart'], shell: true);
  await run('dart', ['run', 'scripts/generate_audit_report.dart'], shell: true);
}

Future<void> cmdVisualApprove() async {
  stdout.writeln('\n▶ Утверждение референсных golden-скриншотов Flutter...');
  await run('flutter', ['test', '--update-goldens', 'test/goldens'],
      shell: true, cwd: '$rootDir/tsundoku-flutter');
  await run('dart', ['run', 'scripts/generate_audit_report.dart'], shell: true);
}

Future<void> cmdReport() async {
  await run('dart', ['run', 'scripts/generate_audit_report.dart'], shell: true);
}

Future<void> main(List<String> argv) async {
  Directory(reportsDir).createSync(recursive: true);

  final command = argv.isNotEmpty ? argv[0] : 'audit';
  final withAi = argv.contains('--with-ai');

  final totalStart = DateTime.now();
  stdout.writeln('\n======================================================');
  stdout.writeln("⚡ Tsundoku Audit Runner: '$command'");
  stdout.writeln('======================================================');

  switch (command) {
    case 'test':
      await cmdTest();
      break;
    case 'fix':
      await cmdFix();
      break;
    case 'security':
      await cmdSecurity();
      break;
    case 'audit':
      await cmdAudit(withAi);
      break;
    case 'visual':
      await cmdVisual();
      break;
    case 'visual:approve':
      await cmdVisualApprove();
      break;
    case 'report':
      await cmdReport();
      break;
    default:
      stderr.writeln('Неизвестная команда: $command');
      stdout.writeln(
          'Использование: dart run scripts/audit_runner.dart [fix | test | security | audit | visual | visual:approve | report]');
      exit(1);
  }

  final totalDuration =
      (DateTime.now().difference(totalStart).inMilliseconds / 1000).toStringAsFixed(2);
  stdout.writeln('\n======================================================');
  stdout.writeln("✨ Все задачи '$command' успешно завершены за $totalDuration");
  stdout.writeln('======================================================\n');
}
