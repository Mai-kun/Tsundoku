// scripts/sqlite_ffi.dart
//
// Minimal SQLite access over dart:ffi for the Tsundoku dev scripts.
//
// The project already ships a native sqlite3 through the .NET backend
// (SQLitePCLRaw bundles e_sqlite3.dll into the NuGet cache / portable dist),
// so the scripts stay dependency-free: no package:sqlite3, no pubspec.
//
// Discovery order for the native library:
//   1. TSUNDOKU_SQLITE3_DLL environment variable
//   2. NuGet cache: ~/.nuget/packages/sqlitepclraw.lib.e_sqlite3/<ver>/runtimes/<rid>/native/e_sqlite3.dll
//   3. tsundoku-flutter Windows build output (sqlite3_flutter_libs)
//   4. winsqlite3.dll from System32 (Windows 10+)
//   5. Linux/macOS system sqlite via dlopen of the usual sonames
//
// Usage:
//   final db = SqliteDb.open(dbPath);              // read-write
//   final ro = SqliteDb.open(dbPath, readOnly: true);
//   for (final row in db.query('SELECT id, title FROM media')) { ... }
//   db.exec('CREATE TABLE ...');
//   db.close();
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

// ---------------------------------------------------------------------------
// C API typedefs
// ---------------------------------------------------------------------------

typedef _OpenV2C = Int32 Function(
  Pointer<Uint8> filename,
  Pointer<Pointer<Void>> db,
  Int32 flags,
  Pointer<Uint8> vfs,
);
typedef _OpenV2D = int Function(
  Pointer<Uint8> filename,
  Pointer<Pointer<Void>> db,
  int flags,
  Pointer<Uint8> vfs,
);
typedef _CloseV2C = Int32 Function(Pointer<Void> db);
typedef _CloseV2D = int Function(Pointer<Void> db);
typedef _ExecC = Int32 Function(
  Pointer<Void> db,
  Pointer<Uint8> sql,
  Pointer<Void> callback,
  Pointer<Void> arg,
  Pointer<Pointer<Uint8>> errmsg,
);
typedef _ExecD = int Function(
  Pointer<Void> db,
  Pointer<Uint8> sql,
  Pointer<Void> callback,
  Pointer<Void> arg,
  Pointer<Pointer<Uint8>> errmsg,
);
typedef _PrepareV2C = Int32 Function(
  Pointer<Void> db,
  Pointer<Uint8> sql,
  Int32 nByte,
  Pointer<Pointer<Void>> stmt,
  Pointer<Pointer<Uint8>> tail,
);
typedef _PrepareV2D = int Function(
  Pointer<Void> db,
  Pointer<Uint8> sql,
  int nByte,
  Pointer<Pointer<Void>> stmt,
  Pointer<Pointer<Uint8>> tail,
);
typedef _StepC = Int32 Function(Pointer<Void> stmt);
typedef _StepD = int Function(Pointer<Void> stmt);
typedef _FinalizeC = Int32 Function(Pointer<Void> stmt);
typedef _FinalizeD = int Function(Pointer<Void> stmt);
typedef _ResetC = Int32 Function(Pointer<Void> stmt);
typedef _ResetD = int Function(Pointer<Void> stmt);
typedef _ErrmsgC = Pointer<Uint8> Function(Pointer<Void> db);
typedef _ErrmsgD = Pointer<Uint8> Function(Pointer<Void> db);
typedef _ColumnCountC = Int32 Function(Pointer<Void> stmt);
typedef _ColumnCountD = int Function(Pointer<Void> stmt);
typedef _ColumnNameC = Pointer<Uint8> Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnNameD = Pointer<Uint8> Function(Pointer<Void> stmt, int col);
typedef _ColumnTypeC = Int32 Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnTypeD = int Function(Pointer<Void> stmt, int col);
typedef _ColumnInt64C = Int64 Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnInt64D = int Function(Pointer<Void> stmt, int col);
typedef _ColumnDoubleC = Double Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnDoubleD = double Function(Pointer<Void> stmt, int col);
typedef _ColumnTextC = Pointer<Uint8> Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnTextD = Pointer<Uint8> Function(Pointer<Void> stmt, int col);
typedef _ColumnBlobC = Pointer<Void> Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnBlobD = Pointer<Void> Function(Pointer<Void> stmt, int col);
typedef _ColumnBytesC = Int32 Function(Pointer<Void> stmt, Int32 col);
typedef _ColumnBytesD = int Function(Pointer<Void> stmt, int col);
typedef _Malloc64C = Pointer<Void> Function(Size bytes);
typedef _Malloc64D = Pointer<Void> Function(int bytes);
typedef _FreeC = Void Function(Pointer<Void> p);
typedef _FreeD = void Function(Pointer<Void> p);

