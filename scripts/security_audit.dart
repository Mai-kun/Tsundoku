// scripts/security_audit.dart
//
// NuGet and Pub advisories, Flutter dependency drift, and a secret heuristic.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Reads the generated Pub lockfile's package records. Only public pub.dev
/// identifiers and their locked versions are sent to the advisory service.
List<({String name, String version, String source, String? registry})>
readPubLock(String text) {
  final packages =
      <({String name, String version, String source, String? registry})>[];
  final lines = text.split(RegExp(r'\r?\n'));
  final start = lines.indexOf('packages:');
  if (start < 0)
    throw const FormatException('Missing Pub lockfile packages section');
  final entry = RegExp(r'^  ([a-z0-9_]+):$');
  String? name, version, source, registry;
  void addPackage() {
    final package = name;
    if (package == null) return;
    final locked = version;
    final origin = source;
    if (locked == null ||
        locked.isEmpty ||
        origin == null ||
        origin.isEmpty ||
        (origin == 'hosted' && registry == null)) {
      throw FormatException('Incomplete Pub lockfile record for $package');
    }
    packages.add((
      name: package,
      version: locked,
      source: origin,
      registry: registry,
    ));
  }

  String value(String line) => line
      .substring(line.indexOf(':') + 1)
      .trim()
      .replaceAll(RegExp('^(["\'])|(["\'])\$'), '');
  for (final line in lines.skip(start + 1)) {
    if (line == 'sdks:') break;
    final match = entry.firstMatch(line);
    if (match != null) {
      addPackage();
      name = match[1];
      version = source = registry = null;
    } else if (line.startsWith('    source: ')) {
      source = value(line);
    } else if (line.startsWith('    version: ')) {
      version = value(line);
    } else if (line.startsWith('      url: ')) {
      registry = value(line);
    } else if (line.startsWith('  ') && !line.startsWith('    ')) {
      throw FormatException('Malformed Pub lockfile package entry: $line');
    }
  }
  addPackage();
  if (packages.isEmpty ||
      packages.map((package) => package.name).toSet().length !=
          packages.length) {
    throw const FormatException('Empty or duplicate Pub lockfile packages');
  }
  return packages;
}

Future<Map<String, Object?>> auditPubAdvisories(
  String lockfile, {
  Uri? endpoint,
}) async {
  const provider = 'OSV Pub';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final locked = readPubLock(File(lockfile).readAsStringSync());
    final public = locked
        .where(
          (package) =>
              package.source == 'hosted' &&
              (package.registry == 'https://pub.dev' ||
                  package.registry == 'https://pub.dartlang.org'),
        )
        .toList();
    final unsupported = locked
        .where((package) => !public.contains(package))
        .map(
          (package) => {
            'name': package.name,
            'version': package.version,
            'source': package.source,
          },
        )
        .toList();
    if (public.isEmpty)
      throw StateError('No public hosted Pub versions to query');

    const timeout = Duration(seconds: 30);
    final request = await client
        .postUrl(endpoint ?? Uri.https('api.osv.dev', '/v1/querybatch'))
        .timeout(timeout);
    request.headers.contentType = ContentType.json;
    request.write(
      jsonEncode({
        'queries': [
          for (final package in public)
            {
              'package': {'ecosystem': 'Pub', 'name': package.name},
              'version': package.version,
            },
        ],
      }),
    );
    final response = await request.close().timeout(timeout);
    final body = await utf8.decodeStream(response).timeout(timeout);
    if (response.statusCode != 200)
      throw HttpException('OSV returned HTTP ${response.statusCode}');
    final results =
        (jsonDecode(body) as Map<String, dynamic>)['results'] as List;
    if (results.length != public.length)
      throw const FormatException('Incomplete OSV batch results');

    final matches = <Map<String, Object?>>[];
    final noMatch = <String>[];
    for (final (index, raw) in results.indexed) {
      final result = raw as Map<String, dynamic>;
      if (result.containsKey('next_page_token'))
        throw const FormatException('OSV returned a partial page');
      if (result.keys.any((key) => key != 'vulns')) {
        throw const FormatException('Unexpected OSV result fields');
      }
      final advisories = (result['vulns'] as List?) ?? const [];
      final package = public[index];
      if (advisories.isEmpty) {
        noMatch.add(package.name);
        continue;
      }
      final ids = advisories
          .map((entry) => (entry as Map)['id'] as String)
          .toList();
      if (ids.any((id) => id.isEmpty))
        throw const FormatException('OSV advisory has no identifier');
      matches.add({
        'name': package.name,
        'version': package.version,
        'advisoryIds': ids,
      });
    }
    return {
      'provider': provider,
      'status': matches.isEmpty ? 'PASS' : 'FAIL',
      'queriedVersions': public.length,
      'affectedVersions': matches,
      'noMatchingAdvisory': noMatch,
      'outsideFeedScope': unsupported,
      'note': 'No matching record can mean no advisory or absent upstream coverage. SDK and private sources are outside the feed.',
    };
  } catch (error) {
    return {'provider': provider, 'status': 'ERROR', 'error': error.toString()};
  } finally {
    client.close(force: true);
  }
}

