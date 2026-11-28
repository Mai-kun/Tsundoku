// scripts/run_benchmarks.dart
//
// Runs BenchmarkDotNet for MediaTracker.Benchmarks (Release, ShortRunJob),
// parses the JSON exports and checks every benchmark against its budget.
//
// Usage: dart run scripts/run_benchmarks.dart [--skip-run]

import 'dart:convert';
import 'dart:io';

// Budgets in nanoseconds and bytes
const Map<String, Map<String, int>> BUDGETS = {
  'CalculateAdvancedStats': {'maxMeanNs': 15000000, 'maxAllocatedBytes': 2000000},
  'CalculateTasteProfile': {'maxMeanNs': 15000000, 'maxAllocatedBytes': 2000000},
  'EvaluateSmartList': {'maxMeanNs': 10000000, 'maxAllocatedBytes': 200000},
  'EvaluateCandidates': {'maxMeanNs': 200000, 'maxAllocatedBytes': 40000},
  'NormalizeGenres': {'maxMeanNs': 50000, 'maxAllocatedBytes': 50000},
  'ParseMangalibJson': {'maxMeanNs': 5000000, 'maxAllocatedBytes': 500000},
  'ReadAnyRecordsCsv': {'maxMeanNs': 5000000, 'maxAllocatedBytes': 500000},
};

String formatTime(num ns) {
  if (ns >= 1000000000) return '${(ns / 1000000000).toStringAsFixed(2)} s';
  if (ns >= 1000000) return '${(ns / 1000000).toStringAsFixed(2)} ms';
  if (ns >= 1000) return '${(ns / 1000).toStringAsFixed(2)} μs';
  return '${ns.toStringAsFixed(1)} ns';
}

String formatBytes(Object? bytes) {
  if (bytes == null) return 'N/A';
  final b = bytes is num ? bytes : (int.tryParse('$bytes') ?? 0);
  if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(2)} MB';
  if (b >= 1024) return '${(b / 1024).toStringAsFixed(2)} KB';
  return '${b.toInt()} B';
}

Future<void> runBenchmarks(String rootDir) async {
  stdout.writeln('=== Running BenchmarkDotNet (Release, ShortRunJob) ===');
  final args = [
    'run', '-c', 'Release',
    '--project', 'MediaTracker.Benchmarks',
    '--',
    '--filter', '*',
    '--exporters',
    // "github" is deliberately omitted: BenchmarkDotNet's DefaultConfig already
    // exports GitHub markdown, and adding it again only produces the
    // "MarkdownExporter-github is already present in configuration" warning.
    // The summary parser below consumes the JSON export only.
    'json',
    '--artifacts', './reports/benchmarks',
  ];

  final env = {...Platform.environment};
  env['DOTNET_CLI_TELEMETRY_OPTOUT'] = '1';

  final proc = await Process.start('dotnet', args,
      workingDirectory: rootDir,
      environment: env,
      mode: ProcessStartMode.inheritStdio);
  final code = await proc.exitCode;
  if (code != 0) {
    throw StateError('BenchmarkDotNet exited with code $code');
  }
}