// sqlite3_open_v2 flags
const int _kOpenReadOnly = 0x00000001;
const int _kOpenReadWrite = 0x00000002;
const int _kOpenCreate = 0x00000004;

// sqlite3_column_type codes
const int _kTypeNull = 5;
const int _kTypeInteger = 1;
const int _kTypeFloat = 2;
const int _kTypeText = 3;
const int _kTypeBlob = 4;

// sqlite3_step result codes
const int _kRow = 100;

// ---------------------------------------------------------------------------
// Native library discovery + bindings
// ---------------------------------------------------------------------------

class _SqliteLib {
  final DynamicLibrary dylib;
  final _OpenV2D openV2;
  final _CloseV2D closeV2;
  final _ExecD exec;
  final _PrepareV2D prepareV2;
  final _StepD step;
  final _FinalizeD finalize;
  final _ResetD reset;
  final _ErrmsgD errmsg;
  final _ColumnCountD columnCount;
  final _ColumnNameD columnName;
  final _ColumnTypeD columnType;
  final _ColumnInt64D columnInt64;
  final _ColumnDoubleD columnDouble;
  final _ColumnTextD columnText;
  final _ColumnBlobD columnBlob;
  final _ColumnBytesD columnBytes;
  final _Malloc64D malloc64;
  final _FreeD free;

  _SqliteLib._(this.dylib)
    : openV2 = dylib.lookupFunction<_OpenV2C, _OpenV2D>('sqlite3_open_v2'),
      closeV2 = dylib.lookupFunction<_CloseV2C, _CloseV2D>('sqlite3_close_v2'),
      exec = dylib.lookupFunction<_ExecC, _ExecD>('sqlite3_exec'),
      prepareV2 = dylib.lookupFunction<_PrepareV2C, _PrepareV2D>(
        'sqlite3_prepare_v2',
      ),
      step = dylib.lookupFunction<_StepC, _StepD>('sqlite3_step'),
      finalize = dylib.lookupFunction<_FinalizeC, _FinalizeD>(
        'sqlite3_finalize',
      ),
      reset = dylib.lookupFunction<_ResetC, _ResetD>('sqlite3_reset'),
      errmsg = dylib.lookupFunction<_ErrmsgC, _ErrmsgD>('sqlite3_errmsg'),
      columnCount = dylib.lookupFunction<_ColumnCountC, _ColumnCountD>(
        'sqlite3_column_count',
      ),
      columnName = dylib.lookupFunction<_ColumnNameC, _ColumnNameD>(
        'sqlite3_column_name',
      ),
      columnType = dylib.lookupFunction<_ColumnTypeC, _ColumnTypeD>(
        'sqlite3_column_type',
      ),
      columnInt64 = dylib.lookupFunction<_ColumnInt64C, _ColumnInt64D>(
        'sqlite3_column_int64',
      ),
      columnDouble = dylib.lookupFunction<_ColumnDoubleC, _ColumnDoubleD>(
        'sqlite3_column_double',
      ),
      columnText = dylib.lookupFunction<_ColumnTextC, _ColumnTextD>(
        'sqlite3_column_text',
      ),
      columnBlob = dylib.lookupFunction<_ColumnBlobC, _ColumnBlobD>(
        'sqlite3_column_blob',
      ),
      columnBytes = dylib.lookupFunction<_ColumnBytesC, _ColumnBytesD>(
        'sqlite3_column_bytes',
      ),
      malloc64 = dylib.lookupFunction<_Malloc64C, _Malloc64D>(
        'sqlite3_malloc64',
      ),
      free = dylib.lookupFunction<_FreeC, _FreeD>('sqlite3_free');

  static _SqliteLib? _instance;

  factory _SqliteLib.instance() {
    final cached = _instance;
    if (cached != null) return cached;
    final path = findSqliteLibrary();
    if (path == null) {
      throw StateError(
        'Native sqlite3 library not found. Set TSUNDOKU_SQLITE3_DLL to the full path of '
        'e_sqlite3.dll (NuGet: sqlitepclraw.lib.e_sqlite3) or another sqlite3 shared library.',
      );
    }
    final lib = _bind(DynamicLibrary.open(path));
    _instance = lib;
    return lib;
  }

  static _SqliteLib _bind(DynamicLibrary dylib) => _SqliteLib._(dylib);
}

