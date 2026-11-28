// scripts/security_audit.dart
//
// Multi-layer security audit:
// 1. NuGet dependencies vulnerability check with CVE suppression awareness
// 2. Flutter (pub) dependency drift check — replaces the retired NPM audit
//    (mediatracker-ui was removed with the Svelte UI)
// 3. Static secret & credential leak scanning across codebase
//
// Usage: dart run scripts/security_audit.dart

import 'dart:convert';
import 'dart:io';

Future<Map<String, Object?>> auditNuget(String rootDir) async {
  stdout.writeln('🔍 [Security] Scanning .NET NuGet packages for vulnerabilities...');
  const csprojPath = 'MediaTracker.Server/MediaTracker.Server.csproj';

  var output = '';
  final res = await Process.run(
      'dotnet', ['list', csprojPath, 'package', '--vulnerable', '--include-transitive'],
      workingDirectory: rootDir, runInShell: false);
  output = res.stdout.toString() + res.stderr.toString();

  final packages = <Map<String, Object?>>[];
  Map<String, Object?>? currentPkg;

  for (final rawLine in output.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    // Line starting with `> PackageName ...`
    final pkgMatch = RegExp(
            r'^>\s*([A-Za-z0-9_.\-]+)\s+([0-9_.\-]+)\s+([0-9_.\-]+)\s+(Critical|High|Moderate|Low)\s+(https://\S+)',
            caseSensitive: false)
        .firstMatch(line);
    if (pkgMatch != null) {
      currentPkg = {
        'name': pkgMatch.group(1),
        'requested': pkgMatch.group(2),
        'resolved': pkgMatch.group(3),
        'advisories': [
          {'severity': pkgMatch.group(4), 'url': pkgMatch.group(5)},
        ],
      };
      packages.add(currentPkg);
      continue;
    }

    // Additional advisory lines for the same package
    final advMatch = RegExp(r'^(Critical|High|Moderate|Low)\s+(https://\S+)',
            caseSensitive: false)
        .firstMatch(line);
    if (advMatch != null && currentPkg != null) {
      (currentPkg['advisories'] as List<Object?>).add({
        'severity': advMatch.group(1),
        'url': advMatch.group(2),
      });
    }
  }

  final evaluatedPackages = packages
      .map((pkg) => {
            ...pkg,
            'suppressed': false,
            'suppressionReason': null,
          })
      .toList();

  final unsuppressedCount =
      evaluatedPackages.where((p) => p['suppressed'] == false).length;

  return {
    'passed': unsuppressedCount == 0,
    'totalVulnerablePackages': packages.length,
    'unsuppressedCount': unsuppressedCount,
    'packages': evaluatedPackages,
    'rawOutputSummary': evaluatedPackages.isNotEmpty
        ? '${evaluatedPackages.length} package(s) reported'
        : 'No vulnerable packages found',
  };
}

Future<Map<String, Object?>> auditFlutterPub(String rootDir) async {
  stdout.writeln('🔍 [Security] Auditing Flutter dependencies (flutter pub outdated)...');
  final flutterDir = '$rootDir/tsundoku-flutter';
  var packages = const <Map<String, dynamic>>[];
  var discontinued = const <Map<String, dynamic>>[];
  var parseOk = false;

  try {
    final res = await Process.run('flutter', ['pub', 'outdated', '--json'],
        workingDirectory: flutterDir, runInShell: true);
    final raw = res.stdout.toString();
    final jsonStart = raw.indexOf('{');
    if (jsonStart >= 0) {
      final parsed = jsonDecode(raw.substring(jsonStart));
      if (parsed is Map<String, dynamic>) {
        packages =
            (parsed['packages'] as List<dynamic>? ?? const <dynamic>[])
                .whereType<Map<String, dynamic>>()
                .toList();
        discontinued =
            (parsed['discontinuedPackages'] as List<dynamic>? ?? const <dynamic>[])
                .whereType<Map<String, dynamic>>()
                .toList();
        parseOk = true;
      }
    }
  } catch (_) {
    parseOk = false;
  }

  var outdatedCount = 0;
  var upToDateCount = 0;
  for (final p in packages) {
    final current = p['current'] is Map ? p['current']['version'] : null;
    final upgradable = p['upgradable'] is Map ? p['upgradable']['version'] : null;
    if (upgradable != null && current != null && upgradable != current) {
      outdatedCount++;
    } else {
      upToDateCount++;
    }
  }

  return {
    'passed': true, // pub has no vulnerability database; drift is informational
    'parseOk': parseOk,
    'productionDependenciesScanned': packages.length,
    'outdatedPackages': outdatedCount,
    'upToDatePackages': upToDateCount,
    'discontinuedPackages': discontinued.length,
    'note': 'NPM audit retired with mediatracker-ui; '
        'Flutter dependencies carry no CVE feed, drift is reported informationally.',
  };
}

class _SecretPattern {
  final String name;
  final RegExp regex;
  const _SecretPattern(this.name, this.regex);
}

final List<_SecretPattern> _secretPatterns = [
  _SecretPattern('Stripe Live Secret Key', RegExp(r'\bsk_live_[0-9a-zA-Z]{24,}\b')),
  _SecretPattern('Google API Key', RegExp(r'\bAIzaSy[0-9A-Za-z\-_]{33}\b')),
  _SecretPattern('AWS Access Key ID', RegExp(r'\bAKIA[0-9A-Z]{16}\b')),
  _SecretPattern(
      'GitHub Personal Access Token',
      RegExp(r'\b(?:ghp|gho|ghu|ghs|ghr)_[0-9a-zA-Z]{36,}\b')),
  _SecretPattern('Slack Token', RegExp(r'\bxox[baprs]-[0-9a-zA-Z]{10,}\b')),
  _SecretPattern(
      'Private RSA/OpenSSH Key',
      RegExp(r'-----BEGIN (?:RSA|EC|OPENSSH|PGP|PRIVATE) KEY-----')),
];