final _networkFailure = RegExp(
  r'failed host lookup|name resolution|no such host|unable to load the service index|'
  r'connection (?:refused|reset|timed out)|network is unreachable|socketexception|'
  r'got socket error|temporary failure|(?:http|status code)[ :=]+(?:429|50[234])\b',
  caseSensitive: false,
);

typedef DependencyAttempt = ({
  String stdoutText,
  Map<String, Object?> evidence,
  String? failure,
});

Future<DependencyAttempt> _dependencyAttempt(
  String executable,
  List<String> arguments,
  String cwd,
  String logPrefix,
  Duration deadline, {
  required bool shell,
}) async {
  final timer = Stopwatch()..start();
  final output = StringBuffer();
  final errors = StringBuffer();
  int? code;
  String? failure;
  try {
    final grouped = Platform.isLinux;
    final process = await Process.start(
      grouped ? 'setsid' : executable,
      grouped ? ['--wait', executable, ...arguments] : arguments,
      workingDirectory: cwd,
      runInShell: shell,
    );
    const decoder = Utf8Decoder(allowMalformed: true);
    final out = decoder.bind(process.stdout).listen(output.write);
    final err = decoder.bind(process.stderr).listen(errors.write);
    final done = Future.wait<void>([
      process.exitCode.then((value) => code = value),
      out.asFuture<void>(),
      err.asFuture<void>(),
    ]);
    try {
      await done.timeout(deadline);
    } on TimeoutException {
      failure = 'timeout';
      if (Platform.isWindows) {
        await Process.run('taskkill', ['/PID', '${process.pid}', '/T', '/F']);
      } else if (grouped) {
        await Process.run('/bin/kill', ['-KILL', '--', '-${process.pid}']);
      } else {
        process.kill(ProcessSignal.sigkill);
      }
      try {
        await done.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        errors.writeln(
          'Timed out waiting for process or output pipes to close',
        );
      } finally {
        await out.cancel();
        await err.cancel();
      }
    }
    failure ??= switch ((code, '$output\n$errors')) {
      (_, final diagnostics) when _networkFailure.hasMatch(diagnostics) =>
        'networkUnavailable',
      (_, final diagnostics)
          when RegExp(r'\bNU190[05]\b').hasMatch(diagnostics) =>
        'feedUnavailable',
      (0, _) => null,
      _ => 'toolFailure',
    };
  } on ProcessException catch (error) {
    failure ??= 'toolFailure';
    errors.writeln(error);
  }
  File('$logPrefix.stdout.log').writeAsStringSync('$output');
  File('$logPrefix.stderr.log').writeAsStringSync('$errors');
  return (
    stdoutText: '$output',
    failure: failure,
    evidence: {
      'command': [executable, ...arguments],
      'workingDirectory': cwd,
      'elapsedMs': timer.elapsedMilliseconds,
      'exitCode': code,
      if (failure != null) 'failureKind': failure,
      'stdout': File('$logPrefix.stdout.log').uri.pathSegments.last,
      'stderr': File('$logPrefix.stderr.log').uri.pathSegments.last,
    },
  );
}

Future<({DependencyAttempt result, List<Map<String, Object?>> attempts})>
runDependencyTool(
  String executable,
  List<String> arguments,
  String cwd,
  String logPrefix, {
  bool shell = false,
  Duration deadline = const Duration(minutes: 3),
}) async {
  final first = await _dependencyAttempt(
    executable,
    arguments,
    cwd,
    '$logPrefix-1',
    deadline,
    shell: shell,
  );
  if (first.failure != 'networkUnavailable') {
    return (result: first, attempts: [first.evidence]);
  }
  await Future<void>.delayed(const Duration(seconds: 2));
  final second = await _dependencyAttempt(
    executable,
    arguments,
    cwd,
    '$logPrefix-2',
    deadline,
    shell: shell,
  );
  return (result: second, attempts: [first.evidence, second.evidence]);
}