/// Returns the resolved path of the native sqlite3 library, or null when absent.
String? findSqliteLibrary() {
  final candidates = <String>[];

  final env = Platform.environment['TSUNDOKU_SQLITE3_DLL'];
  if (env != null && env.isNotEmpty) candidates.add(env);

  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (home != null && home.isNotEmpty) {
    final pkgRoot = Directory(
      '$home/.nuget/packages/sqlitepclraw.lib.e_sqlite3',
    );
    if (pkgRoot.existsSync()) {
      final versions = pkgRoot.listSync().whereType<Directory>().toList()
        ..sort((a, b) => _leafName(b).compareTo(_leafName(a))); // newest first
      for (final dir in versions) {
        for (final rid in _rids()) {
          candidates.add('${dir.path}/runtimes/$rid/native/e_sqlite3.dll');
        }
      }
    }
    // Flutter desktop build output (sqlite3_flutter_libs)
    final projectRoot = _projectRootGuess();
    if (projectRoot != null) {
      candidates.add(
        '$projectRoot/tsundoku-flutter/build/windows/x64/runner/Release/sqlite3.dll',
      );
      candidates.add(
        '$projectRoot/tsundoku-flutter/build/windows/x64/runner/Debug/sqlite3.dll',
      );
    }
  }

  if (Platform.isWindows) {
    candidates.add(
      '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\winsqlite3.dll',
    );
  }

  for (final path in candidates) {
    final f = File(path);
    if (f.existsSync() && f.lengthSync() > 0) return path;
  }

  // Linux/macOS: system sqlite through dlopen of the usual sonames.
  if (Platform.isLinux || Platform.isMacOS) {
    for (final soname
        in Platform.isMacOS
            ? ['libsqlite3.dylib', 'libsqlite3.0.dylib']
            : ['libsqlite3.so.0', 'libsqlite3.so']) {
      try {
        DynamicLibrary.open(soname);
        return soname; // dlopen accepts plain sonames; reuse them for binding
      } on OSError {
        // try next
      }
    }
  }
  return null;
}

String _leafName(FileSystemEntity entity) =>
    entity.path.split(RegExp(r'[/\\]')).last;

String _scriptDirGuess() {
  try {
    return File(Platform.script.toFilePath()).parent.path;
  } catch (_) {
    return Directory.current.path;
  }
}

String? _projectRootGuess() {
  final dir = _scriptDirGuess();
  if (File('$dir/../package.json').existsSync() ||
      File('$dir/../MediaTracker.slnx').existsSync()) {
    return File('$dir/..').parent.path;
  }
  return null;
}

List<String> _rids() {
  if (Platform.isWindows) {
    return ['win-x64', 'win-x86', 'win-arm64'];
  }
  if (Platform.isMacOS) {
    return ['osx-arm64', 'osx-x64'];
  }
  return ['linux-x64', 'linux-arm64'];
}

// ---------------------------------------------------------------------------
// Byte helpers (no package:ffi, so marshalling is done by hand)
// ---------------------------------------------------------------------------

Pointer<Uint8> _allocBytes(_SqliteLib lib, List<int> bytes) {
  final ptr = lib.malloc64(bytes.length + 1).cast<Uint8>();
  final view = ptr.cast<Uint8>();
  for (var i = 0; i < bytes.length; i++) {
    view[i] = bytes[i];
  }
  view[bytes.length] = 0; // NUL terminator
  return ptr;
}

String _readCString(Pointer<Uint8> ptr) {
  if (ptr == nullptr) return '';
  var len = 0;
  while (ptr[len] != 0) {
    len++;
  }
  if (len == 0) return '';
  final bytes = List<int>.generate(len, (i) => ptr[i]);
  return utf8.decode(bytes);
}

// ---------------------------------------------------------------------------
// High-level API
// ---------------------------------------------------------------------------

/// A prepared statement over [SqliteDb]; iterate with [step] and [column].
class SqliteStmt {
  final _SqliteLib _lib;
  final Pointer<Void> _db;
  Pointer<Void> _stmt;
  bool _finalized = false;

  SqliteStmt._(this._lib, this._db, this._stmt);

  /// Moves to the next row; returns true while a row is available.
  bool step() => _lib.step(_stmt) == _kRow;

  /// Resets the statement so it can be stepped again.
  void reset() => _lib.reset(_stmt);

  int get columnCount => _lib.columnCount(_stmt);

  String columnName(int index) => _readCString(_lib.columnName(_stmt, index));

  /// Column value decoded to null / int / double / String / Uint8List.
  Object? column(int index) {
    switch (_lib.columnType(_stmt, index)) {
      case _kTypeNull:
        return null;
      case _kTypeInteger:
        return _lib.columnInt64(_stmt, index);
      case _kTypeFloat:
        return _lib.columnDouble(_stmt, index);
      case _kTypeText:
        return _readCString(_lib.columnText(_stmt, index));
      case _kTypeBlob:
        final blob = _lib.columnBlob(_stmt, index);
        final n = _lib.columnBytes(_stmt, index);
        if (blob == nullptr || n <= 0) return Uint8List(0);
        final bytes = Uint8List(n);
        final view = blob.cast<Uint8>();
        for (var i = 0; i < n; i++) {
          bytes[i] = view[i];
        }
        return bytes;
      default:
        return null;
    }
  }

