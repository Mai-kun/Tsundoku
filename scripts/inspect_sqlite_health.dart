// scripts/inspect_sqlite_health.dart
//
// Inspects SQLite database file health, WAL size, fragmentation, and page
// integrity. Uses the project's native sqlite3 via scripts/sqlite_ffi.dart
// instead of the sqlite3 CLI. Databases under the user's Databases/ folder
// are only ever opened read-only (no wal_checkpoint there).

import 'dart:convert';
import 'dart:io';
import 'sqlite_ffi.dart';

String? findDatabasePath(String rootDir, String reportsDir, String? cliArg) {
  if (cliArg != null && cliArg.isNotEmpty && File(cliArg).existsSync()) {
    return File(cliArg).absolute.path;
  }

  final candidates = [
    '$reportsDir/tracker.db',
    '$rootDir/data/tracker.dev.db',
    '$rootDir/data/tracker.db',
    '$rootDir/MediaTracker.Server/verify-data/tracker.db',
    '$rootDir/data-dev/tracker.db',
  ];

  for (final c in candidates) {
    if (File(c).existsSync()) return c;
  }
  return null;
}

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

bool _isUnderDatabases(String dbPath) {
  final normalized = dbPath.replaceAll('\\', '/');
  final segments = normalized.split('/');
  return segments.any((s) => s.toLowerCase() == 'databases');
}

Map<String, Object?> inspectSqliteHealth(String rootDir, String reportsDir,
    {String? targetDb}) {
  final dbPath = targetDb ?? findDatabasePath(rootDir, reportsDir, null);
  if (dbPath == null || !File(dbPath).existsSync()) {
    throw StateError('Database file not found at $dbPath');
  }

  final stat = File(dbPath).statSync();
  final dbSizeKb = _round2(stat.size / 1024);

  final walPath = '$dbPath-wal';
  final walSizeKb =
      File(walPath).existsSync() ? _round2(File(walPath).statSync().size / 1024) : 0;

  final shmPath = '$dbPath-shm';
  final shmSizeKb =
      File(shmPath).existsSync() ? _round2(File(shmPath).statSync().size / 1024) : 0;

  // Read-only connection for all inspection PRAGMAs.
  final db = SqliteDb.open(dbPath, readOnly: true);
  final pageCount = _toInt(_firstValue(db.query('PRAGMA page_count;')));
  final pageSizeRaw = _toInt(_firstValue(db.query('PRAGMA page_size;')), 4096);
  final pageSize = pageSizeRaw == 0 ? 4096 : pageSizeRaw;
  final freelistCount = _toInt(_firstValue(db.query('PRAGMA freelist_count;')));
  final integrityRaw = (_firstValue(db.query('PRAGMA integrity_check;')) ?? '')
      .toString();
  db.close();

  // Passive WAL checkpoint needs a writable connection; skip it for the
  // protected offline databases.
  var checkpointRaw = '';
  if (!_isUnderDatabases(dbPath)) {
    try {
      final rw = SqliteDb.open(dbPath);
      final rows = rw.query('PRAGMA wal_checkpoint(PASSIVE);');
      rw.close();
      if (rows.isNotEmpty) {
        checkpointRaw = rows.first.values
            .map((v) => _toInt(v).toString())
            .join('|');
      }
    } on SqliteException {
      checkpointRaw = '';
    }
  } else {
    checkpointRaw = '';
  }

  final integrityStatus =
      integrityRaw.toLowerCase().contains('ok') ? 'ok' : integrityRaw;

  final fragmentationPercent =
      pageCount > 0 ? _round2((freelistCount / pageCount) * 100) : 0.0;
  final needsVacuum = fragmentationPercent > 15 || freelistCount > 100;
  final status = needsVacuum ? 'WARN' : 'PASS';
  final recommendation = needsVacuum
      ? 'Фрагментация превышает порог. Рекомендуется выполнить PRAGMA vacuum; для сжатия базы.'
      : 'База данных компактна и дефрагментирована. Оптимизация VACUUM не требуется.';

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
    'fragmentationPercent': fragmentationPercent,
    'integrityStatus': integrityStatus,
    'walCheckpoint': checkpointRaw.isEmpty ? '0|0|0' : checkpointRaw,
    'needsVacuum': needsVacuum,
    'status': status,
    'recommendation': recommendation,
    'inspectedAt': DateTime.now().toUtc().toIso8601String(),
  };

  final outputPath = '$reportsDir/sqlite-health.json';
  File(outputPath).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8);

  stdout.writeln('\n🗄️  [SQLite Health] DB: ${report['dbPath']}');
  stdout.writeln(
      '   Size: $dbSizeKb KB | WAL: $walSizeKb KB | Pages: $pageCount (Size: $pageSize B)');
  stdout.writeln(
      '   Freelist Pages: $freelistCount | Fragmentation: $fragmentationPercent%');
  stdout.writeln(
      '   Integrity: $integrityStatus | Needs VACUUM: $needsVacuum ($status)');

  return report;
}

double _round2(num value) => (value * 100).roundToDouble() / 100;

Future<void> main(List<String> args) async {
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  var rootDir = Directory('$scriptDir/..').absolute.path;
  if (rootDir.endsWith('/') || rootDir.endsWith('\\')) {
    rootDir = rootDir.substring(0, rootDir.length - 1);
  }
  final reportsDir = '$rootDir/reports';
  Directory(reportsDir).createSync(recursive: true);

  try {
    final targetDb =
        args.isNotEmpty && File(args[0]).existsSync() ? args[0] : null;
    inspectSqliteHealth(rootDir, reportsDir, targetDb: targetDb);
  } catch (err) {
    stderr.writeln('❌ SQLite Health inspection failed: $err');
    exit(1);
  }
}