Future<Map<String, Object?>> auditNuget(
  String rootDir,
  String reportsDir,
) async {
  final run = await runDependencyTool(
    'dotnet',
    [
      'list',
      'MediaTracker.slnx',
      'package',
      '--vulnerable',
      '--include-transitive',
      '--format',
      'json',
      '--output-version',
      '1',
    ],
    rootDir,
    '$reportsDir/nuget',
  );
  if (run.result.failure case final String failure) {
    return {
      'status': 'ERROR',
      'failureKind': failure,
      'attempts': run.attempts,
    };
  }
  final packages = <Map<String, Object?>>[];
  try {
    final report = jsonDecode(run.result.stdoutText) as Map<String, dynamic>;
    final projects = (report['projects'] as List).cast<Map>();
    final sources = report['sources'] as List;
    final solution = File('$rootDir/MediaTracker.slnx').readAsStringSync();
    final expectedProjects = _solutionProjects(solution);
    final projectPaths = projects
        .map((project) => (project['path'] as String).replaceAll('\\', '/'))
        .toList();
    if (report['version'] != 1 ||
        expectedProjects.isEmpty ||
        projects.length != expectedProjects.length ||
        !expectedProjects.every(
          (expected) => projectPaths.any(
            (actual) => actual == expected || actual.endsWith('/$expected'),
          ),
        ) ||
        sources.isEmpty ||
        (report['problems'] as List? ?? const []).isNotEmpty) {
      throw const FormatException('Incomplete NuGet advisory report');
    }
    for (final project in projects) {
      // NuGet v1 omits frameworks entirely for projects without advisories.
      for (final framework in project['frameworks'] as List? ?? const []) {
        for (final package in [
          ...?framework['topLevelPackages'] as List?,
          ...?framework['transitivePackages'] as List?,
        ]) {
          final advisories = package['vulnerabilities'] as List? ?? [];
          if (advisories.isNotEmpty) {
            packages.add({
              'project': File(project['path'] as String).uri.pathSegments.last,
              'framework': framework['framework'],
              'name': package['id'],
              'resolved': package['resolvedVersion'],
              'advisories': advisories,
            });
          }
        }
      }
    }
    return {
      'status': packages.isEmpty ? 'PASS' : 'FAIL',
      'projectsScanned': projects.length,
      'sourcesListed': sources.length,
      'packages': packages,
      'attempts': run.attempts,
    };
  } catch (error) {
    return {
      'status': 'ERROR',
      'failureKind': 'invalidResult',
      'error': '$error',
      'attempts': run.attempts,
    };
  }
}

List<String> _solutionProjects(String solution) =>
    RegExp(r'<Project\s+Path="([^"]+)"')
        .allMatches(solution)
        .map((match) => match[1]!.replaceAll('\\', '/'))
        .toList();

final _nugetVersion = RegExp(
  r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:\.(\d+))?(-[\w.-]+)?(?:\+[\w.-]+)?$',
);

int _compareNugetVersions(RegExpMatch a, RegExpMatch b) {
  for (var field = 1; field <= 4; field++) {
    final order = int.parse(a[field] ?? '0')
        .compareTo(int.parse(b[field] ?? '0'));
    if (order != 0) return order;
  }
  return (a[5] == null ? 1 : 0).compareTo(b[5] == null ? 1 : 0);
}

