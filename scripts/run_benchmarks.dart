// scripts/run_benchmarks.dart
//
// Runs BenchmarkDotNet for MediaTracker.Benchmarks (Release, ShortRunJob),
// parses the JSON exports and checks every benchmark against its budget.
//
// Usage: dart run scripts/run_benchmarks.dart [--skip-run <artifacts-dir>]

import 'dart:convert';
import 'dart:io';

import 'audit_arguments.dart';

// Budgets in nanoseconds and bytes
const Map<String, Map<String, int>> BUDGETS = {
  'CalculateAdvancedStats': {
    'maxMeanNs': 15000000,
    'maxAllocatedBytes': 2000000,
  },
  'CalculateTasteProfile': {
    'maxMeanNs': 15000000,
    'maxAllocatedBytes': 2000000,
  },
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
  if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(2)} MiB';
  if (b >= 1024) return '${(b / 1024).toStringAsFixed(2)} KiB';
  return '${b.toInt()} B';
}

Future<void> runBenchmarks(String rootDir, String artifacts) async {
  stdout.writeln('=== Running BenchmarkDotNet (Release, ShortRunJob) ===');
  final args = [
    'run', '-c', 'Release',
    '--project', 'MediaTracker.Benchmarks',
    '--',
    '--filter', '*',
    // The generated project rebuilds the server. A cold Windows build can
    // exceed BenchmarkDotNet's 120-second default before any benchmark runs.
    '--buildTimeout', '600',
    '--exporters',
    // "github" is deliberately omitted: BenchmarkDotNet's DefaultConfig already
    // exports GitHub markdown, and adding it again only produces the
    // "MarkdownExporter-github is already present in configuration" warning.
    // The summary parser below consumes the JSON export only.
    'json',
    '--artifacts', artifacts,
  ];

  final env = {...Platform.environment};
  env['DOTNET_CLI_TELEMETRY_OPTOUT'] = '1';

  final proc = await Process.start(
    'dotnet',
    args,
    workingDirectory: rootDir,
    environment: env,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await proc.exitCode;
  if (code != 0) {
    throw StateError('BenchmarkDotNet exited with code $code');
  }
}

({Map<String, Object?> summary, bool allBudgetsPassed}) parseReports(
  String rootDir,
  String reportsDir,
  String benchmarksArtifactsDir,
) {
  final resultsDir = '$benchmarksArtifactsDir/results';
  final resultsDirEntity = Directory(resultsDir);
  if (!resultsDirEntity.existsSync()) {
    throw StateError('Results directory not found: $resultsDir');
  }

  final files = resultsDirEntity
      .listSync()
      .whereType<File>()
      .map((f) => f.path.split(RegExp(r'[/\\]')).last)
      .where(
        (f) =>
            f.endsWith('-report-full-compressed.json') ||
            f.endsWith('-report-full.json') ||
            f.endsWith('-report.json'),
      )
      .toList();
  if (files.isEmpty) {
    throw StateError('No *-report-full.json files found in $resultsDir');
  }

  final benchmarkItems = <Map<String, Object?>>[];
  var allBudgetsPassed = true;
  final measuredMethods = <String>{};

  for (final file in files) {
    final filePath = '$resultsDir/$file';
    final content = jsonDecode(
      File(filePath).readAsStringSync(encoding: utf8),
    ) as Map<String, dynamic>;

    final benchmarks =
        (content['Benchmarks'] as List<dynamic>?) ?? const <dynamic>[];
    for (final rawB in benchmarks) {
      final b = rawB as Map<String, dynamic>;
      final methodName =
          (b['Method'] ?? b['TargetMethod'] ?? b['DisplayInfo'])?.toString() ??
          '';
      final stats = b['Statistics'] as Map<String, dynamic>?;
      final memory = b['Memory'] as Map<String, dynamic>?;

      final meanNs = stats?['Mean'] as num?;
      if (meanNs == null || !meanNs.isFinite || meanNs < 0) {
        throw FormatException('Missing/invalid mean for $methodName');
      }
      measuredMethods.add(methodName);
      var allocatedBytes = memory?['BytesAllocatedPerOperation'] as num?;
      final operations = memory?['TotalOperations'] as num?;
      num? collectionsPerThousand(String key) {
        final collections = memory?[key] as num?;
        if (collections == null || operations == null || operations <= 0)
          return null;
        return collections * 1000 / operations;
      }

      var gen0 = collectionsPerThousand('Gen0Collections');
      var gen1 = collectionsPerThousand('Gen1Collections');
      var gen2 = collectionsPerThousand('Gen2Collections');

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
            'Time ${formatTime(meanNs)} > budget ${formatTime(budget['maxMeanNs']!)}',
          );
        }
        if (allocatedBytes == null ||
            !allocatedBytes.isFinite ||
            allocatedBytes < 0) {
          passed = false;
          violations.add('Missing or invalid allocated bytes per operation');
        } else if (allocatedBytes > budget['maxAllocatedBytes']!) {
          passed = false;
          violations.add(
            'Allocated ${formatBytes(allocatedBytes)} > budget ${formatBytes(budget['maxAllocatedBytes']!)}',
          );
        }
      } else {
        passed = false;
        violations.add('No configured budget');
      }

      if (!passed) allBudgetsPassed = false;

      benchmarkItems.add({
        'method': methodName,
        'type':
            b['Type'] ??
            content['Title'] ??
            file.replaceAll('-report-full.json', ''),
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

  final missing = BUDGETS.keys.toSet().difference(measuredMethods);
  if (missing.isNotEmpty)
    throw StateError('Missing benchmark results: $missing');

  final summary = <String, Object?>{
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'totalBenchmarks': benchmarkItems.length,
    'allBudgetsPassed': allBudgetsPassed,
    'gcCollectionsUnit': 'collections per 1000 operations',
    'benchmarks': benchmarkItems,
  };

  final summaryPath = '$reportsDir/benchmarks-summary.json';
  File(summaryPath).writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(summary),
    encoding: utf8,
  );
  stdout.writeln('\n=== Benchmarks Summary written to $summaryPath ===');

  // console.table equivalent
  final headers = [
    'Method',
    'Mean',
    'Allocated/op',
    'Gen0/1/2 per 1000 ops',
    'Passed',
  ];
  final rows = benchmarkItems
      .map(
        (b) => [
          '${b['method']}',
          '${b['meanFormatted']}',
          '${b['allocatedFormatted']}',
          '${b['gen0'] ?? 'N/A'}/${b['gen1'] ?? 'N/A'}/${b['gen2'] ?? 'N/A'}',
          b['budgetPassed'] as bool ? 'PASS' : 'FAIL',
        ],
      )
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

Future<void> main(List<String> arguments) async {
  final (:args, :reportsDir) = auditArguments(arguments);
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  final rootDir = Directory('$scriptDir/..').absolute.path;
  final skipRun = args.length == 2 && args.first == '--skip-run';
  if (args.isNotEmpty && !skipRun) {
    stderr.writeln(
      'Usage: dart run scripts/run_benchmarks.dart [--skip-run <artifacts-dir>]',
    );
    exit(2);
  }
  final results = Directory('$reportsDir/benchmarks')
    ..createSync(recursive: true);
  final benchmarksArtifactsDir = skipRun
      ? args[1]
      : results.createTempSync('run-').path;

  try {
    if (!skipRun) {
      await runBenchmarks(rootDir, benchmarksArtifactsDir);
    }
    final result = parseReports(rootDir, reportsDir, benchmarksArtifactsDir);
    if (!result.allBudgetsPassed) {
      exitCode = 1;
    }
  } catch (err) {
    stderr.writeln('Benchmark run failed: $err');
    exit(1);
  }
}