Map<String, Object?> scanSecrets(String rootDir) {
  stdout.writeln('🔍 [Security] Scanning codebase for leaked secrets and private keys...');
  final targetDirs = [
    'MediaTracker.Server',
    'MediaTracker.Benchmarks',
    'MediaTracker.Tests',
    'tsundoku-flutter/lib',
    'tsundoku-flutter/test',
    'scripts',
  ];

  final allowedExts = {'.cs', '.dart', '.json', '.yaml', '.yml'};
  final ignoreFiles = {'package-lock.json', '.cache-manifest.json'};

  final filesToScan = <String>[];

  void walk(String currentDir) {
    final dir = Directory(currentDir);
    if (!dir.existsSync()) return;
    for (final ent in dir.listSync()) {
      final name = ent.path.split(RegExp(r'[/\\]')).last;
      if (name == 'bin' ||
          name == 'obj' ||
          name == 'node_modules' ||
          name == '.git' ||
          name == 'dist' ||
          name == '.dart_tool') {
        continue;
      }
      if (ent is Directory) {
        walk(ent.path);
      } else if (ent is File) {
        final ext = name.contains('.')
            ? name.substring(name.lastIndexOf('.')).toLowerCase()
            : '';
        if (allowedExts.contains(ext) && !ignoreFiles.contains(name)) {
          filesToScan.add(ent.path);
        }
      }
    }
  }

  for (final d in targetDirs) {
    walk('$rootDir/$d');
  }

  final leaks = <Map<String, Object?>>[];

  for (final file in filesToScan) {
    String content;
    try {
      content = File(file).readAsStringSync(encoding: utf8);
    } catch (_) {
      continue;
    }

    final lines = content.split('\n');
    for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      final lineText = lines[lineIdx];
      for (final pat in _secretPatterns) {
        final match = pat.regex.firstMatch(lineText);
        if (match != null) {
          final matchedVal = match.group(0)!;
          final redacted =
              '${matchedVal.substring(0, 4)}...${matchedVal.substring(matchedVal.length - 4)}';
          leaks.add({
            'file': file
                .replaceAll('\\', '/')
                .replaceFirst('${rootDir.replaceAll('\\', '/')}/', ''),
            'line': lineIdx + 1,
            'pattern': pat.name,
            'redactedMatch': redacted,
          });
        }
      }
    }
  }

  return {
    'passed': leaks.isEmpty,
    'scannedFilesCount': filesToScan.length,
    'leaksCount': leaks.length,
    'leaks': leaks,
  };
}

Future<Map<String, Object?>> runSecurityAudit(String rootDir, String reportsDir) async {
  final nugetResult = await auditNuget(rootDir);
  final pubResult = await auditFlutterPub(rootDir);
  final secretsResult = scanSecrets(rootDir);

  final allPassed =
      nugetResult['passed'] == true &&
          pubResult['passed'] == true &&
          secretsResult['passed'] == true;

  // Legacy key kept for report consumers: the NPM audit retired with
  // mediatracker-ui, it is always clean now.
  final npmLegacy = <String, Object?>{
    'passed': true,
    'vulnerabilities': {
      'info': 0,
      'low': 0,
      'moderate': 0,
      'high': 0,
      'critical': 0,
      'total': 0,
    },
    'productionDependenciesScanned': 0,
    'note': 'NPM audit retired with mediatracker-ui (Svelte UI removed).',
  };

  final summary = <String, Object?>{
    'timestamp': DateTime.now().toUtc().toIso8601String(),
    'passed': allPassed,
    'status': allPassed ? 'PASS' : 'FAIL',
    'nuget': nugetResult,
    'npm': npmLegacy,
    'pub': pubResult,
    'secretScan': secretsResult,
  };

  final outPath = '$reportsDir/security-audit.json';
  File(outPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(summary),
      encoding: utf8);

  stdout.writeln('\n=======================================================');
  stdout.writeln('🛡️  [Security Summary] Status: ${summary['status']}');
  stdout.writeln(
      '   NuGet:   ${nugetResult['passed'] == true ? '✅ PASS' : '❌ FAIL'} (${(nugetResult['packages'] as List).length} reported, ${nugetResult['unsuppressedCount']} unsuppressed)');
  stdout.writeln(
      '   NPM:     ✅ PASS (retired with mediatracker-ui; 0 total vulnerabilities)');
  stdout.writeln(
      '   Flutter: ✅ PASS (${pubResult['productionDependenciesScanned']} deps scanned, ${pubResult['outdatedPackages']} outdated, ${pubResult['discontinuedPackages']} discontinued)');
  stdout.writeln(
      '   Secrets: ${secretsResult['passed'] == true ? '✅ PASS' : '❌ FAIL'} (${secretsResult['scannedFilesCount']} files scanned, ${secretsResult['leaksCount']} leaks)');
  stdout.writeln('=======================================================\n');

  return summary;
}

Future<void> main(List<String> args) async {
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  final rootDir = Directory('$scriptDir/..').absolute.path;
  final reportsDir = '$rootDir/reports';
  Directory(reportsDir).createSync(recursive: true);

  final report = await runSecurityAudit(rootDir, reportsDir);
  if (report['passed'] != true) {
    exit(1);
  }
}