Future<Map<String, Object?>> evaluateNugetDrift(
  String inventory,
  String solution,
  Future<List<String>> Function(String name) versionsFor,
) async {
  final records = <Map<String, String>>[];
  final expected = _solutionProjects(solution);
  try {
    final report = jsonDecode(inventory) as Map;
    final projects = (report['projects'] as List).cast<Map>();
    final missing = expected.toSet();
    if (report['version'] != 1 ||
        missing.isEmpty ||
        (report['problems'] as List? ?? const []).isNotEmpty) {
      throw const FormatException('Incomplete NuGet inventory');
    }
    for (final project in projects) {
      final path = (project['path'] as String).replaceAll('\\', '/');
      final match = expected.singleWhere(
        (candidate) => path == candidate || path.endsWith('/$candidate'),
      );
      final frameworks = (project['frameworks'] as List).cast<Map>();
      if (!missing.remove(match) || frameworks.isEmpty) {
        throw const FormatException('Duplicate project or missing frameworks');
      }
      for (final framework in frameworks) {
        final target = framework['framework'] as String;
        if (target.isEmpty)
          throw const FormatException('Missing framework name');
        for (final (key, kind) in const [
          ('topLevelPackages', 'direct'),
          ('transitivePackages', 'transitive'),
        ]) {
          for (final package
              in (framework[key] as List? ?? const []).cast<Map>()) {
            final id = package['id'] as String;
            final resolved = package['resolvedVersion'] as String;
            if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(id) ||
                _nugetVersion.firstMatch(resolved) == null) {
              throw const FormatException(
                'Missing or invalid package identity',
              );
            }
            records.add({
              'project': match,
              'framework': target,
              'kind': kind,
              'name': id,
              'resolved': resolved,
            });
          }
        }
      }
    }
    if (missing.isNotEmpty || records.isEmpty) {
      throw FormatException(
        'Incomplete NuGet inventory. Missing projects: $missing',
      );
    }
  } catch (error) {
    return {
      'status': 'ERROR',
      'failureKind': 'invalidResult',
      'error': '$error',
    };
  }

  final ids =
      records.map((record) => record['name']!.toLowerCase()).toSet().toList()
        ..sort();
  final latest = <String, RegExpMatch>{};
  final prereleaseOnly = <String>[];
  final unknown = <Map<String, String>>[];
  for (var first = 0; first < ids.length; first += 8) {
    await Future.wait(
      ids.skip(first).take(8).map((id) async {
        try {
          final versions = (await versionsFor(id))
              .map(_nugetVersion.firstMatch)
              .toList();
          if (versions.isEmpty || versions.contains(null)) {
            throw const FormatException(
              'No valid version inventory from the feed',
            );
          }
          final stable =
              versions
                  .whereType<RegExpMatch>()
                  .where((entry) => entry[5] == null)
                  .toList()
                ..sort(_compareNugetVersions);
          if (stable.isEmpty) {
            prereleaseOnly.add(id);
          } else {
            latest[id] = stable.last;
          }
        } catch (error) {
          unknown.add({
            'package': id,
            'kind': _nugetMetadataFailure(error),
            'reason': '$error',
          });
        }
      }),
    );
  }
  final updates = <Map<String, String>>[];
  for (final record in records) {
    final stable = latest[record['name']!.toLowerCase()];
    if (stable != null &&
        _compareNugetVersions(
              stable,
              _nugetVersion.firstMatch(record['resolved']!)!,
            ) >
            0) {
      updates.add({...record, 'latestListedStable': stable[0]!});
    }
  }
  return {
    'status': unknown.isEmpty ? 'INFORMATIONAL' : 'ERROR',
    if (unknown.isNotEmpty) 'failureKind': 'incompleteMetadata',
    'projectsScanned': expected.length,
    'resolvedEntries': records.length,
    'uniquePackages': ids.length,
    'possibleUpdates': updates,
    'onlyListedPrereleases': prereleaseOnly..sort(),
    'unknownPackages': unknown
      ..sort((a, b) => a['package']!.compareTo(b['package']!)),
  };
}

String _nugetMetadataFailure(Object error) => switch (error) {
  TimeoutException() => 'timeout',
  SocketException() || HandshakeException() => 'networkUnavailable',
  FormatException() || TypeError() => 'invalidResult',
  _ => 'feedUnavailable',
};

