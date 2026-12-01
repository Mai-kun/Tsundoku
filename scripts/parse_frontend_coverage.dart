// scripts/parse_frontend_coverage.dart
//
// Parses the Flutter coverage report produced by
//   cd tsundoku-flutter && flutter test --coverage
// (tsundoku-flutter/coverage/lcov.info) and writes reports/frontend-coverage.json
// with the same summary contract the audit report consumes.
//
// Note: LCOV has no separate "statements" metric, so statement coverage
// mirrors line coverage (Dart statements are line-level in lcov output).

import 'dart:convert';
import 'dart:io';

const int _threshold = 80;

class _FileCoverage {
  final String filename;
  int linesTotal = 0;
  int linesCovered = 0;
  int branchesValid = 0;
  int branchesCovered = 0;
  int functionsValid = 0;
  int functionsCovered = 0;

  _FileCoverage(this.filename);

  double get linePct =>
      linesTotal == 0 ? 0 : _pct(linesCovered, linesTotal);
  double get branchPct =>
      branchesValid == 0 ? 0 : _pct(branchesCovered, branchesValid);
  double get funcPct =>
      functionsValid == 0 ? 0 : _pct(functionsCovered, functionsValid);
}

double _pct(int covered, int total) =>
    ((covered / total) * 10000).roundToDouble() / 100;

/// Parses LCOV text into per-file coverage records.
List<_FileCoverage> parseLcov(String text) {
  final files = <_FileCoverage>[];
  _FileCoverage? current;
  for (final rawLine in text.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final colon = line.indexOf(':');
    if (colon == -1) continue;
    final tag = line.substring(0, colon);
    final data = line.substring(colon + 1);
    switch (tag) {
      case 'SF':
        current = _FileCoverage(data);
        files.add(current);
        break;
      case 'DA':
        if (current != null) {
          // DA:<line>,<count>[,<checksum>]
          final parts = data.split(',');
          final count = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
          current.linesTotal++;
          if (count > 0) current.linesCovered++;
        }
        break;
      case 'LF':
        if (current != null) current.linesTotal = int.tryParse(data) ?? current.linesTotal;
        break;
      case 'LH':
        if (current != null) current.linesCovered = int.tryParse(data) ?? current.linesCovered;
        break;
      case 'BRDA':
        if (current != null) {
          // BRDA:<line>,<block>,<branch>,<taken>
          final parts = data.split(',');
          final taken = parts.length > 3 ? parts[3].trim() : '-';
          current.branchesValid++;
          final takenNum = int.tryParse(taken) ?? 0;
          if (takenNum > 0) current.branchesCovered++;
        }
        break;
      case 'BRF':
        if (current != null) current.branchesValid = int.tryParse(data) ?? current.branchesValid;
        break;
      case 'BRH':
        if (current != null) current.branchesCovered = int.tryParse(data) ?? current.branchesCovered;
        break;
      case 'FNF':
        if (current != null) current.functionsValid = int.tryParse(data) ?? current.functionsValid;
        break;
      case 'FNH':
        if (current != null) current.functionsCovered = int.tryParse(data) ?? current.functionsCovered;
        break;
      case 'end_of_record':
        current = null;
        break;
    }
  }
  return files;
}

/// Builds the summary contract consumed by the audit report.
Map<String, Object?> buildSummary(List<_FileCoverage> files, DateTime now) {
  var linesTotal = 0, linesCovered = 0;
  var branchesValid = 0, branchesCovered = 0;
  var functionsValid = 0, functionsCovered = 0;

  final entries = <Map<String, Object?>>[];
  final below80 = <Map<String, Object?>>[];
  final above80 = <Map<String, Object?>>[];

  for (final f in files) {
    linesTotal += f.linesTotal;
    linesCovered += f.linesCovered;
    branchesValid += f.branchesValid;
    branchesCovered += f.branchesCovered;
    functionsValid += f.functionsValid;
    functionsCovered += f.functionsCovered;

    final stat = <String, Object?>{
      'filename': f.filename,
      'lineCoveragePercent': f.linePct,
      'branchCoveragePercent': f.branchPct,
      'functionsCoveragePercent': f.funcPct,
      'linesCovered': f.linesCovered,
      'linesValid': f.linesTotal,
    };
    entries.add(stat);
    if (f.linePct < _threshold) {
      below80.add(stat);
    } else {
      above80.add(stat);
    }
  }

  below80.sort((a, b) =>
      (a['lineCoveragePercent'] as double).compareTo(b['lineCoveragePercent'] as double));
  above80.sort((a, b) =>
      (b['lineCoveragePercent'] as double).compareTo(a['lineCoveragePercent'] as double));

  final totalLinePct = linesTotal == 0 ? 0.0 : _pct(linesCovered, linesTotal);
  final totalBranchPct = branchesValid == 0 ? 0.0 : _pct(branchesCovered, branchesValid);
  final totalFuncPct = functionsValid == 0 ? 0.0 : _pct(functionsCovered, functionsValid);

  return {
    'lineCoveragePercent': totalLinePct,
    'branchCoveragePercent': totalBranchPct,
    'functionsCoveragePercent': totalFuncPct,
    'statementsCoveragePercent': totalLinePct,
    'linesCovered': linesCovered,
    'linesValid': linesTotal,
    'branchesCovered': branchesCovered,
    'branchesValid': branchesValid,
    'functionsCovered': functionsCovered,
    'functionsValid': functionsValid,
    'totalFiles': files.length,
    'filesAbove80Count': above80.length,
    'filesBelow80Count': below80.length,
    'filesAbove80': above80,
    'filesBelow80': below80,
    'generatedAt': now.toUtc().toIso8601String(),
  };
}

Future<void> main(List<String> args) async {
  final rootDir = File(Platform.script.toFilePath()).parent.parent.path;
  final reportsDir = '$rootDir/reports';

  final lcovPath = args.isNotEmpty
      ? args[0]
      : '$rootDir/tsundoku-flutter/coverage/lcov.info';

  if (!File(lcovPath).existsSync()) {
    stderr.writeln(
        '[parse-frontend-coverage] Flutter coverage not found at: $lcovPath');
    stderr.writeln(
        '[parse-frontend-coverage] Run: cd tsundoku-flutter && flutter test --coverage');
    exit(1);
  }

  final text = File(lcovPath).readAsStringSync(encoding: utf8);
  final files = parseLcov(text);
  final summary = buildSummary(files, DateTime.now());

  final outPath = '$reportsDir/frontend-coverage.json';
  Directory(reportsDir).createSync(recursive: true);
  File(outPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(summary),
      encoding: utf8);

  stdout.writeln('[parse-frontend-coverage] Coverage parsed from: $lcovPath');
  stdout.writeln('[parse-frontend-coverage] Line coverage: ${summary['lineCoveragePercent']}% (${summary['linesCovered']}/${summary['linesValid']})');
  stdout.writeln('[parse-frontend-coverage] Branch coverage: ${summary['branchCoveragePercent']}% (${summary['branchesCovered']}/${summary['branchesValid']})');
  stdout.writeln('[parse-frontend-coverage] Functions coverage: ${summary['functionsCoveragePercent']}% (${summary['functionsCovered']}/${summary['functionsValid']})');
  stdout.writeln('[parse-frontend-coverage] Files >= 80%: ${summary['filesAbove80Count']} / ${summary['totalFiles']}');
  stdout.writeln('[parse-frontend-coverage] Files < 80%: ${summary['filesBelow80Count']} / ${summary['totalFiles']}');
  stdout.writeln('[parse-frontend-coverage] Saved to: $outPath');
}
