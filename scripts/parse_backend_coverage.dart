// scripts/parse_backend_coverage.dart
//
// Parses the Cobertura XML produced by `dotnet test --collect:"XPlat Code Coverage"`
// and writes reports/backend-coverage.json.

import 'dart:convert';
import 'dart:io';

String? findLatestCoverageFile(String baseDir) {
  final dir = Directory(baseDir);
  if (!dir.existsSync()) return null;

  final results = <MapEntry<String, DateTime>>[];
  void walk(String currentDir) {
    final entries = Directory(currentDir).listSync();
    for (final entry in entries) {
      if (entry is Directory) {
        walk(entry.path);
      } else if (entry is File && entry.path.endsWith('coverage.cobertura.xml')) {
        results.add(MapEntry(entry.path, entry.statSync().modified));
      }
    }
  }

  walk(baseDir);
  if (results.isEmpty) return null;
  results.sort((a, b) => b.value.compareTo(a.value));
  return results.first.key;
}

Map<String, Object?> parseBackendCoverage(String coverageXmlPath, String rootDir) {
  final content = File(coverageXmlPath).readAsStringSync(encoding: utf8);

  final coverageTagMatch =
      RegExp(r'<coverage\s+([^>]+)>', caseSensitive: false).firstMatch(content);
  if (coverageTagMatch == null) {
    throw const FormatException('Invalid Cobertura XML: <coverage> root not found');
  }

  final attrsStr = coverageTagMatch.group(1)!;
  String? getAttr(String name) {
    final m = RegExp('$name="([^"]+)"', caseSensitive: false).firstMatch(attrsStr);
    return m?.group(1);
  }

  final lineRate = double.tryParse(getAttr('line-rate') ?? '0') ?? 0;
  final branchRate = double.tryParse(getAttr('branch-rate') ?? '0') ?? 0;
  final linesCovered = int.tryParse(getAttr('lines-covered') ?? '0') ?? 0;
  final linesValid = int.tryParse(getAttr('lines-valid') ?? '0') ?? 0;
  final branchesCovered = int.tryParse(getAttr('branches-covered') ?? '0') ?? 0;
  final branchesValid = int.tryParse(getAttr('branches-valid') ?? '0') ?? 0;

  // Group line hits by file
  final fileLines = <String, Map<int, int>>{};

  // Coverage collection instruments the product assembly (Tsundoku / MediaTracker.Server)
  // plus referenced framework/NuGet content files (e.g. /_1/microsoft.codeanalysis/**).
  // Filter to product-assembly sources only so coverage reflects genuine application lines.
  bool isProductFile(String? filename) {
    if (filename == null || filename.isEmpty) return false;
    // NuGet content / framework files live under /_1/ -> not product code.
    if (filename.startsWith('/_1/') || filename.startsWith('_1/')) return false;
    // Absolute paths: keep only sources within this repository.
    if (filename.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(filename)) {
      return filename.startsWith(rootDir);
    }
    // Relative paths (e.g. Common/..., Domain/...) are MediaTracker.Server product sources.
    return true;
  }

  final classRegex =
      RegExp(r'<class\s+[^>]*filename="([^"]+)"[^>]*>([\s\S]*?)</class>', caseSensitive: false);
  for (final classMatch in classRegex.allMatches(content)) {
    final filename = classMatch.group(1)!;
    if (filename.startsWith('obj/') || filename.startsWith('obj\\')) {
      continue;
    }
    if (!isProductFile(filename)) {
      continue;
    }

    final lineMap = fileLines.putIfAbsent(filename, () => <int, int>{});

    final classBody = classMatch.group(2)!;
    final lineRegex = RegExp(r'<line\s+number="(\d+)"\s+hits="(\d+)"', caseSensitive: false);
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

  filesBelow80.sort((a, b) => (a['lineCoveragePercent'] as double)
      .compareTo(b['lineCoveragePercent'] as double));

  return <String, Object?>{
    'lineRate': lineRate,
    'lineCoveragePercent':
        linesValid > 0 ? double.parse(((linesCovered / linesValid) * 100).toStringAsFixed(1)) : 0.0,
    'branchRate': branchRate,
    'branchCoveragePercent': branchesValid > 0
        ? double.parse(((branchesCovered / branchesValid) * 100).toStringAsFixed(1))
        : 0.0,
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

Future<void> main(List<String> args) async {
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  final rootDir = Directory('$scriptDir/..').absolute.path;
  final reportsDir = '$rootDir/reports';

  final coverageDir = args.isNotEmpty ? args[0] : '$reportsDir/coverage';
  final xmlPath = findLatestCoverageFile(coverageDir);

  if (xmlPath == null) {
    stderr.writeln(
        '[parse-backend-coverage] No coverage.cobertura.xml found under $coverageDir');
    exit(1);
  }

  final summary = parseBackendCoverage(xmlPath, rootDir);
  final outPath = '$reportsDir/backend-coverage.json';
  Directory('$rootDir/reports').createSync(recursive: true);
  File(outPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(summary),
      encoding: utf8);

  stdout.writeln('[parse-backend-coverage] Coverage parsed from: $xmlPath');
  stdout.writeln('[parse-backend-coverage] Line coverage: ${summary['lineCoveragePercent']}% (${summary['linesCovered']}/${summary['linesValid']})');
  stdout.writeln('[parse-backend-coverage] Branch coverage: ${summary['branchCoveragePercent']}% (${summary['branchesCovered']}/${summary['branchesValid']})');
  stdout.writeln('[parse-backend-coverage] Files below 80%: ${summary['filesBelow80Count']} / ${summary['totalFiles']}');
  stdout.writeln('[parse-backend-coverage] Saved to: $outPath');
}