Future<Map<String, Object?>> auditNugetDrift(
  String rootDir,
  String reportsDir,
) async {
  const serviceIndex = 'https://api.nuget.org/v3/index.json';
  final run = await runDependencyTool(
    'dotnet',
    [
      'list',
      'MediaTracker.slnx',
      'package',
      '--no-restore',
      '--include-transitive',
      '--format',
      'json',
      '--output-version',
      '1',
    ],
    rootDir,
    '$reportsDir/nuget-inventory',
  );
  if (run.result.failure case final String failure) {
    return {
      'status': 'ERROR',
      'failureKind': failure,
      'attempts': run.attempts,
    };
  }
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  Future<Map> read(Uri uri) async {
    final request = await http.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException(
        'Public NuGet metadata HTTP ${response.statusCode}',
        uri: uri,
      );
    }
    return jsonDecode(await utf8.decoder.bind(response).join()) as Map;
  }

  Future<Map> metadata(Uri uri) =>
      read(uri).timeout(const Duration(seconds: 20));
  try {
    final index = await metadata(Uri.parse(serviceIndex));
    final resource = (index['resources'] as List).cast<Map>().firstWhere(
      (entry) => entry['@type'] == 'SearchAutocompleteService/3.5.0',
      orElse: () =>
          throw const FormatException('NuGet autocomplete metadata is missing'),
    );
    final autocomplete = Uri.parse(resource['@id'] as String);
    if (autocomplete.scheme != 'https') {
      throw const FormatException('NuGet autocomplete must use HTTPS');
    }
    final result = await evaluateNugetDrift(
      run.result.stdoutText,
      File('$rootDir/MediaTracker.slnx').readAsStringSync(),
      (id) async {
        final data = await metadata(
          autocomplete.replace(
            queryParameters: {
              'id': id,
              'prerelease': 'true',
              'semVerLevel': '2.0.0',
            },
          ),
        );
        return (data['data'] as List).cast<String>();
      },
    );
    return {...result, 'feed': serviceIndex, 'attempts': run.attempts};
  } catch (error) {
    return {
      'status': 'ERROR',
      'failureKind': _nugetMetadataFailure(error),
      'feed': serviceIndex,
      'error': '$error',
      'attempts': run.attempts,
    };
  } finally {
    http.close(force: true);
  }
}

Future<Map<String, Object?>> auditFlutterPub(
  String rootDir,
  String reportsDir,
) async {
  stdout.writeln(
    '🔍 [Security] Auditing Flutter dependencies (flutter pub outdated)...',
  );
  final run = await runDependencyTool(
    'flutter',
    ['pub', 'outdated', '--json'],
    '$rootDir/tsundoku-flutter',
    '$reportsDir/pub',
    shell: Platform.isWindows,
  );
  if (run.result.failure case final String failure) {
    return {
      'status': 'ERROR',
      'failureKind': failure,
      'attempts': run.attempts,
    };
  }
  try {
    final raw = run.result.stdoutText;
    final report = jsonDecode(raw.substring(raw.indexOf('{'))) as Map;
    final packages = (report['packages'] as List).cast<Map>();
    var outdated = 0;
    var current = 0;
    var unresolved = 0;
    var discontinued = 0;
    for (final package in packages) {
      if (package['package'] is! String ||
          !package.containsKey('current') ||
          !package.containsKey('upgradable') ||
          package['isDiscontinued'] is! bool) {
        throw const FormatException('Incomplete Pub package record');
      }
      final locked = (package['current'] as Map?)?['version'] as String?;
      final upgradable = (package['upgradable'] as Map?)?['version'] as String?;
      if (locked == null || upgradable == null) {
        unresolved++;
      } else if (locked != upgradable) {
        outdated++;
      } else {
        current++;
      }
      if (package['isDiscontinued'] as bool) discontinued++;
    }
    return {
      'status': 'INFORMATIONAL',
      'dependenciesListed': packages.length,
      'outdatedPackages': outdated,
      'upToDatePackages': current,
      'unresolvedPackages': unresolved,
      'discontinuedPackages': discontinued,
      'note':
          'Dependency drift only. Security results are reported separately.',
      'attempts': run.attempts,
    };
  } catch (error) {
    return {
      'status': 'ERROR',
      'failureKind': 'invalidResult',
      'error': '$error',
      'attempts': run.attempts,
    };
  }
}

class _SecretPattern {
  final String name;
  final RegExp regex;
  const _SecretPattern(this.name, this.regex);
}

final List<_SecretPattern> _secretPatterns = [
  _SecretPattern(
    'Stripe Live Secret Key',
    RegExp(r'\bsk_live_[0-9a-zA-Z]{24,}\b'),
  ),
  _SecretPattern('Google API Key', RegExp(r'\bAIzaSy[0-9A-Za-z\-_]{33}\b')),
  _SecretPattern('AWS Access Key ID', RegExp(r'\bAKIA[0-9A-Z]{16}\b')),
  _SecretPattern(
    'GitHub Personal Access Token',
    RegExp(r'\b(?:ghp|gho|ghu|ghs|ghr)_[0-9a-zA-Z]{36,}\b'),
  ),
  _SecretPattern('Slack Token', RegExp(r'\bxox[baprs]-[0-9a-zA-Z]{10,}\b')),
  _SecretPattern(
    'Private RSA/OpenSSH Key',
    RegExp(r'-----BEGIN (?:RSA|EC|OPENSSH|PGP|PRIVATE) KEY-----'),
  ),
];