({Map<String, Object?> summary, bool allBudgetsPassed}) parseReports(
    String rootDir, String reportsDir, String benchmarksArtifactsDir) {
  final resultsDir = '$benchmarksArtifactsDir/results';
  final resultsDirEntity = Directory(resultsDir);
  if (!resultsDirEntity.existsSync()) {
    throw StateError('Results directory not found: $resultsDir');
  }

  final files = resultsDirEntity
      .listSync()
      .whereType<File>()
      .map((f) => f.path.split(RegExp(r'[/\\]')).last)
      .where((f) =>
          f.endsWith('-report-full-compressed.json') ||
          f.endsWith('-report-full.json') ||
          f.endsWith('-report.json'))
      .toList();
  if (files.isEmpty) {
    throw StateError('No *-report-full.json files found in $resultsDir');
  }

  final benchmarkItems = <Map<String, Object?>>[];
  var allBudgetsPassed = true;

  for (final file in files) {
    final filePath = '$resultsDir/$file';
    final content =
        jsonDecode(File(filePath).readAsStringSync(encoding: utf8)) as Map<String, dynamic>;

    final benchmarks = (content['Benchmarks'] as List<dynamic>?) ?? const <dynamic>[];
    for (final rawB in benchmarks) {
      final b = rawB as Map<String, dynamic>;
      final methodName =
          (b['Method'] ?? b['TargetMethod'] ?? b['DisplayInfo'])?.toString() ?? '';
      final stats = b['Statistics'] as Map<String, dynamic>?;
      final memory = b['Memory'] as Map<String, dynamic>?;

      final meanNs = (stats?['Mean'] as num?) ?? 0;
      var allocatedBytes =
          (memory?['BytesAllocatedPerOperation'] as num?) ?? 0;
      var gen0 = (memory?['Gen0Collections'] as num?) ?? 0;
      var gen1 = (memory?['Gen1Collections'] as num?) ?? 0;
      var gen2 = (memory?['Gen2Collections'] as num?) ?? 0;

      if (b['Metrics'] is List) {
        for (final rawM in b['Metrics'] as List<dynamic>) {
          final m = rawM as Map<String, dynamic>;
          final descriptor = m['Descriptor'] as Map<String, dynamic>?;
          final id = descriptor?['Id']?.toString();
          final displayName = descriptor?['DisplayName']?.toString();
          final value = m['Value'] as num?;
          if (id == 'Allocated Memory' || displayName == 'Allocated') {
            allocatedBytes = value ?? allocatedBytes;
          }
          if (id == 'Gen0Collects' || displayName == 'Gen0') {
            gen0 = value ?? gen0;
          }
          if (id == 'Gen1Collects' || displayName == 'Gen1') {
            gen1 = value ?? gen1;
          }
          if (id == 'Gen2Collects' || displayName == 'Gen2') {
            gen2 = value ?? gen2;
          }
        }
      }

      final budget = BUDGETS[methodName];
      var passed = true;
      final violations = <String>[];

      if (budget != null) {
        if (meanNs > budget['maxMeanNs']!) {
          passed = false;
          violations.add(
              'Time ${formatTime(meanNs)} > budget ${formatTime(budget['maxMeanNs']!)}');
        }
        if (allocatedBytes > budget['maxAllocatedBytes']!) {
          passed = false;
          violations.add(
              'Allocated ${formatBytes(allocatedBytes)} > budget ${formatBytes(budget['maxAllocatedBytes']!)}');
        }
      }

      if (!passed) allBudgetsPassed = false;

      benchmarkItems.add({
        'method': methodName,
        'type': b['Type'] ?? content['Title'] ?? file.replaceAll('-report-full.json', ''),
        'meanNs': meanNs,
        'meanFormatted': formatTime(meanNs),
        'allocatedBytes': allocatedBytes,
        'allocatedFormatted': formatBytes(allocatedBytes),
        'gen0': gen0,
        'gen1': gen1,
        'gen2': gen2,
        'budgetPassed': passed,
        'violations': violations,
      });
    }
  }

  final summary = <String, Object?>{
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'totalBenchmarks': benchmarkItems.length,
    'allBudgetsPassed': allBudgetsPassed,
    'benchmarks': benchmarkItems,
  };

  final summaryPath = '$reportsDir/benchmarks-summary.json';
  File(summaryPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(summary),
      encoding: utf8);
  stdout.writeln('\n=== Benchmarks Summary written to $summaryPath ===');

  // console.table equivalent
  final headers = ['Method', 'Mean', 'Allocated', 'Gen0/1/2', 'Passed'];
  final rows = benchmarkItems
      .map((b) => [
            '${b['method']}',
            '${b['meanFormatted']}',
            '${b['allocatedFormatted']}',
            '${b['gen0']}/${b['gen1']}/${b['gen2']}',
            b['budgetPassed'] as bool ? 'PASS' : 'FAIL',
          ])
      .toList();
  final widths = List.generate(headers.length, (i) {
    var w = headers[i].length;
    for (final r in rows) {
      if (r[i].length > w) w = r[i].length;
    }
    return w;
  });
  String fmtRow(List<String> cells) {
    final buf = StringBuffer('| ');
    for (var i = 0; i < cells.length; i++) {
      buf.write(cells[i].padRight(widths[i]));
      buf.write(' | ');
    }
    return buf.toString();
  }

  stdout.writeln(fmtRow(headers));
  stdout.writeln(fmtRow(widths.map((w) => '-' * w).toList()));
  for (final r in rows) {
    stdout.writeln(fmtRow(r));
  }

  if (!allBudgetsPassed) {
    stderr.writeln('\n⚠️ Some benchmarks violated their budget limits:');
    for (final b in benchmarkItems.where((x) => !(x['budgetPassed'] as bool))) {
      final v = (b['violations'] as List<String>).join(', ');
      stderr.writeln(' - ${b['method']}: $v');
    }
  } else {
    stdout.writeln('\n✅ All benchmark budgets satisfied!');
  }

  return (summary: summary, allBudgetsPassed: allBudgetsPassed);
}

Future<void> main(List<String> args) async {
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  final rootDir = Directory('$scriptDir/..').absolute.path;
  final reportsDir = '$rootDir/reports';
  final benchmarksArtifactsDir = '$reportsDir/benchmarks';
  Directory(benchmarksArtifactsDir).createSync(recursive: true);

  try {
    if (!args.contains('--skip-run')) {
      await runBenchmarks(rootDir);
    }
    final result =
        parseReports(rootDir, reportsDir, benchmarksArtifactsDir);
    if (!result.allBudgetsPassed) {
      stderr.writeln(
          'Notice: Benchmarks finished with budget warnings (non-fatal for pipeline).');
    }
  } catch (err) {
    stderr.writeln('Benchmark run failed: $err');
    exit(1);
  }
}
