// scripts/inspect_sqlite_health.dart
//
// Inspects SQLite database file health, WAL size, freelist ratio, and page
// integrity. Uses the project's native sqlite3 via scripts/sqlite_ffi.dart
// against an explicit disposable fixture, using a read-only connection.

import 'dart:convert';
import 'dart:io';

import 'audit_arguments.dart';
import 'sqlite_ffi.dart';

Object? _firstValue(List<Map<String, Object?>> rows) {
  if (rows.isEmpty) return null;
  return rows.first.values.first;
}

int _toInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

Map<String, Object?> inspectSqliteHealth(
  String rootDir,
  String reportsDir,
  String dbPath,
) {
  bool protected(String path) => path
      .split(RegExp(r'[/\\]'))
      .any((part) => part.toLowerCase() == 'databases');
  if (protected(File(dbPath).absolute.path) ||
      protected(File(dbPath).resolveSymbolicLinksSync())) {
    throw ArgumentError('Use an isolated SQLite fixture');
  }
  final stat = File(dbPath).statSync();
  final dbSizeKb = _round2(stat.size / 1024);

  final walPath = '$dbPath-wal';
  final walSizeKb = File(walPath).existsSync()
      ? _round2(File(walPath).statSync().size / 1024)
      : 0;

  final shmPath = '$dbPath-shm';
  final shmSizeKb = File(shmPath).existsSync()
      ? _round2(File(shmPath).statSync().size / 1024)
      : 0;

  // Read-only connection for all inspection PRAGMAs.
  final db = SqliteDb.open(dbPath, readOnly: true);
  final int pageCount, pageSize, freelistCount;
  final String integrityStatus;
  try {
    pageCount = _toInt(_firstValue(db.query('PRAGMA page_count;')));
    pageSize = _toInt(_firstValue(db.query('PRAGMA page_size;')));
    freelistCount = _toInt(_firstValue(db.query('PRAGMA freelist_count;')));
    integrityStatus = db
        .query('PRAGMA integrity_check;')
        .map((row) => row.values.first)
        .join('\n');
  } finally {
    db.close();
  }

  final freePagePercent = pageCount > 0
      ? _round2((freelistCount / pageCount) * 100)
      : 0.0;
  final freelistAboveThreshold = freePagePercent > 15 || freelistCount > 100;
  final status = integrityStatus != 'ok'
      ? 'FAIL'
      : freelistAboveThreshold
      ? 'WARN'
      : 'PASS';

  final report = <String, Object?>{
    'dbPath': File(dbPath).absolute.path
        .replaceAll('\\', '/')
        .replaceFirst('${rootDir.replaceAll('\\', '/')}/', ''),
    'dbSizeKb': dbSizeKb,
    'walSizeKb': walSizeKb,
    'shmSizeKb': shmSizeKb,
    'pageSize': pageSize,
    'pageCount': pageCount,
    'freelistCount': freelistCount,
    'freePagePercent': freePagePercent,
    'integrityStatus': integrityStatus,
    'freelistAboveThreshold': freelistAboveThreshold,
    'status': status,
    'inspectedAt': DateTime.now().toUtc().toIso8601String(),
  };

  final outputPath = '$reportsDir/sqlite-health.json';
  File(outputPath).writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );

  stdout.writeln('\n🗄️  [SQLite Health] DB: ${report['dbPath']}');
  stdout.writeln(
    '   Size: $dbSizeKb KiB | WAL: $walSizeKb KiB | Pages: $pageCount (Size: $pageSize B)',
  );
  stdout.writeln(
    '   Freelist Pages: $freelistCount | Free pages: $freePagePercent%',
  );
  stdout.writeln(
    '   Integrity: $integrityStatus | High freelist: $freelistAboveThreshold ($status)',
  );

  return report;
}

double _round2(num value) => (value * 100).roundToDouble() / 100;

Future<void> main(List<String> arguments) async {
  final (:args, :reportsDir) = auditArguments(arguments);
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  var rootDir = Directory('$scriptDir/..').absolute.path;
  if (rootDir.endsWith('/') || rootDir.endsWith('\\')) {
    rootDir = rootDir.substring(0, rootDir.length - 1);
  }
  Directory(reportsDir).createSync(recursive: true);

  try {
    if (args.length != 1)
      throw ArgumentError('Pass the path to an isolated SQLite fixture');
    final report = inspectSqliteHealth(rootDir, reportsDir, args.single);
    if (report['status'] == 'FAIL') exitCode = 1;
  } catch (err) {
    stderr.writeln('❌ SQLite Health inspection failed: $err');
    exit(1);
  }
}