  void finalize() {
    if (_finalized) return;
    _finalized = true;
    _lib.finalize(_stmt);
  }

  /// Last error text from the owning connection (for diagnostics after rc != 0).
  String get dbError => _readCString(_lib.errmsg(_db));
}

/// A small wrapper around a sqlite3 connection opened through dart:ffi.
class SqliteDb {
  final _SqliteLib _lib;
  Pointer<Void> _db;
  bool _closed = false;

  /// Opens [path]; set [readOnly] to avoid any writes (offline inspection).
  factory SqliteDb.open(String path, {bool readOnly = false}) {
    final lib = _SqliteLib.instance();
    final dbPtr = lib.malloc64(sizeOf<Pointer<Void>>()).cast<Pointer<Void>>();
    final pathPtr = _allocBytes(lib, utf8.encode(path));
    final flags = readOnly ? _kOpenReadOnly : (_kOpenReadWrite | _kOpenCreate);
    final rc = lib.openV2(pathPtr, dbPtr, flags, nullptr);
    lib.free(pathPtr.cast<Void>());
    if (rc != 0) {
      final opened = dbPtr.value;
      final msg = opened == nullptr
          ? 'sqlite3_open_v2 failed (rc=$rc)'
          : _readCString(lib.errmsg(opened));
      throw SqliteException('Cannot open "$path" (rc=$rc): $msg');
    }
    return SqliteDb._(lib, dbPtr.value);
  }

  SqliteDb._(this._lib, this._db);

  /// Executes a statement or a batch of statements separated by ';'.
  void exec(String sql) {
    _checkOpen();
    final sqlPtr = _allocBytes(_lib, utf8.encode(sql));
    final errPtr = _lib
        .malloc64(sizeOf<Pointer<Uint8>>())
        .cast<Pointer<Uint8>>();
    final rc = _lib.exec(_db, sqlPtr, nullptr, nullptr, errPtr);
    _lib.free(sqlPtr.cast<Void>());
    if (rc != 0) {
      final err = errPtr.value;
      final msg = err == nullptr ? _errorMessage() : _readCString(err);
      if (err != nullptr) _lib.free(err.cast<Void>());
      throw SqliteException('SQL failed (rc=$rc): $msg\nSQL: ${_clip(sql)}');
    }
  }

  /// Prepares [sql] for manual stepping.
  SqliteStmt prepare(String sql) {
    _checkOpen();
    final sqlPtr = _allocBytes(_lib, utf8.encode(sql));
    final stmtPtr = _lib
        .malloc64(sizeOf<Pointer<Void>>())
        .cast<Pointer<Void>>();
    final tailPtr = _lib
        .malloc64(sizeOf<Pointer<Uint8>>())
        .cast<Pointer<Uint8>>();
    final rc = _lib.prepareV2(_db, sqlPtr, -1, stmtPtr, tailPtr);
    _lib.free(sqlPtr.cast<Void>());
    if (rc != 0 || stmtPtr.value == nullptr) {
      throw SqliteException(
        'Prepare failed (rc=$rc): $_errorMessage\nSQL: ${_clip(sql)}',
      );
    }
    return SqliteStmt._(_lib, _db, stmtPtr.value);
  }

  /// Convenience: runs [sql] and returns all rows as column-name keyed maps.
  List<Map<String, Object?>> query(String sql) {
    final stmt = prepare(sql);
    try {
      final rows = <Map<String, Object?>>[];
      final names = List<String>.generate(stmt.columnCount, stmt.columnName);
      while (stmt.step()) {
        final row = <String, Object?>{};
        for (var i = 0; i < names.length; i++) {
          row[names[i]] = stmt.column(i);
        }
        rows.add(row);
      }
      return rows;
    } finally {
      stmt.finalize();
    }
  }

  /// Last error message from sqlite3, when available.
  String get errorMessage => _errorMessage();

  String _errorMessage() => _readCString(_lib.errmsg(_db));

  void close() {
    if (_closed) return;
    _closed = true;
    _lib.closeV2(_db);
  }

  void _checkOpen() {
    if (_closed) {
      throw StateError('SqliteDb is already closed');
    }
  }
}

class SqliteException implements IOException {
  final String message;
  SqliteException(this.message);

  @override
  String toString() => 'SqliteException: $message';
}

String _clip(String sql, [int max = 200]) =>
    sql.length <= max ? sql : '${sql.substring(0, max)}…';