Map<String, Object?> scanSecrets(String rootDir) {
  stdout.writeln(
    '🔍 [Security] Scanning codebase for leaked secrets and private keys...',
  );
  final targetDirs = [
    'MediaTracker.Server',
    'MediaTracker.Benchmarks',
    'MediaTracker.Tests',
    'tsundoku-flutter/lib',
    'tsundoku-flutter/test',
    'scripts',
    '.github',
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
  final readErrors = <String>[];

  for (final file in filesToScan) {
    String content;
    try {
      content = File(file).readAsStringSync(encoding: utf8);
    } on FileSystemException {
      readErrors.add(file);
      continue;
    } on FormatException {
      readErrors.add(file);
      continue;
    }

    final lines = content.split('\n');
    for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      final lineText = lines[lineIdx];
      for (final pat in _secretPatterns) {
        final match = pat.regex.firstMatch(lineText);
        if (match != null) {
          leaks.add({
            'file': file
                .replaceAll('\\', '/')
                .replaceFirst('${rootDir.replaceAll('\\', '/')}/', ''),
            'line': lineIdx + 1,
            'pattern': pat.name,
          });
        }
      }
    }
  }

  return {
    'status': readErrors.isNotEmpty || filesToScan.isEmpty
        ? 'ERROR'
        : leaks.isEmpty
        ? 'PASS'
        : 'FAIL',
    'readErrors': readErrors,
    'scannedFilesCount': filesToScan.length - readErrors.length,
    'leaksCount': leaks.length,
    'leaks': leaks,
  };
}

Future<Map<String, Object?>> runSecurityAudit(
  String rootDir,
  String reportsDir,
) async {
  final nugetResult = await auditNuget(rootDir, reportsDir);
  final nugetDrift = await auditNugetDrift(rootDir, reportsDir);
  final pubResult = await auditFlutterPub(rootDir, reportsDir);
  final pubAdvisories = await auditPubAdvisories(
    '$rootDir/tsundoku-flutter/pubspec.lock',
  );
  final secretsResult = scanSecrets(rootDir);

  final allPassed =
      nugetResult['status'] == 'PASS' &&
      nugetDrift['status'] == 'INFORMATIONAL' &&
      pubResult['status'] == 'INFORMATIONAL' &&
      pubAdvisories['status'] == 'PASS' &&
      secretsResult['status'] == 'PASS';
  final summary = <String, Object?>{
    'timestamp': DateTime.now().toUtc().toIso8601String(),
    'passed': allPassed,
    'status': allPassed ? 'PASS' : 'FAIL',
    'nuget': nugetResult,
    'nugetDrift': nugetDrift,
    'pub': pubResult,
    'pubAdvisories': pubAdvisories,
    'secretScan': secretsResult,
  };
  File('$reportsDir/security-audit.json')
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(summary));
  String describe(Map<String, Object?> result) {
    final kind = result['failureKind'];
    return kind == null ? '${result['status']}' : '${result['status']} ($kind)';
  }

  stdout.writeln('NuGet advisories: ${describe(nugetResult)}');
  stdout.writeln('NuGet direct and transitive drift: ${describe(nugetDrift)}');
  stdout.writeln('Flutter drift: ${describe(pubResult)}');
  stdout.writeln(
    'Flutter Pub advisories: ${pubAdvisories['status']} (${pubAdvisories['queriedVersions'] ?? 'unavailable'} versions queried)',
  );
  stdout.writeln('Secret heuristics: ${secretsResult['status']}');
  stdout.writeln('Report: $reportsDir/security-audit.json');

  return summary;
}

Future<void> main(List<String> args) async {
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  final rootDir = Directory('$scriptDir/..').absolute.path;
  if (args.length > 1 ||
      (args.isNotEmpty && !args.single.startsWith('--reports-dir='))) {
    stderr.writeln(
      'Usage: dart run scripts/security_audit.dart [--reports-dir=<directory>]',
    );
    exitCode = 2;
    return;
  }
  final reportsDir = args.isEmpty
      ? '$rootDir/reports'
      : args.single.substring('--reports-dir='.length);
  if (reportsDir.isEmpty) {
    stderr.writeln('Security evidence directory cannot be empty');
    exitCode = 2;
    return;
  }
  Directory(reportsDir).createSync(recursive: true);

  final report = await runSecurityAudit(rootDir, reportsDir);
  if (report['passed'] != true) {
    exit(1);
  }
}
