// scripts/parse_backend_coverage.dart
//
// Parses the Cobertura XML produced by `dotnet test --collect:"XPlat Code Coverage"`
// and writes reports/backend-coverage.json.

import 'dart:convert';
import 'dart:io';

import 'audit_arguments.dart';

String? findLatestCoverageFile(String baseDir) {
  final dir = Directory(baseDir);
  if (!dir.existsSync()) return null;

  final results = <MapEntry<String, DateTime>>[];
  void walk(String currentDir) {
    final entries = Directory(currentDir).listSync(followLinks: false);
    for (final entry in entries) {
      if (entry is Directory) {
        walk(entry.path);
      } else if (entry is File &&
          entry.path.endsWith('coverage.cobertura.xml')) {
        results.add(MapEntry(entry.path, entry.statSync().modified));
      }
    }
  }

  walk(baseDir);
  if (results.isEmpty) return null;
  results.sort((a, b) => b.value.compareTo(a.value));
  return results.first.key;
}

Map<String, Object?> parseBackendCoverage(
  String coverageXmlPath,
  String rootDir,
) {
  final content = File(coverageXmlPath).readAsStringSync(encoding: utf8);

  final coverageTagMatch = RegExp(
    r'<coverage\s+([^>]+)>',
    caseSensitive: false,
  ).firstMatch(content);
  if (coverageTagMatch == null) {
    throw const FormatException(
      'Invalid Cobertura XML: <coverage> root not found',
    );
  }

  final attrsStr = coverageTagMatch.group(1)!;
  String? getAttr(String name) {
    final m = RegExp(
      '$name="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(attrsStr);
    return m?.group(1);
  }

  final branchesCovered = int.tryParse(getAttr('branches-covered') ?? '');
  final branchesValid = int.tryParse(getAttr('branches-valid') ?? '');
  if (branchesCovered == null ||
      branchesValid == null ||
      branchesCovered < 0 ||
      branchesValid < branchesCovered) {
    throw const FormatException('Invalid Cobertura branch totals');
  }
  final branchRate = branchesValid == 0
      ? null
      : branchesCovered / branchesValid;

  // Group line hits by file
  final fileLines = <String, Map<int, int>>{};

  // Coverage collection instruments the product assembly (Tsundoku / MediaTracker.Server)
  // plus referenced framework/NuGet content files (e.g. /_1/microsoft.codeanalysis/**).
  // Filter to product-assembly sources only so coverage reflects genuine application lines.
  bool isProductFile(String? filename) {
    if (filename == null || filename.isEmpty) return false;
    filename = filename.replaceAll(r'\', '/');
    // NuGet content / framework files live under /_1/ -> not product code.
    if (filename.startsWith('/_1/') || filename.startsWith('_1/')) return false;
    // Absolute paths: keep only sources within this repository.
    if (filename.startsWith('/') ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(filename)) {
      return filename.startsWith(
        '${rootDir.replaceAll(r'\', '/')}/MediaTracker.Server/',
      );
    }
    // Relative paths (e.g. Common/..., Domain/...) are MediaTracker.Server product sources.
    return true;
  }

  final classRegex = RegExp(
    r'<class\s+[^>]*filename="([^"]+)"[^>]*>([\s\S]*?)</class>',
    caseSensitive: false,
  );
  for (final classMatch in classRegex.allMatches(content)) {
    final filename = classMatch.group(1)!.replaceAll(r'\', '/');
    if (filename.startsWith('obj/') || filename.startsWith('obj\\')) {
      continue;
    }
    if (!isProductFile(filename)) {
      continue;
    }

    final lineMap = fileLines.putIfAbsent(filename, () => <int, int>{});

    final classBody = classMatch.group(2)!;
    final lineRegex = RegExp(
      r'<line\s+number="(\d+)"\s+hits="(\d+)"',
      caseSensitive: false,
    );
    for (final lineMatch in lineRegex.allMatches(classBody)) {
      final lineNum = int.parse(lineMatch.group(1)!);
      final hits = int.parse(lineMatch.group(2)!);
      final currentHits = lineMap[lineNum] ?? 0;
      lineMap[lineNum] = currentHits > hits ? currentHits : hits;
    }
  }

  final filesSummary = <Map<String, Object?>>[];
  final filesBelow80 = <Map<String, Object?>>[];

  fileLines.forEach((filename, lineMap) {
    final total = lineMap.length;
    if (total == 0) return;

    var covered = 0;
    for (final hits in lineMap.values) {
      if (hits > 0) covered++;
    }

    final pct = ((covered / total) * 1000).round() / 10;
    final fileStat = <String, Object?>{
      'filename': filename,
      'lineCoveragePercent': pct,
      'linesCovered': covered,
      'linesValid': total,
    };

    filesSummary.add(fileStat);
    if (pct < 80.0) {
      filesBelow80.add(fileStat);
    }
  });

  filesBelow80.sort(
    (a, b) => (a['lineCoveragePercent'] as double).compareTo(
      b['lineCoveragePercent'] as double,
    ),
  );

  final linesCovered = filesSummary.fold<int>(
    0,
    (sum, file) => sum + (file['linesCovered'] as int),
  );
  final linesValid = filesSummary.fold<int>(
    0,
    (sum, file) => sum + (file['linesValid'] as int),
  );
  if (linesValid == 0)
    throw const FormatException('No instrumented product source lines found');

  return <String, Object?>{
    'lineRate': linesCovered / linesValid,
    'branchScope': 'Collector totals for configured Tsundoku assembly; not filtered by source path',
    'lineCoveragePercent': linesValid > 0
        ? double.parse(((linesCovered / linesValid) * 100).toStringAsFixed(1))
        : 0.0,
    'branchRate': branchRate,
    'branchCoveragePercent': branchRate == null
        ? null
        : double.parse((branchRate * 100).toStringAsFixed(1)),
    'linesCovered': linesCovered,
    'linesValid': linesValid,
    'branchesCovered': branchesCovered,
    'branchesValid': branchesValid,
    'totalFiles': filesSummary.length,
    'filesBelow80Count': filesBelow80.length,
    'filesBelow80': filesBelow80,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
  };
}

Future<void> main(List<String> arguments) async {
  final (:args, :reportsDir) = auditArguments(arguments);
  final rootDir = File(Platform.script.toFilePath()).parent.parent.path;

  final input = args.isNotEmpty ? args[0] : '$reportsDir/coverage';
  final xmlPath = File(input).existsSync()
      ? input
      : findLatestCoverageFile(input);

  if (xmlPath == null) {
    stderr.writeln(
      '[parse-backend-coverage] No coverage.cobertura.xml found at $input',
    );
    exit(1);
  }

  final summary = parseBackendCoverage(xmlPath, rootDir);
  final outPath = '$reportsDir/backend-coverage.json';
  Directory(reportsDir).createSync(recursive: true);
  File(outPath).writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(summary),
    encoding: utf8,
  );

  stdout.writeln('[parse-backend-coverage] Coverage parsed from: $xmlPath');
  stdout.writeln(
    '[parse-backend-coverage] Line coverage: ${summary['lineCoveragePercent']}% (${summary['linesCovered']}/${summary['linesValid']})',
  );
  final branchPercent = summary['branchCoveragePercent'];
  stdout.writeln(
    '[parse-backend-coverage] Branch coverage: ${branchPercent == null ? 'unavailable' : '$branchPercent% (${summary['branchesCovered']}/${summary['branchesValid']})'}',
  );
  stdout.writeln(
    '[parse-backend-coverage] Files below 80%: ${summary['filesBelow80Count']} / ${summary['totalFiles']}',
  );
  stdout.writeln('[parse-backend-coverage] Saved to: $outPath');
}
