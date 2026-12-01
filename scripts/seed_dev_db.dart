/// Reproducible Dev-DB seeder for Tsundoku.
///
/// Recreates a rich demonstration database (default: data-dev/tracker.db) with:
/// - Local DB reuse if %LOCALAPPDATA%\Tsundoku\{data\,}tracker.db or dist\Tsundoku-Portable\data\tracker.db has items
/// - Full reference anime "Noragami" (covers + 2 alt covers, synopsis, alt titles, genres, studio bones,
///   creator & staff photos, main + supporting cast with character & seiyuu photos, 12 episodes with 2/12 progress,
///   4 gallery screenshots, related franchise entries, 6 recommendations, 4 external sources, notes, quotes)
/// - 16+ real titles across all categories & statuses (including drop reasons, Steam achievements, book ISBN/publisher)
/// - 4 custom lists (manual + smart), 30+ history events over several months, current-month calendar releases +
///   backlog deadlines, 4 yearly goals, 3 NeedsReview items (ambiguous candidates + duplicate conflict),
///   and warmed search cache for "Noragami".
///
/// Usage: dart run scripts/seed_dev_db.dart [options]
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'sqlite_ffi.dart';

// ---------------------------------------------------------------------------
// Global configuration (initialized in main, mirroring the module-level
// constants of the original script).
// ---------------------------------------------------------------------------

late final String root;
late final String dataDir;
late final num port;
late final bool keep;
late final int? targetCount;
late final String baseUrl;
late final String dbPath;
late String mediaDir;

// ---------------------------------------------------------------------------
// Path helpers (small stand-ins for the path module).
// ---------------------------------------------------------------------------

final RegExp _pathSepRe = RegExp(r'[\\/]');

bool _isAbsoluteP(String p) {
  if (p.startsWith('/')) return true;
  if (Platform.isWindows) {
    if (p.startsWith(r'\\')) return true; // UNC path
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }
  return false;
}

String _normalizeP(String p) {
  final isWin = Platform.isWindows;
  String rootPrefix = '';
  String body = p;
  if (isWin) {
    final drive = RegExp(r'^([A-Za-z]:)[\\/](.*)$').firstMatch(p);
    if (drive != null) {
      rootPrefix = '${drive.group(1)}\\';
      body = drive.group(2)!;
    } else if (p.startsWith(r'\\')) {
      final unc = RegExp(r'^(\\\\[^\\]+\\[^\\]+)(?:\\(.*))?$').firstMatch(p);
      if (unc != null) {
        rootPrefix = unc.group(1)!;
        body = unc.group(2) ?? '';
      }
    }
  } else if (p.startsWith('/')) {
    rootPrefix = '/';
    body = p.substring(1);
  }

  final out = <String>[];
  for (final seg in body.split(_pathSepRe)) {
    if (seg.isEmpty || seg == '.') continue;
    if (seg == '..') {
      if (out.isNotEmpty) out.removeLast();
      continue;
    }
    out.add(seg);
  }
  final sep = isWin ? r'\' : '/';
  final joined = out.join(sep);
  if (rootPrefix.isEmpty) return joined.isEmpty ? '.' : joined;
  if (rootPrefix.endsWith(sep)) return '$rootPrefix$joined';
  return joined.isEmpty ? rootPrefix : '$rootPrefix$sep$joined';
}

String pJoin(List<String> parts) {
  final sep = Platform.isWindows ? r'\' : '/';
  final acc = <String>[];
  for (final part in parts) {
    if (part.isEmpty) continue;
    if (acc.isNotEmpty && _isAbsoluteP(part)) acc.clear();
    acc.add(part);
  }
  return acc.join(sep);
}

String _resolveP(String base, String value) {
  if (_isAbsoluteP(value)) return _normalizeP(value);
  return _normalizeP(pJoin([base, value]));
}

String _dirnameP(String p) {
  final idx = p.lastIndexOf(_pathSepRe);
  if (idx < 0) return '.';
  if (idx == 0) return p.startsWith('/') ? '/' : p.substring(0, 1);
  return p.substring(0, idx);
}

String _basenameP(String p) {
  final idx = p.lastIndexOf(_pathSepRe);
  return idx < 0 ? p : p.substring(idx + 1);
}

void _copyDirectoryRecursive(String src, String dst) {
  Directory(dst).createSync(recursive: true);
  for (final entity in Directory(src).listSync(followLinks: true)) {
    final target = pJoin([dst, _basenameP(entity.path)]);
    if (entity is Directory) {
      _copyDirectoryRecursive(entity.path, target);
    } else if (entity is File) {
      entity.copySync(target);
    }
  }
}

// ---------------------------------------------------------------------------
// Date helpers (JS Date semantics on UTC values).
// ---------------------------------------------------------------------------

String _pad(int n, [int len = 2]) => n.toString().padLeft(len, '0');

/// SQLite datetime string: 'YYYY-MM-DD HH:MM:SS.0000000' (UTC).
String toSqliteDate(DateTime d) {
  final u = d.toUtc();
  return '${_pad(u.year, 4)}-${_pad(u.month)}-${_pad(u.day)} '
      '${_pad(u.hour)}:${_pad(u.minute)}:${_pad(u.second)}.0000000';
}

/// JS `Date.prototype.toISOString()`: UTC, millisecond precision, 'Z' suffix.
String isoZ(DateTime d) {
  final u = d.toUtc();
  return '${_pad(u.year, 4)}-${_pad(u.month)}-${_pad(u.day)}'
      'T${_pad(u.hour)}:${_pad(u.minute)}:${_pad(u.second)}'
      '.${_pad(u.millisecond, 3)}Z';
}

/// JS `date.toISOString().slice(0, 10)`.
String isoDate(DateTime d) => isoZ(d).substring(0, 10);

DateTime addDays(DateTime base, int days) => base.add(Duration(days: days));

/// JS `Date.UTC(year, jsMonth0, day)` incl. month rollover for negative or
/// overflowing 0-based month indexes.
DateTime jsUtcDate(int year, int jsMonth0, int day) {
  var y = year;
  var m = jsMonth0;
  while (m < 0) {
    m += 12;
    y--;
  }
  while (m > 11) {
    m -= 12;
    y++;
  }
  return DateTime.utc(y, m + 1, day);
}

/// JS `date.setUTCHours(h, m, s, 0)` on an already-UTC instant.
DateTime utcAt(DateTime d, int hour, int minute, int second) =>
    DateTime.utc(d.year, d.month, d.day, hour, minute, second);

// ---------------------------------------------------------------------------
// UUID (crypto.randomUUID equivalent) - pure Dart, no native crypto needed.
// ---------------------------------------------------------------------------

String upperUuid() {
  final rnd = Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // RFC 4122 variant
  final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20)}'
      .toUpperCase();
}

String _randomHex(int bytes) {
  final rnd = Random.secure();
  final sb = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    sb.write(rnd.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

// ---------------------------------------------------------------------------
// JSON access helpers (safe navigation over decoded JSON).
// ---------------------------------------------------------------------------

Map<String, dynamic>? asMap(Object? v) => v is Map<String, dynamic> ? v : null;

List<dynamic>? asList(Object? v) => v is List ? v : null;

Object? at(Object? container, String key) =>
    container is Map<String, dynamic> ? container[key] : null;

List<dynamic>? lAt(Object? container, String key) =>
    asList(at(container, key));

String? sAt(Object? container, String key) {
  final v = at(container, key);
  return v is String ? v : null;
}

int? iAt(Object? container, String key) {
  final v = at(container, key);
  if (v is int) return v;
  if (v is num) return v.toInt();
  return null;
}

/// JS truthy-string projection: null/undefined/'' all collapse to null.
String? _nonEmpty(Object? v) {
  if (v is String && v.isNotEmpty) return v;
  return null;
}

String? _firstNonEmpty(List<String?> values) {
  for (final v in values) {
    if (v != null && v.isNotEmpty) return v;
  }
  return null;
}

/// JS `Number((x / 10).toFixed(1))` — integral results stay ints so that
/// jsonEncode emits `8` instead of `8.0` (matching JSON.stringify).
num _score1(num v) {
  final rounded = ((v * 10).round()) / 10;
  final truncated = rounded.truncate();
  return rounded == truncated ? truncated : rounded;
}

// ---------------------------------------------------------------------------
// SQL literal escaping (the sqlite_ffi helper has no parameter binding, so
// values are inlined as properly escaped SQLite literals).
// ---------------------------------------------------------------------------

String sqlLit(Object? v) {
  if (v == null) return 'NULL';
  if (v is int) return v.toString();
  if (v is num) return v.toString();
  if (v is bool) return v ? '1' : '0';
  if (v is Uint8List) {
    final sb = StringBuffer("X'");
    for (final byte in v) {
      sb.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    sb.write("'");
    return sb.toString();
  }
  return "'${v.toString().replaceAll("'", "''")}'";
}

// ---------------------------------------------------------------------------
// CLI parsing
// ---------------------------------------------------------------------------

void printHelp() {
  print('Usage: dart run scripts/seed_dev_db.dart [options]\n'
      '\n'
      'Options:\n'
      '  --data-dir <path>  Target directory for tracker.db and data/media (default: data-dev)\n'
      '  --port <port>      Temporary backend port during seeding (default: 5198)\n'
      '  --keep             Preserve existing <data-dir> instead of recreating from scratch\n'
      '  --100              Seed 100 total media items\n'
      '  --200              Seed 200 total media items\n'
      '  --300              Seed 300 total media items\n'
      '  --500              Seed 500 total media items\n'
      '  --count <n>        Seed <n> total media items\n'
      '  -h, --help         Show this help message');
}

class _Args {
  String dataDir = '';
  num port = 5198;
  bool keep = false;
  int? count;
  bool help = false;
}

_Args parseArgs(List<String> argv) {
  final parsed = _Args()
    ..dataDir = pJoin([root, 'data-dev'])
    ..port = 5198
    ..keep = false
    ..count = null
    ..help = false;
  for (var i = 0; i < argv.length; i++) {
    final a = argv[i];
    if (a == '-h' || a == '--help') {
      parsed.help = true;
    } else if (a == '--data-dir' &&
        i + 1 < argv.length &&
        argv[i + 1].isNotEmpty) {
      parsed.dataDir = _resolveP(root, argv[++i]);
    } else if (a.startsWith('--data-dir=')) {
      parsed.dataDir = _resolveP(root, a.substring('--data-dir='.length));
    } else if (a == '--port' && i + 1 < argv.length && argv[i + 1].isNotEmpty) {
      final v = num.tryParse(argv[++i]);
      if (v != null && v != 0) parsed.port = v;
    } else if (a.startsWith('--port=')) {
      final v = num.tryParse(a.substring('--port='.length));
      if (v != null && v != 0) parsed.port = v;
    } else if (a == '--keep') {
      parsed.keep = true;
    } else if (a == '--100' || a == '--200' || a == '--300' || a == '--500') {
      parsed.count = int.parse(a.substring(2));
    } else if (a == '--count' && i + 1 < argv.length && argv[i + 1].isNotEmpty) {
      final v = int.tryParse(argv[++i]);
      if (v != null && v > 0) parsed.count = v;
    } else if (a.startsWith('--count=')) {
      final v = int.tryParse(a.substring('--count='.length));
      if (v != null && v > 0) parsed.count = v;
    }
  }
  return parsed;
}

/// Repo-root detection: parent of the script's directory, falling back to the
/// current directory when that path does not contain MediaTracker.slnx.
String _detectRoot() {
  final candidates = <String>[];
  try {
    final scriptPath = Platform.script.toFilePath();
    candidates.add(File(scriptPath).parent.parent.path);
  } catch (_) {
    // fall through to Directory.current
  }
  candidates.add(Directory.current.path);
  for (final c in candidates) {
    if (File(pJoin([c, 'MediaTracker.slnx'])).existsSync()) return c;
  }
  return candidates.first;
}

// ---------------------------------------------------------------------------
// HTTP plumbing (dart:io HttpClient; Accept-Encoding is handled automatically
// by the platform, responses are decoded with utf8.decode over raw bytes).
// ---------------------------------------------------------------------------

class _HttpOutcome {
  final int status;
  final Uint8List body;
  const _HttpOutcome(this.status, this.body);

  bool get ok => status >= 200 && status < 300;
}

Future<T> _withTimeout<T>(Future<T> future, Duration? timeout) =>
    timeout == null ? future : future.timeout(timeout);

Future<_HttpOutcome> _sendRequest(
  String method,
  Uri uri, {
  Map<String, String> headers = const {},
  List<int>? body,
  Duration? timeout,
}) async {
  final client = HttpClient();
  try {
    final req = await _withTimeout(client.openUrl(method, uri), timeout);
    headers.forEach((k, v) => req.headers.set(k, v));
    if (body != null) {
      req.contentLength = body.length;
      req.add(body);
    }
    final res = await _withTimeout(req.close(), timeout);
    final bb = BytesBuilder(copy: false);
    await _withTimeout(res.forEach(bb.add), timeout);
    return _HttpOutcome(res.statusCode, bb.takeBytes());
  } finally {
    client.close(force: true);
  }
}

/// Mirrors `fetch(...).then(r => r.json())` for the metadata endpoints.
Future<Object?> fetchJson(
  String url, {
  String method = 'GET',
  Object? body,
  Map<String, String> headers = const {},
  Duration? timeout,
}) async {
  List<int>? payload;
  if (body != null) payload = utf8.encode(jsonEncode(body));
  final out = await _sendRequest(method, Uri.parse(url),
      headers: headers, body: payload, timeout: timeout);
  if (!out.ok) return null;
  final txt = utf8.decode(out.body);
  if (txt.isEmpty) return null;
  return jsonDecode(txt);
}

/// apiJson equivalent: JSON in/out against the temporary backend.
Future<Object?> apiJson(String endpoint, [String method = 'GET', Object? body]) async {
  List<int>? payload;
  if (body != null) payload = utf8.encode(jsonEncode(body));
  final out = await _sendRequest(
    method,
    Uri.parse('$baseUrl$endpoint'),
    headers: payload != null ? const {'Content-Type': 'application/json'} : const {},
    body: payload,
  );
  final txt = utf8.decode(out.body);
  if (!out.ok) {
    throw Exception('$method $endpoint failed (${out.status}): $txt');
  }
  return txt.isEmpty ? null : jsonDecode(txt);
}

// ---------------------------------------------------------------------------
// Multipart form uploads (cover & gallery by raw bytes).
// ---------------------------------------------------------------------------

class _FormFile {
  final String name;
  final String filename;
  final Uint8List bytes;
  const _FormFile(this.name, this.filename, this.bytes);
}

class _FormField {
  final String name;
  final String value;
  const _FormField(this.name, this.value);
}

Future<Object?> _postMultipart(String url, List<Object> parts, String errorLabel) async {
  final boundary = '----TsundokuSeeder${_randomHex(24)}';
  final bb = BytesBuilder(copy: false);
  for (final part in parts) {
    bb.add(utf8.encode('--$boundary\r\n'));
    if (part is _FormFile) {
      bb.add(utf8.encode(
          'Content-Disposition: form-data; name="${part.name}"; filename="${part.filename}"\r\n'));
      bb.add(utf8.encode('Content-Type: image/jpeg\r\n\r\n'));
      bb.add(part.bytes);
      bb.add(utf8.encode('\r\n'));
    } else if (part is _FormField) {
      bb.add(utf8.encode(
          'Content-Disposition: form-data; name="${part.name}"\r\n\r\n'));
      bb.add(utf8.encode(part.value));
      bb.add(utf8.encode('\r\n'));
    }
  }
  bb.add(utf8.encode('--$boundary--\r\n'));
  final payload = bb.takeBytes();

  final out = await _sendRequest('POST', Uri.parse(url),
      headers: {'Content-Type': 'multipart/form-data; boundary=$boundary'},
      body: payload);
  final txt = utf8.decode(out.body);
  if (!out.ok) {
    throw Exception('$errorLabel (${out.status}): $txt');
  }
  return txt.isEmpty ? null : jsonDecode(txt);
}

Future<Object?> uploadCoverByBytes(
    String mediaId, Uint8List buf, String filename, String? source, bool setAsActive) async {
  final parts = <Object>[_FormFile('file', filename, buf)];
  if (_nonEmpty(source) != null) parts.add(_FormField('source', source!));
  if (setAsActive) parts.add(const _FormField('setAsActive', 'true'));
  return _postMultipart('$baseUrl/api/media/$mediaId/covers', parts, 'Upload cover failed');
}

Future<Object?> uploadGalleryByBytes(
    String mediaId, Uint8List buf, String title, String filename) async {
  return _postMultipart('$baseUrl/api/media/$mediaId/gallery', [
    _FormFile('image', filename, buf),
    _FormField('title', title),
  ], 'Upload gallery failed');
}

// ---------------------------------------------------------------------------
// Image download stack (in-process HTTP + curl fallbacks with range chunks).
// ---------------------------------------------------------------------------

class _Downloaded {
  final Uint8List buf;
  final String ct;
  const _Downloaded(this.buf, this.ct);
}

String? detectImageContentType(List<int>? buf) {
  if (buf == null || buf.length <= 512) return null;
  if (buf[0] == 0xff && buf[1] == 0xd8 && buf[2] == 0xff) return 'image/jpeg';
  if (buf[0] == 0x89 && buf[1] == 0x50 && buf[2] == 0x4e && buf[3] == 0x47) {
    return 'image/png';
  }
  String ascii4(int offset) {
    final sb = StringBuffer();
    for (var i = 0; i < 4; i++) {
      sb.write(String.fromCharCode(buf[offset + i] & 0xff));
    }
    return sb.toString();
  }

  if (ascii4(0) == 'RIFF' && ascii4(8) == 'WEBP') return 'image/webp';
  return null;
}

Future<_Downloaded?> getBufferOnce(
    String url, Map<String, String> headers, int redirectsLeft, int timeoutMs) async {
  final client = HttpClient();
  try {
    Uri parsed;
    try {
      parsed = Uri.parse(url);
    } catch (_) {
      return null;
    }
    final timeout = Duration(milliseconds: timeoutMs);
    final req = await _withTimeout(client.getUrl(parsed), timeout);
    req.headers.set('User-Agent', 'Tsundoku-DevSeeder/1.0');
    headers.forEach((k, v) => req.headers.set(k, v));
    final res = await _withTimeout(req.close(), timeout);
    final status = res.statusCode;
    if (status >= 300 && status < 400) {
      final location = res.headers.value(HttpHeaders.locationHeader);
      if (_nonEmpty(location) != null && redirectsLeft > 0) {
        await _withTimeout(res.drain<void>(), timeout);
        final nextUrl = parsed.resolve(location!).toString();
        return await getBufferOnce(nextUrl, headers, redirectsLeft - 1, timeoutMs);
      }
    }
    if (status < 200 || status >= 300) {
      await _withTimeout(res.drain<void>(), timeout);
      return null;
    }
    final ct = res.headers.value(HttpHeaders.contentTypeHeader) ?? '';
    if (!ct.startsWith('image/') && !ct.contains('octet-stream')) {
      await _withTimeout(res.drain<void>(), timeout);
      return null;
    }
    final bb = BytesBuilder(copy: false);
    await _withTimeout(res.forEach(bb.add), timeout);
    final buf = bb.takeBytes();
    return buf.length > 512 ? _Downloaded(buf, ct) : null;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<_Downloaded?> getBufferViaCurl(
    String url, Map<String, String> headers, [int timeoutSec = 6]) async {
  final curlBin = Platform.isWindows ? 'curl.exe' : 'curl';
  final args = <String>[
    '-fsSL',
    '--max-time',
    '$timeoutSec',
    '-A',
    'Tsundoku-DevSeeder/1.0',
    for (final e in headers.entries) ...['-H', '${e.key}: ${e.value}'],
    url,
  ];
  final pr = await Process.run(curlBin, args, stdoutEncoding: null);
  if (pr.exitCode != 0) return null;
  final bytes = pr.stdout as List<int>;
  final ct = detectImageContentType(bytes);
  return ct == null ? null : _Downloaded(Uint8List.fromList(bytes), ct);
}

Future<_Downloaded?> getBufferChunkedViaCurl(
    String url, Map<String, String> headers, [int chunkSize = 14336]) async {
  final curlBin = Platform.isWindows ? 'curl.exe' : 'curl';
  final baseArgs = <String>[
    '-fsSL',
    '--max-time',
    '5',
    '-A',
    'Tsundoku-DevSeeder/1.0',
  ];
  for (final e in headers.entries) {
    baseArgs.addAll(['-H', '${e.key}: ${e.value}']);
  }
  final head = await Process.run(curlBin, ['-I', ...baseArgs, url],
      stdoutEncoding: utf8);
  if (head.exitCode != 0) return null;
  final headOut = head.stdout as String;
  final lenMatch =
      RegExp(r'content-length:\s*(\d+)', caseSensitive: false).firstMatch(headOut);
  final total = lenMatch == null ? 0 : int.tryParse(lenMatch.group(1)!) ?? 0;
  if (total <= chunkSize) return null;

  final ranges = <List<int>>[];
  for (var start = 0; start < total; start += chunkSize) {
    ranges.add([start, min(total - 1, start + chunkSize - 1)]);
  }
  final parts = List<Uint8List?>.filled(ranges.length, null);
  var failed = false;
  for (var i = 0; i < ranges.length; i += 4) {
    await Future.wait(<Future<void>>[
      for (var offset = 0; offset < 4 && i + offset < ranges.length; offset++)
        () async {
          final range = ranges[i + offset];
          final pr = await Process.run(
              curlBin,
              [
                ...baseArgs,
                '-H',
                'Range: bytes=${range[0]}-${range[1]}',
                url,
              ],
              stdoutEncoding: null);
          if (pr.exitCode != 0) {
            failed = true;
            return;
          }
          parts[i + offset] = Uint8List.fromList(pr.stdout as List<int>);
        }(),
    ]);
    if (failed) return null;
  }
  final bb = BytesBuilder(copy: false);
  var length = 0;
  for (final part in parts) {
    if (part == null) return null;
    bb.add(part);
    length += part.length;
  }
  if (length != total) return null;
  final concat = bb.takeBytes();
  final ct = detectImageContentType(concat);
  return ct == null ? null : _Downloaded(concat, ct);
}

Future<_Downloaded?> downloadBuffer(String? url, [Map<String, String> headers = const {}]) async {
  if (_nonEmpty(url) == null) return null;
  final target = url!;
  final preferChunked = target.contains('s4.anilist.co');
  for (var attempt = 0; attempt < 2; attempt++) {
    if (preferChunked) {
      try {
        final chunked = await getBufferChunkedViaCurl(target, headers);
        if (chunked != null) return chunked;
      } catch (_) {
        // fall through
      }
    }
    try {
      final viaCurl = await getBufferViaCurl(target, headers);
      if (viaCurl != null) return viaCurl;
    } catch (_) {
      // fall through
    }
    if (!preferChunked) {
      try {
        final chunked = await getBufferChunkedViaCurl(target, headers);
        if (chunked != null) return chunked;
      } catch (_) {
        // fall through
      }
    }
    try {
      final result = await getBufferOnce(target, headers, 4, 5000);
      if (result != null) return result;
    } catch (_) {
      // retry
    }
    if (attempt == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
  return null;
}

String extFromContentType(String ct, String fallbackUrl) {
  if (ct.contains('png')) return '.png';
  if (ct.contains('webp')) return '.webp';
  if (ct.contains('jpeg') || ct.contains('jpg')) return '.jpg';
  if (fallbackUrl.endsWith('.png')) return '.png';
  if (fallbackUrl.endsWith('.webp')) return '.webp';
  return '.jpg';
}

Future<String?> saveLocalAsset(String mediaId, String relDir, String baseName, String? url) async {
  final downloaded = await downloadBuffer(url);
  if (downloaded == null) return null;
  final ext = extFromContentType(downloaded.ct, url ?? '');
  final absDir = pJoin([mediaDir, mediaId, relDir]);
  Directory(absDir).createSync(recursive: true);
  final fileName = '$baseName$ext';
  File(pJoin([absDir, fileName])).writeAsBytesSync(downloaded.buf);
  final cleanRel = relDir.replaceAll(r'\', '/');
  return '/media-assets/$mediaId/${cleanRel.isNotEmpty ? '$cleanRel/' : ''}$fileName';
}

// ---------------------------------------------------------------------------
// External metadata fetchers (AniList, Jikan, IMDb, iTunes, Steam)
// ---------------------------------------------------------------------------

Future<Map<int, Map<String, dynamic>>> fetchAniListMedia(List<int> ids) async {
  const query = r'''
    query ($ids: [Int]) {
      Page(perPage: 25) {
        media(id_in: $ids) {
          id
          type
          title { romaji native english }
          coverImage { extraLarge large }
          bannerImage
          averageScore
          episodes
          chapters
          volumes
          startDate { year month day }
          trailer { id site }
          description(asHtml: false)
        }
      }
    }
  ''';
  try {
    final json = await fetchJson(
      'https://graphql.anilist.co',
      method: 'POST',
      body: {'query': query, 'variables': {'ids': ids}},
      headers: const {'Content-Type': 'application/json'},
      timeout: const Duration(milliseconds: 15000),
    );
    if (json == null) return {};
    final media =
        lAt(at(at(asMap(json), 'data'), 'Page'), 'media') ?? const [];
    final map = <int, Map<String, dynamic>>{};
    for (final m in media) {
      final mm = asMap(m);
      final id = iAt(mm, 'id');
      if (mm != null && id != null) map[id] = mm;
    }
    return map;
  } catch (_) {
    return {};
  }
}

Future<Map<String, dynamic>?> fetchNoragamiAniListRich() async {
  const query = r'''
    query {
      Media(id: 20447, type: ANIME) {
        id
        idMal
        title { romaji native english }
        coverImage { extraLarge large }
        bannerImage
        averageScore
        trailer { id site }
        characters(sort: [ROLE, RELEVANCE], perPage: 10) {
          edges {
            role
            node { name { full } image { large } }
            voiceActors(language: JAPANESE) { name { full } image { large } }
          }
        }
        staff(sort: [RELEVANCE], perPage: 8) {
          edges {
            role
            node { name { full } image { large } }
          }
        }
        recommendations(perPage: 6, sort: RATING_DESC) {
          nodes {
            mediaRecommendation {
              id
              title { romaji english }
              coverImage { large }
              averageScore
            }
          }
        }
        relations {
          edges {
            relationType
            node {
              id
              type
              format
              episodes
              chapters
              volumes
              averageScore
              startDate { year }
              title { romaji english native }
              coverImage { large }
            }
          }
        }
      }
    }
  ''';
  final out = await _sendRequest(
    'POST',
    Uri.parse('https://graphql.anilist.co'),
    headers: const {'Content-Type': 'application/json'},
    body: utf8.encode(jsonEncode({'query': query})),
    timeout: const Duration(milliseconds: 20000),
  );
  if (!out.ok) {
    throw Exception('AniList Noragami fetch failed: ${out.status}');
  }
  final json = asMap(jsonDecode(utf8.decode(out.body)));
  return asMap(at(at(json, 'data'), 'Media'));
}

Future<List<String>> fetchJikanPictures(int malId) async {
  try {
    final json = await fetchJson(
        'https://api.jikan.moe/v4/anime/$malId/pictures',
        timeout: const Duration(milliseconds: 12000));
    if (json == null) return [];
    final urls = <String>[];
    for (final p in lAt(json, 'data') ?? const []) {
      final large = sAt(at(p, 'jpg'), 'large_image_url');
      final small = sAt(at(p, 'jpg'), 'image_url');
      final url = _firstNonEmpty([large, small]);
      if (url != null) urls.add(url);
    }
    return urls;
  } catch (_) {
    return [];
  }
}

Future<List<dynamic>> fetchJikanEpisodes(int malId) async {
  try {
    final json = await fetchJson(
        'https://api.jikan.moe/v4/anime/$malId/episodes',
        timeout: const Duration(milliseconds: 12000));
    if (json == null) return [];
    return lAt(json, 'data') ?? [];
  } catch (_) {
    return [];
  }
}

Future<String?> fetchImdbPoster(String term) async {
  try {
    final clean = term.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), '').trim();
    final slug = Uri.encodeComponent(clean);
    if (slug.isEmpty) return null;
    final url = 'https://v3.sg.media-imdb.com/suggestion/${slug[0]}/$slug.json';
    final json = await fetchJson(url, timeout: const Duration(milliseconds: 12000));
    if (json == null) return null;
    for (final x in lAt(json, 'd') ?? const []) {
      final imageUrl = sAt(at(x, 'i'), 'imageUrl');
      if (_nonEmpty(imageUrl) != null) return imageUrl;
    }
    return null;
  } catch (_) {
    return null;
  }
}

Future<String?> fetchItunesPoster(String term, String mediaType) async {
  try {
    final url =
        'https://itunes.apple.com/search?term=${Uri.encodeComponent(term)}&media=$mediaType&limit=3';
    final json = await fetchJson(url, timeout: const Duration(milliseconds: 12000));
    if (json != null) {
      for (final r in lAt(json, 'results') ?? const []) {
        final artwork = sAt(r, 'artworkUrl100');
        if (_nonEmpty(artwork) != null) {
          return artwork!.replaceFirst('100x100bb', '600x900bb');
        }
      }
    }
  } catch (_) {
    // fallback below
  }
  return fetchImdbPoster(term);
}

Future<Map<String, dynamic>?> fetchSteamAchievements(int appId) async {
  // Fetch public Steam store page metadata (short description etc.);
  // achievements fallback gracefully if the Steam key isn't present.
  try {
    final json = await fetchJson(
        'https://store.steampowered.com/api/appdetails?appids=$appId&l=russian',
        timeout: const Duration(milliseconds: 12000));
    if (json == null) return null;
    return asMap(at(asMap(at(asMap(json), '$appId')), 'data'));
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Local DB discovery & reuse (read-only access to user databases)
// ---------------------------------------------------------------------------

String? findExistingUserDb() {
  final candidates = <String>[];
  final localAppData = Platform.environment['LOCALAPPDATA'];
  if (_nonEmpty(localAppData) != null) {
    candidates.add(pJoin([localAppData!, 'Tsundoku', 'data', 'tracker.db']));
    candidates.add(pJoin([localAppData, 'Tsundoku', 'tracker.db']));
  }
  final home = Platform.environment['HOME'];
  if (_nonEmpty(home) != null) {
    candidates.add(pJoin([home!, '.local', 'share', 'Tsundoku', 'tracker.db']));
  }
  candidates.add(pJoin([root, 'dist', 'Tsundoku-Portable', 'data', 'tracker.db']));

  for (final cand in candidates) {
    if (_normalizeP(cand) == _normalizeP(dbPath)) continue;
    if (!File(cand).existsSync()) continue;
    try {
      final db = SqliteDb.open(cand, readOnly: true);
      final rows = db.query('SELECT COUNT(*) AS cnt FROM MediaItems');
      db.close();
      final cnt = rows.isEmpty ? null : rows.first['cnt'];
      if (cnt is num && cnt > 0) {
        return cand;
      }
    } catch (_) {
      // ignore invalid db
    }
  }
  return null;
}

void importUserDbItems(String sourceDbPath, String targetDataDir) {
  stdout.writeln('📦 Found existing local DB with items: $sourceDbPath');
  final srcDb = SqliteDb.open(sourceDbPath, readOnly: true);
  final srcParent = _dirnameP(sourceDbPath);
  final srcMediaDir = pJoin([srcParent, 'media']);
  final srcCoversDir = pJoin([srcParent, 'covers']);
  final dstDb = SqliteDb.open(dbPath);

  var copied = 0;
  try {
    final items = srcDb.query('SELECT * FROM MediaItems LIMIT 20');
    for (final item in items) {
      final exists = dstDb.query(
          'SELECT 1 FROM MediaItems WHERE Lower(Title) = Lower(${sqlLit(item['Title'])})');
      if (exists.isNotEmpty) continue;
      final cols = item.keys.toList();
      final colSql = cols.map((c) => '"$c"').join(',');
      final valuesSql = cols.map((c) => sqlLit(item[c])).join(',');
      dstDb.exec(
          'INSERT OR IGNORE INTO MediaItems ($colSql) VALUES ($valuesSql)');

      final mediaSub = pJoin([srcMediaDir, '${item['Id']}']);
      if (Directory(mediaSub).existsSync()) {
        _copyDirectoryRecursive(mediaSub, pJoin([targetDataDir, 'media', '${item['Id']}']));
      }
      final coverUrl = item['CoverUrl'];
      if (coverUrl is String && coverUrl.startsWith('/covers/')) {
        final coverFile = pJoin([srcCoversDir, _basenameP(coverUrl)]);
        if (File(coverFile).existsSync()) {
          Directory(pJoin([targetDataDir, 'covers'])).createSync(recursive: true);
          File(coverFile).copySync(pJoin([targetDataDir, 'covers', _basenameP(coverUrl)]));
        }
      }
      copied++;
    }
  } finally {
    srcDb.close();
    dstDb.close();
  }
  stdout.writeln('  ✓ Imported $copied existing titles from local DB');
}

// ---------------------------------------------------------------------------
// Backend process management
// ---------------------------------------------------------------------------

class _ServerCommand {
  final String cmd;
  final List<String> args;
  const _ServerCommand(this.cmd, this.args);
}

_ServerCommand resolveServerCommand() {
  final portableExe = pJoin([root, 'dist', 'Tsundoku-Portable', 'Tsundoku.exe']);
  final portableBin = pJoin([root, 'dist', 'Tsundoku-Portable', 'Tsundoku']);
  if (Platform.isWindows && File(portableExe).existsSync()) {
    return _ServerCommand(portableExe, const []);
  }
  if (!Platform.isWindows && File(portableBin).existsSync()) {
    return _ServerCommand(portableBin, const []);
  }
  final devDll = pJoin(
      [root, 'MediaTracker.Server', 'bin', 'Release', 'net10.0', 'win-x64', 'Tsundoku.dll']);
  if (File(devDll).existsSync()) {
    return _ServerCommand('dotnet', [devDll]);
  }
  return _ServerCommand('dotnet', ['run', '--project', pJoin([root, 'MediaTracker.Server']), '--']);
}

final Set<int> _stoppedServerPids = <int>{};

Future<Process> startServer(_ServerCommand srvCmd) async {
  final proc = await Process.start(
    srvCmd.cmd,
    [...srvCmd.args, '--headless', '--data-dir', dataDir, '--port', '$port'],
    workingDirectory: root,
  );
  try {
    proc.stdin.close();
  } catch (_) {
    // stdin already closed
  }
  proc.stderr.listen((chunk) {
    for (final line in utf8.decode(chunk, allowMalformed: true).split('\n')) {
      final s = line.trim();
      if (s.isNotEmpty && s.contains('ERROR')) stderr.writeln('  [server] $s');
    }
  });
  proc.stdout.listen((_) {});
  return proc;
}

Future<void> waitForServer(String url, [int timeoutMs = 45000]) async {
  final start = DateTime.now();
  while (DateTime.now().difference(start).inMilliseconds < timeoutMs) {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(milliseconds: 2000);
      var ok = false;
      try {
        final req = await client.getUrl(Uri.parse('$url/api/media'));
        final res = await req.close();
        await res.drain<void>();
        // No /health route on this server build: any status < 500 on /api/media
        // (200..499, incl. 401/404) proves the HTTP stack is up and serving.
        ok = res.statusCode < 500;
      } finally {
        client.close(force: true);
      }
      if (ok) return;
    } catch (_) {
      // retry
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  throw Exception('Backend at $url did not become ready within ${timeoutMs}ms');
}

Future<void> stopServer(Process? proc) async {
  if (proc == null) return;
  if (_stoppedServerPids.contains(proc.pid)) return;
  _stoppedServerPids.add(proc.pid);
  if (Platform.isWindows) {
    await Process.run('taskkill', ['/PID', proc.pid.toString(), '/T', '/F']);
    try {
      await proc.exitCode.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // force-kill already issued via taskkill /F
    }
    return;
  }
  proc.kill();
  try {
    await proc.exitCode.timeout(const Duration(seconds: 4));
  } on TimeoutException {
    proc.kill(ProcessSignal.sigkill);
    await proc.exitCode;
  }
}

// ---------------------------------------------------------------------------
// Seed spec containers
// ---------------------------------------------------------------------------

class _MediaSpec {
  final String key;
  final Map<String, Object?> payload;
  final String? coverUrl;
  final int? finishedMonthsAgo;
  final int? currentPage;
  final String? dropReason;
  final String? dropNotes;
  final Map<String, Object?>? achievements;
  const _MediaSpec({
    required this.key,
    required this.payload,
    this.coverUrl,
    this.finishedMonthsAgo,
    this.currentPage,
    this.dropReason,
    this.dropNotes,
    this.achievements,
  });
}

class _CreatedMedia {
  final Map<String, dynamic> json;
  final _MediaSpec? spec;
  final String? extExternalId;
  final String? extExternalSource;
  _CreatedMedia(this.json, {this.spec, this.extExternalId, this.extExternalSource});

  String get id => json['id']?.toString() ?? '';
}

class _HistoryEvent {
  final String id;
  final int type;
  final String? oldVal;
  final String newVal;
  final int daysAgo;
  final int hour;
  final int minute;
  const _HistoryEvent({
    required this.id,
    required this.type,
    required this.oldVal,
    required this.newVal,
    required this.daysAgo,
    required this.hour,
    required this.minute,
  });
}

// ---------------------------------------------------------------------------
// Main seeding flow
// ---------------------------------------------------------------------------

Future<void> runSeeding() async {
  stdout.writeln('🌱 Seeding Tsundoku Dev-DB in: $dataDir');
  final dataDirHandle = Directory(dataDir);
  if (!keep && dataDirHandle.existsSync()) {
    dataDirHandle.deleteSync(recursive: true);
  }
  dataDirHandle.createSync(recursive: true);

  final existingUserDb = findExistingUserDb();

  // 1. Start headless server once to initialize clean SQLite schema & handle image conversions
  final srvCmd = resolveServerCommand();
  stdout.writeln('🚀 Starting temporary backend (${srvCmd.cmd}) on $baseUrl...');
  final srv = await startServer(srvCmd);

  try {
    await waitForServer(baseUrl);
    stdout.writeln('  ✓ Backend schema initialized and ready.');

    if (existingUserDb != null) {
      await stopServer(srv);
      importUserDbItems(existingUserDb, dataDir);
      // Restart server
      final srv2 = await startServer(srvCmd);
      try {
        await waitForServer(baseUrl);
        await seedWithRunningServer(srv2);
      } catch (_) {
        await stopServer(srv2);
        rethrow;
      }
      return;
    }

    await seedWithRunningServer(srv);
  } catch (_) {
    await stopServer(srv);
    rethrow;
  }
}

Future<void> seedWithRunningServer(Process srv) async {
  final now = DateTime.now().toUtc();
  final curYear = now.year; // JS getUTCFullYear()
  final curMonth0 = now.month - 1; // JS getUTCMonth() (0-based)

  try {
    Object? storageInfo;
    try {
      storageInfo = await apiJson('/api/settings/storage');
    } catch (_) {
      storageInfo = null;
    }
    final mediaDirectory = sAt(at(storageInfo, 'paths'), 'mediaDirectory');
    if (_nonEmpty(mediaDirectory) != null) {
      mediaDir = mediaDirectory!;
    }
    stdout.writeln('📁 Media assets directory: $mediaDir');

    // -----------------------------------------------------------------------
    // 1. Fetch live metadata from AniList / Jikan / iTunes / Steam
    // -----------------------------------------------------------------------
    stdout.writeln(
        '🌐 Fetching live metadata & covers from AniList / Jikan / OpenLibrary / Steam / iTunes...');
    final results = await Future.wait<Object?>([
      fetchNoragamiAniListRich(),
      fetchJikanPictures(20507),
      fetchJikanPictures(30503),
      fetchJikanEpisodes(20507),
      fetchAniListMedia([
        21128, // Noragami Aragoto
        154587, // Sousou no Frieren
        5114, // Fullmetal Alchemist: Brotherhood (bones)
        21519, // Kimi no Na wa.
        101922, // Kimetsu no Yaiba
        9253, // Steins;Gate
        59692, // Noragami Manga (check via search fallback if needed)
        30002, // Berserk Manga
        105778, // Chainsaw Man Manga
        85611, // Tokyo Ghoul Manga
      ]),
      fetchItunesPoster('Breaking Bad', 'tvShow'),
      fetchImdbPoster('Severance'),
      fetchItunesPoster('The Last of Us', 'tvShow'),
      fetchItunesPoster('Interstellar', 'movie'),
      fetchItunesPoster('Inception', 'movie'),
      fetchImdbPoster('Matrix Reloaded'),
      fetchSteamAchievements(1086940),
    ]);
    final noragamiAL = results[0] as Map<String, dynamic>?;
    final jikanPics = results[1] as List<String>;
    final jikanAragotoPics = results[2] as List<String>;
    final jikanEps = results[3] as List<dynamic>;
    final aniListExtra = results[4] as Map<int, Map<String, dynamic>>;
    final bbPoster = results[5] as String?;
    final sevPoster = results[6] as String?;
    final tlouPoster = results[7] as String?;
    final interstellarPoster = results[8] as String?;
    final inceptionPoster = results[9] as String?;
    final matrixPoster = results[10] as String?;
    final bg3Steam = results[11] as Map<String, dynamic>?;

    // Also resolve Noragami Manga cover via AniList search if ID 59692 wasn't exact
    Map<String, dynamic>? noragamiMangaAL = aniListExtra[59692];
    if (noragamiMangaAL == null) {
      try {
        final json = await fetchJson(
          'https://graphql.anilist.co',
          method: 'POST',
          body: {
            'query':
                '{ Media(search: "Noragami", type: MANGA) { id title { romaji native } coverImage { extraLarge large } averageScore chapters volumes } }'
          },
          headers: const {'Content-Type': 'application/json'},
        );
        noragamiMangaAL = asMap(at(at(asMap(json), 'data'), 'Media'));
      } catch (_) {
        noragamiMangaAL = null;
      }
    }

    // -----------------------------------------------------------------------
    // 2. Create Franchise for Noragami
    // -----------------------------------------------------------------------
    final franchiseId = upperUuid();

    // -----------------------------------------------------------------------
    // 3. Create Reference Anime: Noragami (Бездомный бог)
    // -----------------------------------------------------------------------
    final noragamiEpisodes = <Map<String, Object?>>[];
    const fallbackEpTitles = [
      'A Housecat, a Stray God, and a Tail',
      'Snow-like',
      'Bidden Calamity',
      'Where Happiness Lies',
      'Borderline',
      'Scary Person',
      'Uncertainty & Destiny',
      'Over the Line',
      'Name',
      'Regarded with Hate',
      'Abandoned God',
      'A Scrap of a Memory',
    ];
    for (var i = 1; i <= 12; i++) {
      Map<String, dynamic>? ep;
      for (final e in jikanEps) {
        if (iAt(e, 'mal_id') == i) {
          ep = asMap(e);
          break;
        }
      }
      // Historical Winter 2014 weekly Sunday air dates (2014-01-05 .. 2014-03-23)
      final epAirDate = isoDate(DateTime.utc(2014, 1, 5 + (i - 1) * 7));
      noragamiEpisodes.add({
        'number': i,
        'title': _nonEmpty(sAt(ep, 'title')) ?? fallbackEpTitles[i - 1],
        'airDate': epAirDate,
      });
    }

    final noragamiResp = await apiJson('/api/media', 'POST', {
      'type': 'tvshow',
      'isAnime': true,
      'title': 'Бездомный бог',
      'romajiTitle': 'Noragami',
      'altTitles': ['Noragami', 'Бездомный бог', 'ノラガミ', 'Stray God'],
      'status': 1, // InProgress
      'score': 9,
      'studio': 'bones',
      'director': 'Котаро Тамура',
      'watchedOn': 'AnimeLib',
      'releaseYear': 2014,
      'releaseDate': '2014-01-05T00:00:00Z',
      'endDate': '2014-03-23T00:00:00Z',
      'releaseStatus': 'FINISHED',
      'episodeDurationMinutes': 24,
      'genres': 'action, adventure, comedy, supernatural',
      'tags': 'Боги, Ёкаи, Синки, Сёнэн, Токио, Клинки',
      'description':
          'Ято — безымянный бог без собственного храма, мечтающий однажды стать самым почитаемым божеством Японии. Чтобы накопить на святилище, он берётся за любые поручения всего за 5 иен. Случайная встреча со школьницей Хиёри Ики и непокорным духом Юкинэ навсегда меняет его судьбу.',
      'trailerVideoId':
          _firstNonEmpty([sAt(at(noragamiAL, 'trailer'), 'id')]) ?? 'IQ3bQ3-d3kY',
      'externalRating': 7.9,
      'externalRatingVotes': 248310,
      'externalRatingsJson': jsonEncode([
        {'source': 'AniList', 'score': 7.9, 'votes': 248310},
        {'source': 'Shikimori', 'score': 8, 'votes': 145200}, // JS literal 8.0
        {'source': 'AnimeLib', 'score': 8.5, 'votes': 42800},
        {'source': 'Kitsu', 'score': 8.1, 'votes': 91400},
      ]),
      'franchiseOrder': 1,
      'seasons': [
        {
          'seasonNumber': 1,
          'title': 'Сезон 1',
          'totalEpisodes': 12,
          'currentEpisode': 2,
          'status': 1,
          'airDate': '2014-01-05T00:00:00Z',
          'episodesData': jsonEncode(noragamiEpisodes),
        },
      ],
    });
    final noragami = asMap(noragamiResp)!;
    final noragamiId = noragami['id']?.toString() ?? '';
    stdout.writeln('  ✓ Created Noragami (${noragami['id']})');

    // Covers for Noragami: Main cover + 2+ alt covers!
    final coverUrls = <String>[];
    void addCover(String? url) {
      final v = _nonEmpty(url);
      if (v != null) coverUrls.add(v);
    }

    addCover(_firstNonEmpty([
      sAt(at(noragamiAL, 'coverImage'), 'extraLarge'),
      sAt(at(noragamiAL, 'coverImage'), 'large'),
    ]));
    coverUrls.addAll(jikanPics.take(4));
    addCover(sAt(at(aniListExtra[21128], 'coverImage'), 'extraLarge'));
    addCover(sAt(at(noragamiMangaAL, 'coverImage'), 'extraLarge'));

    final uniqueCovers = coverUrls.toSet().toList();
    var uploadedCovers = 0;
    for (var i = 0; i < uniqueCovers.length && uploadedCovers < 3; i++) {
      final dl = await downloadBuffer(uniqueCovers[i]);
      if (dl == null) continue;
      // First uploaded becomes active, or set first as active after all
      await uploadCoverByBytes(
        noragamiId,
        dl.buf,
        'noragami_cover_$i.jpg',
        i == 0 ? 'AniList' : i == 1 ? 'Shikimori' : 'AnimeLib',
        i == 0,
      );
      uploadedCovers++;
    }
    Object? refreshedNoragami;
    try {
      refreshedNoragami = await apiJson('/api/media/$noragamiId');
    } catch (_) {
      refreshedNoragami = null;
    }
    final refreshedCover = _nonEmpty(sAt(refreshedNoragami, 'coverUrl'));
    if (refreshedCover != null) {
      noragami['coverUrl'] = refreshedCover;
    }
    stdout.writeln('  ✓ Uploaded $uploadedCovers covers for Noragami');

    // Gallery screenshots for Noragami (4 screenshots)
    final galleryCandidates = <String>[];
    void addGallery(String? url) {
      final v = _nonEmpty(url);
      if (v != null) galleryCandidates.add(v);
    }

    addGallery(sAt(noragamiAL, 'bannerImage'));
    galleryCandidates.addAll(jikanPics);
    galleryCandidates.addAll(jikanAragotoPics);
    addGallery(sAt(aniListExtra[21128], 'bannerImage'));
    addGallery(sAt(at(noragamiAL, 'coverImage'), 'extraLarge'));
    addGallery(sAt(at(aniListExtra[21128], 'coverImage'), 'extraLarge'));
    addGallery(sAt(at(noragamiMangaAL, 'coverImage'), 'extraLarge'));
    addGallery(sAt(at(noragamiAL, 'coverImage'), 'large'));
    final uniqueGallery = galleryCandidates.toSet().toList();
    const galleryTitles = [
      'Ято и Хиёри на крыше',
      'Синки Сэкки в действии',
      'Ночной Токио и скверна',
      'Святилище пяти иен',
    ];
    var uploadedGallery = 0;
    for (var i = 0; i < uniqueGallery.length && uploadedGallery < 4; i++) {
      final dl = await downloadBuffer(uniqueGallery[i]);
      if (dl == null) continue;
      await uploadGalleryByBytes(
        noragamiId,
        dl.buf,
        uploadedGallery < galleryTitles.length
            ? galleryTitles[uploadedGallery]
            : 'Скриншот ${uploadedGallery + 1}',
        'noragami_gal_$uploadedGallery.jpg',
      );
      uploadedGallery++;
    }
    stdout.writeln('  ✓ Uploaded $uploadedGallery gallery screenshots for Noragami');

    // Download Cast (characters + seiyuu), Staff, Creator, Recommendations, Related locally into media/{noragami.id}/
    final castList = <Map<String, Object?>>[];
    final charEdges = lAt(at(noragamiAL, 'characters'), 'edges') ?? const [];
    for (var i = 0; i < charEdges.length; i++) {
      final edge = charEdges[i];
      final charName = _nonEmpty(sAt(at(at(edge, 'node'), 'name'), 'full'));
      if (charName == null) continue;
      final vaList = lAt(edge, 'voiceActors');
      final va = (vaList != null && vaList.isNotEmpty) ? vaList[0] : null;
      final charImg = await saveLocalAsset(
          noragamiId, 'cast', 'char_$i', sAt(at(at(edge, 'node'), 'image'), 'large'));
      String? vaImg;
      final vaImgUrl = sAt(at(va, 'image'), 'large');
      if (_nonEmpty(vaImgUrl) != null) {
        vaImg = await saveLocalAsset(noragamiId, 'cast', 'va_$i', vaImgUrl);
      }
      final vaName = sAt(at(va, 'name'), 'full');
      castList.add({
        'name': _nonEmpty(vaName) ?? charName,
        'character': charName,
        'photoUrl': charImg,
        'characterRole':
            _nonEmpty(sAt(edge, 'role')) ?? (i < 3 ? 'MAIN' : 'SUPPORTING'),
        'characterImageUrl': charImg,
        'voiceActorName': _nonEmpty(vaName),
        'voiceActorImageUrl': vaImg,
      });
    }

    final staffList = <Map<String, Object?>>[];
    final staffEdges = lAt(at(noragamiAL, 'staff'), 'edges') ?? const [];
    for (var i = 0; i < staffEdges.length; i++) {
      final edge = staffEdges[i];
      final staffName = _nonEmpty(sAt(at(at(edge, 'node'), 'name'), 'full'));
      if (staffName == null) continue;
      final imgUrl = await saveLocalAsset(
          noragamiId, 'staff', 'staff_$i', sAt(at(at(edge, 'node'), 'image'), 'large'));
      staffList.add({
        'name': staffName,
        'role': _nonEmpty(sAt(edge, 'role')) ?? 'Creator',
        'imageUrl': imgUrl,
      });
    }
    // Ensure Adachitoka & Koutarou Tamura are in staffList
    bool staffHas(String needle) => staffList
        .any((s) => ((s['name'] as String?) ?? '').toLowerCase().contains(needle));
    if (!staffHas('adachitoka')) {
      final firstImg = staffList.isEmpty ? null : staffList[0]['imageUrl'];
      staffList.insert(0, {
        'name': 'Adachitoka',
        'role': 'Original Creator',
        'imageUrl': firstImg,
      });
    }
    if (!staffHas('tamura')) {
      final firstImg = staffList.isEmpty ? null : staffList[0]['imageUrl'];
      staffList.insert(1, {
        'name': 'Koutarou Tamura',
        'role': 'Director',
        'imageUrl': firstImg,
      });
    }
    String? creatorImageUrl;
    for (final s in staffList) {
      final img = _nonEmpty(s['imageUrl']);
      if (img != null) {
        creatorImageUrl = img;
        break;
      }
    }

    // Recommendations (6 items with local covers)
    final recList = <Map<String, Object?>>[];
    final recNodes = lAt(at(noragamiAL, 'recommendations'), 'nodes') ?? const [];
    for (var i = 0; i < recNodes.length; i++) {
      final r = asMap(at(recNodes[i], 'mediaRecommendation'));
      if (r == null) continue;
      final localCover = await saveLocalAsset(
          noragamiId, 'recs', 'rec_$i', sAt(at(r, 'coverImage'), 'large'));
      final avg = at(r, 'averageScore');
      final title = _firstNonEmpty([
        sAt(at(r, 'title'), 'english'),
        sAt(at(r, 'title'), 'romaji'),
      ]);
      recList.add({
        'id': '${at(r, 'id')}',
        'title': _nonEmpty(title) ?? 'Рекомендация ${i + 1}',
        'coverUrl': localCover,
        'rating': (avg is num && avg != 0) ? _score1(avg / 10) : 8,
        'source': 'AniList',
      });
    }

    // Related items (Noragami Aragoto, OVA, Manga, etc. with local covers)
    final relatedList = <Map<String, Object?>>[];
    final relEdges = lAt(at(noragamiAL, 'relations'), 'edges') ?? const [];
    for (var i = 0; i < relEdges.length; i++) {
      final edge = relEdges[i];
      final node = asMap(at(edge, 'node'));
      if (node == null) continue;
      final localCover = await saveLocalAsset(
          noragamiId, 'related', 'rel_$i', sAt(at(node, 'coverImage'), 'large'));
      final nodeType = sAt(node, 'type');
      final nodeFormat = sAt(node, 'format');
      final year = iAt(at(node, 'startDate'), 'year');
      final avg = at(node, 'averageScore');
      final title = _firstNonEmpty([
        sAt(at(node, 'title'), 'english'),
        sAt(at(node, 'title'), 'romaji'),
      ]);
      relatedList.add({
        'id': '${at(node, 'id')}',
        'title': _nonEmpty(title) ?? 'Related',
        'originalTitle': _nonEmpty(sAt(at(node, 'title'), 'native')),
        'romajiTitle': _nonEmpty(sAt(at(node, 'title'), 'romaji')),
        'coverUrl': localCover,
        'type': nodeType == 'MANGA'
            ? 'manga'
            : nodeFormat == 'MOVIE'
                ? 'movie'
                : 'tvshow',
        'format': _nonEmpty(nodeFormat),
        'year': (year != null && year != 0) ? year : null,
        'rawRelationType': _nonEmpty(sAt(edge, 'relationType')) ?? 'SEQUEL',
        'score': (avg is num && avg != 0) ? _score1(avg / 10) : null,
        'episodes': iAt(node, 'episodes') != 0 ? iAt(node, 'episodes') : null,
        'chapters': iAt(node, 'chapters') != 0 ? iAt(node, 'chapters') : null,
        'volumes': iAt(node, 'volumes') != 0 ? iAt(node, 'volumes') : null,
        'externalSource': 'AniList',
      });
    }

    // -----------------------------------------------------------------------
    // 4. Create Rich Library Titles Across ALL Categories & Statuses
    // -----------------------------------------------------------------------
    final nmMangaIdRaw = iAt(noragamiMangaAL, 'id');
    final nmMangaIdStr = (nmMangaIdRaw != null && nmMangaIdRaw != 0)
        ? '$nmMangaIdRaw'
        : '59692';
    final bg3Description = _firstNonEmpty([
          sAt(bg3Steam, 'short_description'),
        ]) ??
        'Партийная ролевая игра во вселенной Dungeons & Dragons от Larian Studios.';

    final specs = <_MediaSpec>[
      // Anime (franchise part 2 -> Planned with release date in current month for Calendar Backlog Deadline!)
      _MediaSpec(
        key: 'noragami2',
        payload: {
          'type': 'tvshow',
          'isAnime': true,
          'title': 'Бездомный бог: Арагото',
          'romajiTitle': 'Noragami Aragoto',
          'altTitles': ['Noragami Aragoto', 'Бездомный бог 2', 'ノラガミ ARAGOTO'],
          'status': 0, // Planned
          'studio': 'bones',
          'director': 'Котаро Тамура',
          'releaseYear': 2015,
          'releaseDate': isoZ(addDays(now, 9)),
          'episodeDurationMinutes': 24,
          'genres': 'action, adventure, supernatural',
          'tags': 'Бисямонтэн, Эбису, Сиквел, Сёнэн',
          'description':
              'Второй сезон истории о боге без храма: прошлое Бисямонтэн и заговор на небесах Такамагахары.',
          'externalId': '21128',
          'externalSource': 'anilist',
          'externalRating': 8.1,
          'franchiseOrder': 2,
          'seasons': [
            {'seasonNumber': 1, 'title': 'Сезон 2', 'totalEpisodes': 13, 'currentEpisode': 0, 'status': 0},
          ],
        },
        coverUrl: sAt(at(aniListExtra[21128], 'coverImage'), 'extraLarge'),
      ),
      _MediaSpec(
        key: 'frieren',
        payload: {
          'type': 'tvshow',
          'isAnime': true,
          'title': 'Провожающая в последний путь Фрирен',
          'romajiTitle': 'Sousou no Frieren',
          'altTitles': ["Frieren: Beyond Journey's End", '葬送のフリーレン'],
          'status': 1, // InProgress
          'score': 10,
          'studio': 'Madhouse',
          'director': 'Кэйитиро Сайто',
          'watchedOn': 'AniList',
          'releaseYear': 2023,
          'releaseDate': '2023-09-29T00:00:00Z',
          'releaseStatus': 'RELEASING',
          'episodeDurationMinutes': 24,
          'genres': 'adventure, drama, fantasy',
          'tags': 'Эльфы, Магия, Дорога, Меланхолия',
          'description':
              'Эльфийка Фрирен отправляется в новое путешествие к краю земли, чтобы переосмыслить годы, проведённые с отрядом героев.',
          'externalId': '154587',
          'externalSource': 'anilist',
          'externalRating': 9.1,
          'seasons': [
            {
              'seasonNumber': 1,
              'title': 'Сезон 1',
              'totalEpisodes': 28,
              'currentEpisode': 18,
              'status': 1,
              'episodesData': jsonEncode([
                for (var idx = 0; idx < 28; idx++)
                  {
                    'number': idx + 1,
                    'title': 'Эпизод ${idx + 1}',
                    'airDate': idx == 18
                        ? isoDate(addDays(now, -4))
                        : idx == 19
                            ? isoDate(addDays(now, 3))
                            : '2023-10-${_pad((idx % 28) + 1)}',
                  },
              ]),
            },
          ],
        },
        coverUrl: sAt(at(aniListExtra[154587], 'coverImage'), 'extraLarge'),
      ),
      _MediaSpec(
        key: 'fmab',
        payload: {
          'type': 'tvshow',
          'isAnime': true,
          'title': 'Стальной алхимик: Братство',
          'romajiTitle': 'Fullmetal Alchemist: Brotherhood',
          'status': 2, // Completed
          'score': 10,
          'studio': 'bones',
          'releaseYear': 2009,
          'releaseDate': '2009-04-05T00:00:00Z',
          'episodeDurationMinutes': 24,
          'genres': 'action, adventure, drama, fantasy',
          'tags': 'Алхимия, Братья, Философский камень',
          'description': 'Братья Элрики ищут Философский камень, чтобы вернуть утраченные тела.',
          'externalId': '5114',
          'externalSource': 'anilist',
          'externalRating': 9, // JS literal 9.0 stringifies as 9
          'seasons': [
            {'seasonNumber': 1, 'title': 'Сезон 1', 'totalEpisodes': 64, 'currentEpisode': 64, 'status': 2},
          ],
        },
        coverUrl: sAt(at(aniListExtra[5114], 'coverImage'), 'extraLarge'),
        finishedMonthsAgo: 1,
      ),
      _MediaSpec(
        key: 'yourname',
        payload: {
          'type': 'movie',
          'isAnime': true,
          'title': 'Твоё имя',
          'romajiTitle': 'Kimi no Na wa.',
          'status': 2, // Completed
          'score': 9,
          'studio': 'CoMix Wave Films',
          'director': 'Макото Синкай',
          'durationMinutes': 106,
          'releaseYear': 2016,
          'releaseDate': '2016-08-26T00:00:00Z',
          'genres': 'drama, romance, supernatural',
          'tags': 'Комета, Обмен телами, Токио',
          'description':
              'История юноши из Токио и девушки из провинции, которые внезапно меняются телами во сне.',
          'externalId': '21519',
          'externalSource': 'anilist',
          'externalRating': 8.6,
        },
        coverUrl: sAt(at(aniListExtra[21519], 'coverImage'), 'extraLarge'),
        finishedMonthsAgo: 2,
      ),
      _MediaSpec(
        key: 'kimetsu',
        payload: {
          'type': 'tvshow',
          'isAnime': true,
          'title': 'Клинок, рассекающий демонов',
          'romajiTitle': 'Kimetsu no Yaiba',
          'status': 4, // Dropped
          'score': 6,
          'studio': 'ufotable',
          'releaseYear': 2019,
          'releaseDate': '2019-04-06T00:00:00Z',
          'episodeDurationMinutes': 24,
          'genres': 'action, fantasy',
          'tags': 'Демоны, Катана, Сёнэн',
          'description': 'Тандзиро вступает в корпус истребителей демонов ради спасения сестры.',
          'externalId': '101922',
          'externalSource': 'anilist',
          'externalRating': 8.4,
          'seasons': [
            {'seasonNumber': 1, 'title': 'Сезон 1', 'totalEpisodes': 26, 'currentEpisode': 11, 'status': 4},
          ],
        },
        coverUrl: sAt(at(aniListExtra[101922], 'coverImage'), 'extraLarge'),
        dropReason: 'fillers',
        dropNotes: 'Слишком предсказуемая формула арок и затянутые объяснения приёмов.',
      ),

      // TV Shows (non-anime)
      _MediaSpec(
        key: 'breakingbad',
        payload: {
          'type': 'tvshow',
          'isAnime': false,
          'title': 'Во все тяжкие',
          'romajiTitle': 'Breaking Bad',
          'status': 2, // Completed
          'score': 10,
          'director': 'Винс Гиллиган',
          'network': 'AMC',
          'releaseYear': 2008,
          'releaseDate': '2008-01-20T00:00:00Z',
          'episodeDurationMinutes': 47,
          'genres': 'crime, drama, thriller',
          'tags': 'Альбукерке, Хайзенберг, Химия',
          'description': 'Учитель химии Уолтер Уайт превращается в безжалостного наркобарона.',
          'externalId': '1396',
          'externalSource': 'tmdb',
          'externalRating': 9.5,
          'seasons': [
            {'seasonNumber': 1, 'title': 'Сезон 1', 'totalEpisodes': 7, 'currentEpisode': 7, 'status': 2},
            {'seasonNumber': 2, 'title': 'Сезон 2', 'totalEpisodes': 13, 'currentEpisode': 13, 'status': 2},
            {'seasonNumber': 3, 'title': 'Сезон 3', 'totalEpisodes': 13, 'currentEpisode': 13, 'status': 2},
          ],
        },
        coverUrl: bbPoster,
        finishedMonthsAgo: 3,
      ),
      _MediaSpec(
        key: 'severance',
        payload: {
          'type': 'tvshow',
          'isAnime': false,
          'title': 'Разделение',
          'romajiTitle': 'Severance',
          'status': 1, // InProgress
          'score': 9,
          'director': 'Бен Стиллер',
          'network': 'Apple TV+',
          'releaseYear': 2022,
          'releaseDate': '2022-02-18T00:00:00Z',
          'releaseStatus': 'RELEASING',
          'episodeDurationMinutes': 50,
          'genres': 'sci_fi, thriller, drama',
          'tags': 'Офис, Память, Антиутопия, Тайна',
          'description':
              'Сотрудники корпорации Lumon проходят процедуру разделения рабочих и личных воспоминаний.',
          'externalId': '95396',
          'externalSource': 'tmdb',
          'externalRating': 8.7,
          'seasons': [
            {'seasonNumber': 1, 'title': 'Сезон 1', 'totalEpisodes': 9, 'currentEpisode': 9, 'status': 2},
            {
              'seasonNumber': 2,
              'title': 'Сезон 2',
              'totalEpisodes': 10,
              'currentEpisode': 4,
              'status': 1,
              'episodesData': jsonEncode([
                for (var idx = 0; idx < 10; idx++)
                  {
                    'number': idx + 1,
                    'title': 'Глава ${idx + 1}',
                    'airDate': idx == 4
                        ? isoDate(addDays(now, -2))
                        : idx == 5
                            ? isoDate(addDays(now, 5))
                            : '2025-02-${_pad(idx + 10)}',
                  },
              ]),
            },
          ],
        },
        coverUrl: sevPoster,
      ),
      _MediaSpec(
        key: 'tlou',
        payload: {
          'type': 'tvshow',
          'isAnime': false,
          'title': 'Одни из нас',
          'romajiTitle': 'The Last of Us',
          'status': 3, // OnHold
          'score': 8,
          'network': 'HBO',
          'releaseYear': 2023,
          'releaseDate': '2023-01-15T00:00:00Z',
          'episodeDurationMinutes': 55,
          'genres': 'drama, post_apocalypse, action',
          'tags': 'Выживание, Элли, Джоэл',
          'description': 'Контрабандист Джоэл сопровождает девочку Элли через разрушенные США.',
          'externalId': '100088',
          'externalSource': 'tmdb',
          'externalRating': 8.8,
          'seasons': [
            {'seasonNumber': 1, 'title': 'Сезон 1', 'totalEpisodes': 9, 'currentEpisode': 5, 'status': 3},
          ],
        },
        coverUrl: tlouPoster,
      ),

      // Movies
      _MediaSpec(
        key: 'interstellar',
        payload: {
          'type': 'movie',
          'isAnime': false,
          'title': 'Интерстеллар',
          'romajiTitle': 'Interstellar',
          'status': 2, // Completed
          'score': 10,
          'director': 'Кристофер Нолан',
          'studio': 'Syncopy',
          'durationMinutes': 169,
          'releaseYear': 2014,
          'releaseDate': '2014-11-07T00:00:00Z',
          'genres': 'sci_fi, drama, adventure',
          'tags': 'Космос, Гравитация, Чёрная дыра, Время',
          'description': 'Экспедиция сквозь червоточину в поисках нового дома для человечества.',
          'externalId': '157336',
          'externalSource': 'tmdb',
          'externalRating': 8.7,
        },
        coverUrl: interstellarPoster,
        finishedMonthsAgo: 1,
      ),
      _MediaSpec(
        key: 'inception',
        payload: {
          'type': 'movie',
          'isAnime': false,
          'title': 'Начало',
          'romajiTitle': 'Inception',
          'status': 2, // Completed
          'score': 9,
          'director': 'Кристофер Нолан',
          'studio': 'Warner Bros.',
          'durationMinutes': 148,
          'releaseYear': 2010,
          'releaseDate': '2010-07-16T00:00:00Z',
          'genres': 'sci_fi, action, thriller',
          'tags': 'Сны, Подсознание, Ограбление',
          'description': 'Кобб и его команда проникают в сны, чтобы внедрить идею в подсознание цели.',
          'externalId': '27205',
          'externalSource': 'tmdb',
          'externalRating': 8.4,
        },
        coverUrl: inceptionPoster,
        finishedMonthsAgo: 4,
      ),
      _MediaSpec(
        key: 'matrix',
        payload: {
          'type': 'movie',
          'isAnime': false,
          'title': 'Матрица: Перезагрузка',
          'romajiTitle': 'The Matrix Reloaded',
          'status': 4, // Dropped
          'score': 5,
          'director': 'Сёстры Вачовски',
          'studio': 'Village Roadshow',
          'durationMinutes': 138,
          'releaseYear': 2003,
          'releaseDate': '2003-05-15T00:00:00Z',
          'genres': 'sci_fi, action',
          'tags': 'Киберпанк, Виртуальная реальность',
          'description': 'Нео узнаёт больше об архитектуре Матрицы и грядущей атаке машин на Зион.',
          'externalId': '604',
          'externalSource': 'tmdb',
          'externalRating': 7.2,
        },
        coverUrl: matrixPoster,
        dropReason: 'no_time',
        dropNotes: 'Перегруженная философия в середине пересмотра.',
      ),

      // Manga
      _MediaSpec(
        key: 'noragami_manga',
        payload: {
          'type': 'manga',
          'title': 'Бездомный бог (Манга)',
          'romajiTitle': 'Noragami',
          'author': 'Adachitoka',
          'status': 1, // InProgress
          'score': 9,
          'totalChapters': 109,
          'currentChapter': 45,
          'totalVolumes': 27,
          'currentVolume': 12,
          'releaseYear': 2010,
          'releaseDate': '2010-12-06T00:00:00Z',
          'genres': 'action, drama, supernatural, shounen',
          'tags': 'Боги, Ёкаи, Оригинал',
          'description': 'Оригинальная манга Адатитоки о скитаниях бога Ято, Хиёри и Юкинэ.',
          'externalId': nmMangaIdStr,
          'externalSource': 'anilist',
          'externalRating': 8.3,
          'franchiseOrder': 3,
        },
        coverUrl: _firstNonEmpty([
          sAt(at(noragamiMangaAL, 'coverImage'), 'extraLarge'),
          sAt(at(noragamiAL, 'coverImage'), 'extraLarge'),
        ]),
      ),
      _MediaSpec(
        key: 'berserk',
        payload: {
          'type': 'manga',
          'title': 'Берсерк',
          'romajiTitle': 'Berserk',
          'author': 'Кэнтаро Миура',
          'status': 2, // Completed
          'score': 10,
          'totalChapters': 364,
          'currentChapter': 364,
          'totalVolumes': 41,
          'currentVolume': 41,
          'releaseYear': 1989,
          'releaseDate': '1989-08-25T00:00:00Z',
          'genres': 'dark_fantasy, seinen, action, drama',
          'tags': 'Гатс, Мечи, Средневековье, Демоны',
          'description': 'Эпическая сага о Чёрном Мечнике Гатсе и его борьбе против судьбы.',
          'externalId': '30002',
          'externalSource': 'anilist',
          'externalRating': 9.4,
        },
        coverUrl: sAt(at(aniListExtra[30002], 'coverImage'), 'extraLarge'),
        finishedMonthsAgo: 2,
      ),
      _MediaSpec(
        key: 'chainsaw',
        payload: {
          'type': 'manga',
          'title': 'Человек-бензопила',
          'romajiTitle': 'Chainsaw Man',
          'author': 'Тацуки Фудзимото',
          'status': 3, // OnHold
          'score': 8,
          'totalChapters': 180,
          'currentChapter': 97,
          'totalVolumes': 18,
          'currentVolume': 11,
          'releaseYear': 2018,
          'releaseDate': '2018-12-03T00:00:00Z',
          'genres': 'action, horror, shounen',
          'tags': 'Демоны, Безумие, Охотники',
          'description': 'Дэндзи заключает контракт с демоном Потитой и становится охотником на демонов.',
          'externalId': '105778',
          'externalSource': 'anilist',
          'externalRating': 8.7,
        },
        coverUrl: sAt(at(aniListExtra[105778], 'coverImage'), 'extraLarge'),
      ),

      // Games (with Steam achievements!)
      _MediaSpec(
        key: 'bg3',
        payload: {
          'type': 'game',
          'title': "Baldur's Gate 3",
          'status': 1, // InProgress
          'platform': 'PC',
          'userPlatform': 'Steam',
          'hoursPlayed': 125,
          'score': 10,
          'studio': 'Larian Studios',
          'releaseYear': 2023,
          'releaseDate': '2023-08-03T00:00:00Z',
          'genres': 'rpg, strategy, fantasy',
          'tags': 'D&D, Пошаговая, Свобода выбора, Кооператив',
          'description': bg3Description,
          'externalId': '1086940',
          'externalSource': 'steam',
          'externalRating': 9.6,
          'unlockedAchievements':
              jsonEncode(['Descent from Avernus', 'Roleplayer', 'Plot Twist']),
        },
        coverUrl:
            'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/library_600x900_2x.jpg',
        achievements: {
          'total': 54,
          'items': [
            {
              'name': 'Descent from Avernus',
              'description': 'Take control of the nautiloid and escape the Hells.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg',
            },
            {
              'name': 'Roleplayer',
              'description': 'Complete ten inspiration goals in a single playthrough.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg',
            },
            {
              'name': 'Plot Twist',
              'description': 'Pull off a surprising betrayal.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg',
            },
            {
              'name': 'Critical Hit',
              'description': 'Finish the game in Tactician mode.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1086940/header.jpg',
            },
          ],
        },
      ),
      _MediaSpec(
        key: 'cp2077',
        payload: {
          'type': 'game',
          'title': 'Cyberpunk 2077',
          'status': 2, // Completed
          'platform': 'PC',
          'userPlatform': 'Steam',
          'hoursPlayed': 85,
          'score': 9,
          'studio': 'CD PROJEKT RED',
          'releaseYear': 2020,
          'releaseDate': '2020-12-10T00:00:00Z',
          'genres': 'rpg, sandbox, cyberpunk',
          'tags': 'Найт-Сити, Импланты, Сюжет',
          'description': 'Приключенческая ролевая игра в мегаполисе Найт-Сити.',
          'externalId': '1091500',
          'externalSource': 'steam',
          'externalRating': 8.6,
          'unlockedAchievements': jsonEncode(['The Fool', 'The Star', 'Breathtaking']),
        },
        coverUrl:
            'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/library_600x900_2x.jpg',
        finishedMonthsAgo: 2,
        achievements: {
          'total': 57,
          'items': [
            {
              'name': 'The Fool',
              'description': 'Become a mercenary.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/header.jpg',
            },
            {
              'name': 'The Star',
              'description': 'Leave Night City with the Aldecaldos.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/header.jpg',
            },
            {
              'name': 'Breathtaking',
              'description':
                  'Collect all items that once belonged to Johnny Silverhand.',
              'iconUrl':
                  'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1091500/header.jpg',
            },
          ],
        },
      ),
      _MediaSpec(
        key: 'hollow',
        payload: {
          'type': 'game',
          'title': 'Hollow Knight',
          'status': 2, // Completed
          'platform': 'PC',
          'userPlatform': 'Steam',
          'hoursPlayed': 46,
          'score': 10,
          'studio': 'Team Cherry',
          'releaseYear': 2017,
          'releaseDate': '2017-02-24T00:00:00Z',
          'genres': 'indie, platformer',
          'tags': 'Халлоунест, Сложность, Атмосфера',
          'description': 'Классическая 2D-метроидвания в заброшенном подземном королевстве насекомых.',
          'externalId': '367520',
          'externalSource': 'steam',
          'externalRating': 9.5,
        },
        coverUrl:
            'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/367520/library_600x900_2x.jpg',
        finishedMonthsAgo: 0,
      ),
      _MediaSpec(
        key: 'starfield',
        payload: {
          'type': 'game',
          'title': 'Starfield',
          'status': 4, // Dropped
          'platform': 'PC',
          'userPlatform': 'Steam',
          'hoursPlayed': 18,
          'score': 4,
          'studio': 'Bethesda Game Studios',
          'releaseYear': 2023,
          'releaseDate': '2023-09-06T00:00:00Z',
          'genres': 'rpg, sci_fi, sandbox',
          'tags': 'Космос, Планеты, Гринд',
          'description': 'Космическая RPG от авторов Skyrim и Fallout.',
          'externalId': '1716740',
          'externalSource': 'steam',
          'externalRating': 7.4,
        },
        coverUrl:
            'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1716740/library_600x900_2x.jpg',
        dropReason: 'grind',
        dropNotes: 'Пустые процедурные планеты и бесконечные экраны загрузки.',
      ),

      // Books (with ISBN & Publisher -> Studio!)
      _MediaSpec(
        key: 'dune',
        payload: {
          'type': 'book',
          'title': 'Дюна',
          'author': 'Фрэнк Герберт',
          'studio': 'АСТ',
          'isbn': '978-5-17-083654-3',
          'format': 'book',
          'status': 2, // Completed
          'score': 10,
          'totalPages': 704,
          'releaseYear': 1965,
          'releaseDate': '1965-08-01T00:00:00Z',
          'genres': 'sci_fi, space_opera, philosophical',
          'tags': 'Арракис, Пряность, Черви, Империя',
          'description': 'Монументальная научно-фантастическая сага о пустынной планете Арракис.',
          'externalId': 'OL893415W',
          'externalSource': 'openlibrary',
          'externalRating': 8.9,
        },
        coverUrl: 'https://covers.openlibrary.org/b/isbn/9780441172719-L.jpg',
        finishedMonthsAgo: 1,
        currentPage: 704,
      ),
      _MediaSpec(
        key: 'crime',
        payload: {
          'type': 'book',
          'title': 'Преступление и наказание',
          'author': 'Фёдор Достоевский',
          'studio': 'Азбука',
          'isbn': '978-5-389-04926-0',
          'format': 'book',
          'status': 2, // Completed
          'score': 9,
          'totalPages': 608,
          'releaseYear': 1866,
          'releaseDate': '1866-01-01T00:00:00Z',
          'genres': 'classic, psychological, mystery',
          'tags': 'Петербург, Философия, Совесть',
          'description': 'Классический роман о теории Раскольникова и муках совести.',
          'externalId': 'OL16724722W',
          'externalSource': 'openlibrary',
          'externalRating': 8.8,
        },
        coverUrl: 'https://covers.openlibrary.org/b/isbn/9780140449136-L.jpg',
        finishedMonthsAgo: 4,
        currentPage: 608,
      ),
      _MediaSpec(
        key: 'threebody',
        payload: {
          'type': 'book',
          'title': 'Задача трёх тел',
          'author': 'Лю Цысинь',
          'studio': 'Эксмо',
          'isbn': '978-5-04-099985-9',
          'format': 'book',
          'status': 1, // InProgress
          'score': 9,
          'totalPages': 480,
          'releaseYear': 2008,
          'releaseDate': '2008-01-01T00:00:00Z',
          'genres': 'sci_fi',
          'tags': 'Космос, Трисолярис, Физика',
          'description': 'Первый контакт человечества с инопланетной цивилизацией Трисолярис.',
          'externalId': 'OL17342297W',
          'externalSource': 'openlibrary',
          'externalRating': 8.5,
        },
        coverUrl: 'https://covers.openlibrary.org/b/isbn/9780765377067-L.jpg',
        currentPage: 210,
      ),
      _MediaSpec(
        key: 'book1984',
        payload: {
          'type': 'book',
          'title': '1984',
          'author': 'Джордж Оруэлл',
          'studio': 'АСТ',
          'isbn': '978-5-17-148844-4',
          'format': 'book',
          'status': 0, // Planned
          'totalPages': 320,
          'releaseYear': 1949,
          'releaseDate': isoZ(addDays(now, 14)),
          'genres': 'classic',
          'tags': 'Большой Брат, Океания, Тоталитаризм',
          'description': 'Роман-антиутопия о тоталитарном обществе под вечным наблюдением.',
          'externalId': 'OL1168083W',
          'externalSource': 'openlibrary',
          'externalRating': 8.7,
        },
        coverUrl: 'https://covers.openlibrary.org/b/isbn/9780451524935-L.jpg',
      ),
    ];

    final createdMap = <String, _CreatedMedia>{};
    createdMap['noragami'] = _CreatedMedia(noragami);

    for (final spec in specs) {
      // Omit externalId/externalSource on POST so CreateMediaHandler doesn't enqueue background
      // enrichment jobs that could overwrite seeded covers/seasons; apply them in SQLite below.
      final cleanPayload = Map<String, Object?>.from(spec.payload)
        ..remove('externalId')
        ..remove('externalSource');
      final created = asMap(await apiJson('/api/media', 'POST', cleanPayload))!;
      final extExternalId = spec.payload['externalId'] as String?;
      final extExternalSource = spec.payload['externalSource'] as String?;
      createdMap[spec.key] = _CreatedMedia(created,
          spec: spec, extExternalId: extExternalId, extExternalSource: extExternalSource);
      final coverUrl = _nonEmpty(spec.coverUrl);
      if (coverUrl != null) {
        final dl = await downloadBuffer(coverUrl);
        if (dl != null) {
          await uploadCoverByBytes(created['id']?.toString() ?? '', dl.buf, '${spec.key}.jpg',
              _nonEmpty(extExternalSource) ?? 'local', true);
        }
      }
      stdout.writeln(
          '  ✓ Created ${spec.payload['type']}: ${spec.payload['title']} (${created['id']})');
    }

    // -----------------------------------------------------------------------
    // 5. Create Lists (2 manual + 2 smart lists)
    // -----------------------------------------------------------------------
    final list1 = asMap(await apiJson('/api/lists', 'POST', {
      'name': 'Золотая коллекция',
      'description': 'Лучшие произведения с высокими оценками и сильной атмосферой',
      'icon': 'star',
      'color': '#c08a3e',
    }))!;
    for (final k in ['noragami', 'frieren', 'fmab', 'interstellar', 'bg3', 'berserk']) {
      await apiJson('/api/lists/${list1['id']}/items', 'POST', {'mediaId': createdMap[k]!.id});
    }

    final list2 = asMap(await apiJson('/api/lists', 'POST', {
      'name': 'Марафон на выходные',
      'description': 'Тайтлы в планах и активном прохождении на ближайший уикенд',
      'icon': 'bookmark',
      'color': '#4a72b8',
    }))!;
    for (final k in ['noragami2', 'severance', 'threebody', 'book1984']) {
      await apiJson('/api/lists/${list2['id']}/items', 'POST', {'mediaId': createdMap[k]!.id});
    }

    await apiJson('/api/lists', 'POST', {
      'name': 'Шедевры 9+',
      'description': 'Умный список всех тайтлов с оценкой 9 и 10 баллов',
      'icon': 'sparkles',
      'color': '#473bb8',
      'smartQueryJson': jsonEncode({'minScore': 9, 'sortBy': 'score', 'sortOrder': 'desc'}),
    });

    await apiJson('/api/lists', 'POST', {
      'name': 'Короткие сериалы и аниме',
      'description': 'Запланированные и текущие шоу до 24 серий',
      'icon': 'flame',
      'color': '#3f8f6b',
      'smartQueryJson': jsonEncode({
        'categories': ['anime', 'tvshow'],
        'maxEpisodes': 24,
      }),
    });
    stdout.writeln('  ✓ Created 4 custom & smart lists');

    // -----------------------------------------------------------------------
    // 6. Create Goals for Current Year
    // -----------------------------------------------------------------------
    await apiJson('/api/goals', 'POST', {
      'title': 'Пройти 4 игры в $curYear',
      'description': 'Закрыть ключевые сюжетные RPG и инди-хиты года',
      'icon': 'game',
      'year': curYear,
      'targetCount': 4,
      'category': 'game',
    });
    await apiJson('/api/goals', 'POST', {
      'title': 'Посмотреть 5 аниме в $curYear',
      'description': 'Классика от студии bones и свежие онгоинги',
      'icon': 'tv',
      'year': curYear,
      'targetCount': 5,
      'category': 'anime',
    });
    await apiJson('/api/goals', 'POST', {
      'title': 'Прочитать 4 книги в $curYear',
      'description': 'Научная фантастика и мировая классика',
      'icon': 'book',
      'year': curYear,
      'targetCount': 4,
      'category': 'book',
    });
    await apiJson('/api/goals', 'POST', {
      'title': 'Закрыть 12 тайтлов за $curYear',
      'description': 'Общий годовой вызов по всей библиотеке',
      'icon': 'trophy',
      'year': curYear,
      'targetCount': 12,
      'category': 'all',
    });
    stdout.writeln('  ✓ Created 4 yearly goals');

    // -----------------------------------------------------------------------
    // 7. Warm up Search Cache for "Noragami" & Navigation Categories
    // -----------------------------------------------------------------------
    try {
      await apiJson('/api/settings/navigation-categories', 'PUT', [
        {
          'id': 'ranobe',
          'label': 'Ранобэ',
          'icon': 'book',
          'parentType': 'Book',
          'matchKind': 'format',
          'matchValue': 'light_novel',
        },
      ]);
    } catch (_) {
      // non-fatal
    }

    stdout.writeln("🔍 Warming up search cache for 'Noragami'...");
    for (final t in ['anime', 'manga']) {
      try {
        final results = await apiJson('/api/external/search?query=Noragami&type=$t');
        final searchResults = results is List ? results : const <dynamic>[];
        // Warm image-proxy cache for top covers so SearchModal opens instantly
        for (final r in searchResults.take(6)) {
          final coverUrl = _nonEmpty(sAt(r, 'coverUrl'));
          if (coverUrl != null && coverUrl.startsWith('http')) {
            try {
              final client = HttpClient();
              try {
                final req = await client.getUrl(Uri.parse(
                    '$baseUrl/api/external/image-proxy?url=${Uri.encodeComponent(coverUrl)}'));
                final res = await req.close();
                await res.drain<void>();
              } finally {
                client.close(force: true);
              }
            } catch (_) {
              // non-fatal
            }
          }
        }
      } catch (_) {
        // non-fatal
      }
    }

    // -----------------------------------------------------------------------
    // 8. Stop server and enrich SQLite directly for fields not exposed by POST
    //    (CastJson, StaffJson, CreatorImageUrl, QuotesJson, Notes, RelatedMediaJson,
    //     RecommendationsJson, AchievementsJson, Franchises, Backdated Events,
    //     Calendar NextAutoRefreshAt, NeedsReview pending matches + duplicate conflict)
    // -----------------------------------------------------------------------
    await stopServer(srv);
    stdout.writeln('🗄️ Enriching SQLite database directly...');

    final db = SqliteDb.open(dbPath);

    final noragamiIdUpper = noragamiId.toUpperCase();

    // 8a. Franchise
    final franchiseCoverSrc = noragami['coverUrl'];
    final franchiseCover =
        franchiseCoverSrc is String ? franchiseCoverSrc.split('?')[0] : null;
    db.exec(
        'INSERT OR REPLACE INTO Franchises (Id, Name, Description, CoverUrl) VALUES ('
        '${sqlLit(franchiseId)}, ${sqlLit('Noragami (Бездомный бог)')}, '
        '${sqlLit('Франшиза Адатитоки о боге Ято, Хиёри Ики и синки Юкинэ')}, '
        '${sqlLit(_nonEmpty(franchiseCover))})');

    // 8b. Update Noragami rich fields
    final quotesJson = jsonEncode([
      {
        'id': 'q1',
        'text':
            'Твоё желание услышано громко и чётко! Я — бог Ято, и за 5 иен исполню любую просьбу.',
        'pageOrContext': 'Сезон 1, Эпизод 1',
        'createdAt': isoZ(addDays(now, -12)),
      },
      {
        'id': 'q2',
        'text':
            'Даже если у бога нет собственного храма, он всё равно остаётся богом, пока о нём помнит хотя бы один человек.',
        'pageOrContext': 'Сезон 1, Эпизод 5',
        'createdAt': isoZ(addDays(now, -7)),
      },
      {
        'id': 'q3',
        'text': 'Имя — это узы, связывающие душу с этим миром. Не потеряй себя, Юкинэ.',
        'pageOrContext': 'Сезон 1, Эпизод 9',
        'createdAt': isoZ(addDays(now, -2)),
      },
    ]);

    final noragamiNotes =
        'Потрясающий баланс лёгкой комедии и мрачной японской мифологии.\n'
        'Саундтрек Таку Ивасаки и постановка боёв от студии bones — на высоте с первой серии.\n'
        'После первого сезона обязательно переключиться на Noragami Aragoto и мангу с 39 главы.';

    final linkedSourcesJson = jsonEncode([
      {
        'source': 'AniList',
        'externalId': '20447',
        'url': 'https://anilist.co/anime/20447',
        'isPrimary': true,
        'title': 'Noragami',
        'providedFields': [
          'Обложка',
          'Синопсис',
          'Персонажи',
          'Персонал',
          'Связанное',
          'Рекомендации',
          'Рейтинг'
        ],
      },
      {
        'source': 'Shikimori',
        'externalId': '20507',
        'url': 'https://shikimori.one/animes/20507-noragami',
        'isPrimary': false,
        'title': 'Бездомный бог',
        'providedFields': ['Название', 'Синопсис', 'Жанры', 'Рейтинг'],
      },
      {
        'source': 'AnimeLib',
        'externalId': 'noragami',
        'url': 'https://anilib.me/ru/anime/noragami',
        'isPrimary': false,
        'title': 'Бездомный бог',
        'providedFields': ['Озвучка', 'Рейтинг'],
      },
      {
        'source': 'Kitsu',
        'externalId': '8016',
        'url': 'https://kitsu.app/anime/noragami',
        'isPrimary': false,
        'title': 'Noragami',
        'providedFields': ['Эпизоды', 'Рейтинг'],
      },
    ]);

    db.exec('''
      UPDATE MediaItems
      SET
        OriginalTitle = ${sqlLit('ノラガミ')},
        CastJson = ${sqlLit(jsonEncode(castList))},
        StaffJson = ${sqlLit(jsonEncode(staffList))},
        CreatorImageUrl = ${sqlLit(creatorImageUrl)},
        Notes = ${sqlLit(noragamiNotes)},
        QuotesJson = ${sqlLit(quotesJson)},
        DetailedScoreJson = ${sqlLit(jsonEncode({'story': 9, 'visuals': 9, 'music': 10, 'characters': 10}))},
        RelatedMediaJson = ${sqlLit(jsonEncode(relatedList))},
        RelatedSource = ${sqlLit('AniList')},
        RecommendationsJson = ${sqlLit(jsonEncode(recList))},
        RecommendationsUpdatedAt = ${sqlLit(toSqliteDate(now))},
        LinkedSourcesJson = ${sqlLit(linkedSourcesJson)},
        FranchiseId = ${sqlLit(franchiseId)},
        FranchiseOrder = 1,
        StartedAt = ${sqlLit(toSqliteDate(addDays(now, -14)))},
        LastActivityAt = ${sqlLit(toSqliteDate(addDays(now, -1)))},
        NextAutoRefreshAt = NULL,
        ReleaseStatus = 'FINISHED',
        TranslatedSynopsis = ${sqlLit('Ято — незначительный бог без святилища, мечтающий о миллионах последователей. За символические 5 иен он берётся за любую работу, пока не сталкивается с девушкой Хиёри и блудным духом Юкинэ.')},
        ExternalId = '20447',
        ExternalSource = 'anilist'
      WHERE Id = ${sqlLit(noragamiIdUpper)}
    ''');

    // Link Noragami Aragoto & Noragami Manga to the same Franchise
    for (final fk in ['noragami2', 'noragami_manga']) {
      final fid = createdMap[fk]!.id.toUpperCase();
      db.exec(
          'UPDATE MediaItems SET FranchiseId = ${sqlLit(franchiseId)} WHERE Id = ${sqlLit(fid)}');
    }
    // Set Noragami Aragoto ReleaseDate in Sqlite format so Calendar backlog-deadlines catches it!
    db.exec('UPDATE MediaItems SET ReleaseDate = ${sqlLit(toSqliteDate(addDays(now, 9)))} '
        'WHERE Id = ${sqlLit(createdMap['noragami2']!.id.toUpperCase())}');
    // Set 1984 ReleaseDate in Sqlite format for Calendar
    db.exec('UPDATE MediaItems SET ReleaseDate = ${sqlLit(toSqliteDate(addDays(now, 14)))} '
        'WHERE Id = ${sqlLit(createdMap['book1984']!.id.toUpperCase())}');
    // Set NextAutoRefreshAt on current ongoing releases (Severance, Frieren, Noragami Manga)
    db.exec('UPDATE MediaItems SET NextAutoRefreshAt = ${sqlLit(toSqliteDate(addDays(now, 6)))} '
        'WHERE Id = ${sqlLit(createdMap['severance']!.id.toUpperCase())}');
    db.exec('UPDATE MediaItems SET NextAutoRefreshAt = ${sqlLit(toSqliteDate(addDays(now, 8)))} '
        'WHERE Id = ${sqlLit(createdMap['frieren']!.id.toUpperCase())}');
    db.exec('UPDATE MediaItems SET NextAutoRefreshAt = ${sqlLit(toSqliteDate(addDays(now, 11)))} '
        'WHERE Id = ${sqlLit(createdMap['noragami_manga']!.id.toUpperCase())}');

    // Update season episode progress (POST /api/media initializes CurrentEpisode to 0)
    void updateSeason(String tvShowId, int seasonNumber, int currentEpisode, int status) {
      db.exec('UPDATE TvSeasons SET CurrentEpisode = $currentEpisode, Status = $status '
          'WHERE TvShowId = ${sqlLit(tvShowId)} AND SeasonNumber = $seasonNumber');
    }

    updateSeason(noragamiIdUpper, 1, 2, 1);
    updateSeason(createdMap['frieren']!.id.toUpperCase(), 1, 18, 1);
    updateSeason(createdMap['fmab']!.id.toUpperCase(), 1, 64, 2);
    updateSeason(createdMap['kimetsu']!.id.toUpperCase(), 1, 11, 4);
    updateSeason(createdMap['breakingbad']!.id.toUpperCase(), 1, 7, 2);
    updateSeason(createdMap['breakingbad']!.id.toUpperCase(), 2, 13, 2);
    updateSeason(createdMap['breakingbad']!.id.toUpperCase(), 3, 13, 2);
    updateSeason(createdMap['severance']!.id.toUpperCase(), 1, 9, 2);
    updateSeason(createdMap['severance']!.id.toUpperCase(), 2, 4, 1);
    updateSeason(createdMap['tlou']!.id.toUpperCase(), 1, 5, 3);

    // Ensure manga progress is persisted
    db.exec('UPDATE MediaItems SET CurrentChapter = 45, CurrentVolume = 12 WHERE Id = '
        '${sqlLit(createdMap['noragami_manga']!.id.toUpperCase())}');
    db.exec('UPDATE MediaItems SET CurrentChapter = 364, CurrentVolume = 41 WHERE Id = '
        '${sqlLit(createdMap['berserk']!.id.toUpperCase())}');
    db.exec('UPDATE MediaItems SET CurrentChapter = 97, CurrentVolume = 11 WHERE Id = '
        '${sqlLit(createdMap['chainsaw']!.id.toUpperCase())}');

    // Update book CurrentPage, drop reasons, finished dates, and game achievements
    for (final entry in createdMap.entries) {
      if (entry.key == 'noragami') continue;
      final spec = entry.value.spec!;
      final idUp = entry.value.id.toUpperCase();
      if (_nonEmpty(entry.value.extExternalId) != null ||
          _nonEmpty(entry.value.extExternalSource) != null) {
        db.exec(
            'UPDATE MediaItems SET ExternalId = ${sqlLit(_nonEmpty(entry.value.extExternalId))}, '
            'ExternalSource = ${sqlLit(_nonEmpty(entry.value.extExternalSource))} '
            'WHERE Id = ${sqlLit(idUp)}');
      }
      if (spec.currentPage != null) {
        db.exec('UPDATE MediaItems SET CurrentPage = ${spec.currentPage} WHERE Id = ${sqlLit(idUp)}');
      }
      if (_nonEmpty(spec.dropReason) != null) {
        db.exec(
            'UPDATE MediaItems SET DropReason = ${sqlLit(spec.dropReason)}, '
            'DropNotes = ${sqlLit(_nonEmpty(spec.dropNotes))} '
            'WHERE Id = ${sqlLit(idUp)}');
      }
      if (spec.achievements != null) {
        db.exec('UPDATE MediaItems SET AchievementsJson = ${sqlLit(jsonEncode(spec.achievements))} '
            'WHERE Id = ${sqlLit(idUp)}');
      }
      if (spec.finishedMonthsAgo != null) {
        final monthsAgo = spec.finishedMonthsAgo!;
        final finDate = jsUtcDate(curYear, curMonth0 - monthsAgo, 10 + monthsAgo * 3);
        final startDate = addDays(finDate, -14);
        db.exec(
            'UPDATE MediaItems SET StartedAt = ${sqlLit(toSqliteDate(startDate))}, '
            'FinishedAt = ${sqlLit(toSqliteDate(finDate))}, '
            'LastActivityAt = ${sqlLit(toSqliteDate(finDate))} '
            'WHERE Id = ${sqlLit(idUp)}');
      }
    }

    // 8c. Populate rich History Events across multiple months with varied natural times of day
    db.exec('DELETE FROM Events');
    const historyEvents = [
      _HistoryEvent(id: 'noragami', type: 3, oldVal: '1', newVal: '2', daysAgo: 0, hour: 21, minute: 35),
      _HistoryEvent(id: 'bg3', type: 3, oldVal: '118', newVal: '125', daysAgo: 1, hour: 23, minute: 8),
      _HistoryEvent(id: 'severance', type: 3, oldVal: '3', newVal: '4', daysAgo: 2, hour: 20, minute: 12),
      _HistoryEvent(id: 'hollow', type: 1, oldVal: '1', newVal: '2', daysAgo: 3, hour: 18, minute: 45),
      _HistoryEvent(id: 'hollow', type: 2, oldVal: '0', newVal: '10', daysAgo: 3, hour: 18, minute: 47),
      _HistoryEvent(id: 'threebody', type: 3, oldVal: '165', newVal: '210', daysAgo: 5, hour: 14, minute: 20),
      _HistoryEvent(id: 'noragami_manga', type: 3, oldVal: '38', newVal: '45', daysAgo: 7, hour: 19, minute: 15),
      _HistoryEvent(id: 'noragami', type: 0, oldVal: null, newVal: 'Бездомный бог', daysAgo: 14, hour: 12, minute: 5),
      _HistoryEvent(id: 'starfield', type: 1, oldVal: '1', newVal: '4', daysAgo: 19, hour: 22, minute: 18),
      _HistoryEvent(id: 'fmab', type: 1, oldVal: '1', newVal: '2', daysAgo: 28, hour: 20, minute: 41),
      _HistoryEvent(id: 'fmab', type: 2, oldVal: '0', newVal: '10', daysAgo: 28, hour: 20, minute: 43),
      _HistoryEvent(id: 'dune', type: 1, oldVal: '1', newVal: '2', daysAgo: 35, hour: 16, minute: 52),
      _HistoryEvent(id: 'dune', type: 2, oldVal: '0', newVal: '10', daysAgo: 35, hour: 16, minute: 54),
      _HistoryEvent(id: 'interstellar', type: 1, oldVal: '0', newVal: '2', daysAgo: 42, hour: 23, minute: 19),
      _HistoryEvent(id: 'yourname', type: 1, oldVal: '1', newVal: '2', daysAgo: 58, hour: 19, minute: 48),
      _HistoryEvent(id: 'cp2077', type: 1, oldVal: '1', newVal: '2', daysAgo: 64, hour: 15, minute: 33),
      _HistoryEvent(id: 'berserk', type: 1, oldVal: '1', newVal: '2', daysAgo: 72, hour: 21, minute: 7),
      _HistoryEvent(id: 'breakingbad', type: 1, oldVal: '1', newVal: '2', daysAgo: 95, hour: 22, minute: 14),
      _HistoryEvent(id: 'crime', type: 1, oldVal: '1', newVal: '2', daysAgo: 118, hour: 17, minute: 26),
      _HistoryEvent(id: 'inception', type: 1, oldVal: '0', newVal: '2', daysAgo: 130, hour: 13, minute: 50),
    ];
    for (final ev in historyEvents) {
      final evtDate = utcAt(addDays(now, -ev.daysAgo), ev.hour, ev.minute, (ev.minute * 7) % 60);
      db.exec(
          'INSERT INTO Events (Id, MediaId, Type, OldValue, NewValue, CreatedAt) VALUES ('
          '${sqlLit(upperUuid())}, ${sqlLit(createdMap[ev.id]!.id.toUpperCase())}, '
          '${sqlLit(ev.type)}, ${sqlLit(ev.oldVal)}, ${sqlLit(ev.newVal)}, '
          '${sqlLit(toSqliteDate(evtDate))})');
    }
    stdout.writeln('  ✓ Seeded ${historyEvents.length} history events across 4+ months');

    // 8d. Seed NeedsReview records (SyncStatus = 3) for BackgroundJobsModal -> Review tab!
    final steinsGateAL = aniListExtra[9253];
    final tokyoGhoulAL = aniListExtra[85611];

    final rev1Id = upperUuid();
    final rev1Cover = await saveLocalAsset(
        rev1Id,
        'pending',
        'cand1',
        _firstNonEmpty([
          sAt(at(steinsGateAL, 'coverImage'), 'extraLarge'),
          sAt(at(noragamiAL, 'coverImage'), 'extraLarge'),
        ]));
    final rev1Cover2 = await saveLocalAsset(
        rev1Id,
        'pending',
        'cand2',
        _firstNonEmpty([
          sAt(at(aniListExtra[154587], 'coverImage'), 'large'),
          sAt(at(noragamiAL, 'coverImage'), 'large'),
        ]));
    final rev1Candidates = [
      {
        'externalId': '9253',
        'externalSource': 'anilist',
        'title': 'Steins;Gate',
        'originalTitle': 'シュタインズ・ゲート',
        'romajiTitle': 'Steins;Gate',
        'coverUrl': rev1Cover,
        'description':
            'Самопровозглашённый безумный учёный Ринтаро Окабэ случайно изобретает способ отправлять сообщения в прошлое.',
        'releaseYear': 2011,
        'type': 'anime',
        'studio': 'White Fox',
        'totalCount': 24,
        'rating': 9.1,
        'ratingVotes': 380000,
        'genres': ['sci_fi', 'thriller', 'psychological'],
      },
      {
        'externalId': '21127',
        'externalSource': 'shikimori',
        'title': 'Врата Штейна 0 (Steins;Gate 0)',
        'originalTitle': 'シュタインズ・ゲート ゼロ',
        'romajiTitle': 'Steins;Gate 0',
        'coverUrl': _firstNonEmpty([rev1Cover2, rev1Cover]),
        'description': 'Альтернативная мировая линия, в которой Окабэ не смог спасти Курису.',
        'releaseYear': 2018,
        'type': 'anime',
        'studio': 'White Fox',
        'totalCount': 23,
        'rating': 8.5,
        'ratingVotes': 190000,
        'genres': ['sci_fi', 'thriller'],
      },
    ];

    final rev2Id = upperUuid();
    final rev2Cover = await saveLocalAsset(
        rev2Id,
        'pending',
        'cand1',
        _firstNonEmpty([
          sAt(at(tokyoGhoulAL, 'coverImage'), 'extraLarge'),
          sAt(at(aniListExtra[30002], 'coverImage'), 'large'),
        ]));
    final rev2Candidates = [
      {
        'externalId': '85611',
        'externalSource': 'anilist',
        'title': 'Токийский гуль (Tokyo Ghoul)',
        'originalTitle': '東京喰種トーキョーグール',
        'romajiTitle': 'Tokyo Ghoul',
        'coverUrl': rev2Cover,
        'description': 'Студент Кэн Канэки после несчастного случая становится наполовину гулем.',
        'releaseYear': 2014,
        'type': 'manga',
        'author': 'Sui Ishida',
        'chapters': 144,
        'volumes': 14,
        'totalCount': 144,
        'mangaFormat': 'manga',
        'countryOfOrigin': 'JP',
        'rating': 8.5,
        'ratingVotes': 155000,
        'genres': ['action', 'horror', 'supernatural'],
      },
      {
        'externalId': '85612',
        'externalSource': 'mangadex',
        'title': 'Токийский гуль:re (Tokyo Ghoul:re)',
        'originalTitle': '東京喰種:re',
        'romajiTitle': 'Tokyo Ghoul:re',
        'coverUrl': rev2Cover,
        'description': 'Продолжение истории спустя два года после событий оригинала.',
        'releaseYear': 2014,
        'type': 'manga',
        'author': 'Sui Ishida',
        'chapters': 179,
        'volumes': 16,
        'totalCount': 179,
        'mangaFormat': 'manga',
        'countryOfOrigin': 'JP',
        'rating': 8.3,
        'ratingVotes': 120000,
        'genres': ['action', 'drama', 'horror'],
      },
    ];

    final rev3Id = upperUuid();
    final dupConflict = {
      'conflictType': 'ExternalId',
      'existingMediaId': noragamiIdUpper,
      'existingTitle': 'Бездомный бог',
      'incomingSource': 'Shikimori',
      'incomingExternalId': '20507',
      'incomingTitle': 'Noragami (Импорт из списка)',
    };

    Future<void> insertReview(
        String id,
        String title,
        int status,
        String createdAt,
        String updatedAt,
        String mediaType,
        Object? tvShowIsAnime,
        Object? tvShowRomajiTitle,
        Object? mangaRomajiTitle,
        Object? mangaAuthor,
        Object? releaseYear,
        String importSource,
        String pendingMatchesJson,
        Object? totalChapters,
        Object? currentChapter,
        String? coverUrl) async {
      db.exec('INSERT INTO MediaItems ('
          'Id, Title, Status, SyncStatus, CreatedAt, UpdatedAt, AutoRefreshIntervalDays, '
          'IsCustomEdited, MediaType, TvShow_IsAnime, TvShow_RomajiTitle, Manga_RomajiTitle, '
          'Manga_Author, ReleaseYear, ImportSource, PendingMatchesJson, TotalChapters, '
          'CurrentChapter, CoverUrl) VALUES ('
          '${sqlLit(id)}, ${sqlLit(title)}, $status, 3, ${sqlLit(createdAt)}, ${sqlLit(updatedAt)}, '
          '7, 0, ${sqlLit(mediaType)}, ${sqlLit(tvShowIsAnime)}, ${sqlLit(tvShowRomajiTitle)}, '
          '${sqlLit(mangaRomajiTitle)}, ${sqlLit(mangaAuthor)}, ${sqlLit(releaseYear)}, '
          '${sqlLit(importSource)}, ${sqlLit(pendingMatchesJson)}, ${sqlLit(totalChapters)}, '
          '${sqlLit(currentChapter)}, ${sqlLit(coverUrl)})');
    }

    await insertReview(
        rev1Id,
        'Врата Штейна',
        0,
        toSqliteDate(addDays(now, -1)),
        toSqliteDate(now),
        'TvShow',
        1,
        'Steins;Gate',
        null,
        null,
        2011,
        'Shikimori',
        jsonEncode(rev1Candidates),
        null,
        null,
        rev1Cover);

    await insertReview(
        rev2Id,
        'Токийский гуль',
        1,
        toSqliteDate(addDays(now, -1)),
        toSqliteDate(now),
        'Manga',
        null,
        null,
        'Tokyo Ghoul',
        'Sui Ishida',
        2014,
        'MangaLib',
        jsonEncode(rev2Candidates),
        144,
        36,
        rev2Cover);

    await insertReview(
        rev3Id,
        'Noragami (Импорт из списка)',
        1,
        toSqliteDate(now),
        toSqliteDate(now),
        'TvShow',
        1,
        'Noragami',
        null,
        null,
        2014,
        'Shikimori',
        jsonEncode(dupConflict),
        null,
        null,
        _nonEmpty(franchiseCover));

    stdout.writeln('  ✓ Seeded 3 NeedsReview entries (2 ambiguous + 1 duplicate conflict)');

    if (targetCount != null) {
      _seedBulkItems(db, now, targetCount!);
    }

    db.close();
    stdout.writeln('✅ Dev-DB successfully created at: $dbPath');
  } finally {
    await stopServer(srv);
  }
}

void _seedBulkItems(SqliteDb db, DateTime now, int targetTotal) {
  final countRows = db.query('SELECT COUNT(*) AS cnt FROM MediaItems');
  final currentCount = (countRows.first['cnt'] as num?)?.toInt() ?? 0;
  final toAdd = targetTotal - currentCount;
  if (toAdd <= 0) {
    stdout.writeln('  ✓ Already has $currentCount items (target: $targetTotal)');
    return;
  }

  final coverRows = db.query(
      'SELECT MediaType, TvShow_IsAnime, Movie_IsAnime, CoverUrl FROM MediaItems WHERE CoverUrl IS NOT NULL');
  final coversByBucket = <String, List<String>>{};
  for (final r in coverRows) {
    final cover = _nonEmpty(r['CoverUrl']?.toString());
    if (cover == null) continue;
    final mt = r['MediaType']?.toString() ?? '';
    final bucket = switch (mt) {
      'TvShow' => r['TvShow_IsAnime'] == 1 ? 'anime' : 'tvshow',
      'Movie' => r['Movie_IsAnime'] == 1 ? 'anime_movie' : 'movie',
      'Manga' => 'manga',
      'Game' => 'game',
      'Book' => 'book',
      _ => 'other',
    };
    coversByBucket.putIfAbsent(bucket, () => <String>[]).add(cover);
  }

  const animeTitles = [
    'Евангелион', 'Ковбой Бибоп', 'Атака титанов', 'Самурай Чамплу',
    'Вайолет Эвергарден', 'Созданный в Бездне', 'Тетрадь смерти', 'Код Гиас',
    'Монстр', 'Психопаспорт', 'Паразит', 'Хантер х Хантер', 'Моб Психо 100',
    'Ванпанчмен', 'Семья шпиона', 'Блич', 'Наруто', 'Магическая битва',
    'Дороро', 'Сага о Винланде', 'Одинокий рокер', 'Реинкарнация безработного',
    'Восхождение в тени', 'Повелитель тайн', 'Эрго Прокси', 'Гуррен-Лаганн',
    'Киберпанк: Бегущие по краю', 'Триган', 'Странники', 'Кайдзю №8',
  ];
  const tvTitles = [
    'Лучше звоните Солу', 'Настоящий детектив', 'Тьма', 'Мистер Робот',
    'Клан Сопрано', 'Прослушка', 'Чернобыль', 'Острые козырьки',
    'Шерлок', 'Фарго', 'Андор', 'Мандалорец', 'Аркейн', 'Фоллаут',
    'Наследники', 'Медведь', 'Укрытие', 'Задача трёх тел (сериал)',
    'Очень странные дела', 'Ведьмак', 'Пацаны', 'Офис', 'Светлячок',
    'Гравити Фолз', 'Твин Пикс', 'Доктор Хаус', 'Сёгун', 'Пингвин',
  ];
  const animeMovieTitles = [
    'Унесённые призраками', 'Принцесса Мононоке', 'Ходячий замок', 'Форма голоса',
    'Судзумэ', 'Дитя погоды', 'Идеальная грусть', 'Актриса тысячелетия',
    'Акира', 'Призрак в доспехах', 'Волчьи дети', 'Летние войны',
    'Красавица и дракон', 'Мальчик и птица', 'Укрась прощальное утро',
    'Ван-Пис: Красный', 'Клинок: Поезд Бесконечный', 'Магическая битва 0',
  ];
  const movieTitles = [
    'Дюна: Часть вторая', 'Оппенгеймер', 'Бегущий по лезвию 2049', 'Прибытие',
    'Побег из Шоушенка', 'Тёмный рыцарь', 'Бойцовский клуб', 'Криминальное чтиво',
    'Матрица', 'Властелин колец: Братство кольца', 'Одержимость', 'Паразиты',
    'Всё везде и сразу', 'Престиж', 'Отступники', 'Зелёная миля',
    'Старикам тут не место', 'Нефть', 'Сияние', 'Довод', 'Гладиатор',
    'Безумный Макс: Дорога ярости', 'Социальная сеть', 'Зодиак',
  ];
  const mangaTitles = [
    'Бродяга', 'Сага о Винланде (Манга)', 'Спокойной ночи, Пунпун', 'Монстр (Манга)',
    'Дандадан', 'Кайдзю №8 (Манга)', 'Ателье колдовских колпаков', 'Золотое божество',
    'Монолог фармацевта', 'Стальной алхимик (Манга)', 'Ван-Пис', 'Блич (Манга)',
    'Голубая шкатулка', 'Дневник будущего', 'Страна самоцветов', 'Блю Лок',
    'Поднятие уровня в одиночку', 'Башня Бога', 'Адский рай', 'Дорохедоро',
  ];
  const gameTitles = [
    'Elden Ring', 'The Witcher 3: Wild Hunt', 'Red Dead Redemption 2', 'Hades',
    'Disco Elysium', 'NieR:Automata', 'Persona 5 Royal', 'Sekiro: Shadows Die Twice',
    'Bloodborne', 'Dark Souls III', 'Divinity: Original Sin 2', 'Outer Wilds',
    'Celeste', 'Slay the Spire', 'Metaphor: ReFantazio', 'Alan Wake 2',
    'Control', 'Mass Effect: Legendary Edition', 'BioShock Infinite', 'Portal 2',
    'Half-Life 2', 'Ori and the Will of the Wisps', 'Signalis', 'Silent Hill 2',
  ];
  const bookTitles = [
    'Война и мир', 'Мастер и Маргарита', 'Братья Карамазовы', 'Граф Монте-Кристо',
    '451 градус по Фаренгейту', 'О дивный новый мир', 'Ведьмак: Последнее желание',
    'Имя ветра', 'Путь королей', 'Мессия Дюны', 'Гиперион', 'Солярис',
    'Пикник на обочине', 'Понедельник начинается в субботу', 'Цветы для Элджернона',
    'Сто лет одиночества', 'Портрет Дориана Грея', 'Маленький принц',
    'Марсианин', 'Проект «Аве Мария»', 'Основание', 'Нейромант',
  ];

  const genresPool = [
    'action, adventure',
    'drama, mystery',
    'fantasy, adventure',
    'sci_fi, thriller',
    'comedy, slice_of_life',
    'romance, drama',
    'horror, thriller',
    'historical, drama',
  ];
  const studiosPool = [
    'Kyoto Animation', 'Madhouse', 'MAPPA', 'Ufotable', 'Wit Studio',
    'A24', 'HBO', 'Warner Bros.', 'FromSoftware', 'Larian Studios',
    'АСТ', 'Эксмо', 'Shueisha', 'Kodansha',
  ];
  const creatorsPool = [
    'Хаяо Миядзаки', 'Макото Синкай', 'Дени Вильнёв', 'Кристофер Нолан',
    'Хидетака Миядзаки', 'Наоки Урасава', 'Такэхико Иноуэ', 'Лю Цысинь',
    'Брэндон Сандерсон', 'Винс Гиллиган',
  ];
  const platformsPool = ['PC (Steam)', 'PS5', 'Nintendo Switch', 'Xbox Series X'];

  final rng = Random(42);
  db.exec('BEGIN TRANSACTION');
  try {
    for (var i = 0; i < toAdd; i++) {
      final bucketIdx = i % 7;
      final List<String> pool;
      final String mediaType;
      int? tvIsAnime;
      int? movieIsAnime;
      String bucketKey;

      switch (bucketIdx) {
        case 0:
          pool = animeTitles;
          mediaType = 'TvShow';
          tvIsAnime = 1;
          bucketKey = 'anime';
          break;
        case 1:
          pool = tvTitles;
          mediaType = 'TvShow';
          tvIsAnime = 0;
          bucketKey = 'tvshow';
          break;
        case 2:
          pool = animeMovieTitles;
          mediaType = 'Movie';
          movieIsAnime = 1;
          bucketKey = 'anime_movie';
          break;
        case 3:
          pool = movieTitles;
          mediaType = 'Movie';
          movieIsAnime = 0;
          bucketKey = 'movie';
          break;
        case 4:
          pool = mangaTitles;
          mediaType = 'Manga';
          bucketKey = 'manga';
          break;
        case 5:
          pool = gameTitles;
          mediaType = 'Game';
          bucketKey = 'game';
          break;
        default:
          pool = bookTitles;
          mediaType = 'Book';
          bucketKey = 'book';
          break;
      }

      final cycle = i ~/ (7 * pool.length);
      final baseTitle = pool[(i ~/ 7) % pool.length];
      final title = cycle == 0 ? baseTitle : '$baseTitle · Часть ${cycle + 1}';

      // Status distribution: ~25% Planned, ~25% Active, ~35% Completed, ~7% Dropped, ~8% OnHold
      final statusRoll = i % 20;
      final int status = statusRoll < 5
          ? 0
          : statusRoll < 10
              ? 1
              : statusRoll < 17
                  ? 2
                  : statusRoll < 18
                      ? 3
                      : 4;

      final int? score = status == 0 ? null : (6 + (i % 5));
      final extRating = double.parse((6.8 + ((i * 7) % 26) / 10.0).toStringAsFixed(1));
      final releaseYear = 1995 + (i % 32);
      final daysOld = 1 + (i * 3) % 520;
      final createdAt = addDays(now, -daysOld);
      final updatedAt = addDays(now, -(daysOld ~/ 3));
      final startedAt = status == 0 ? null : toSqliteDate(addDays(createdAt, 1));
      final finishedAt = status == 2 ? toSqliteDate(updatedAt) : null;
      final lastActivityAt = status == 0 ? null : toSqliteDate(updatedAt);

      final coverList = coversByBucket[bucketKey];
      final coverUrl = (coverList != null && coverList.isNotEmpty)
          ? coverList[i % coverList.length]
          : null;

      final id = upperUuid();
      final genres = genresPool[i % genresPool.length];
      final studio = studiosPool[i % studiosPool.length];
      final creator = creatorsPool[i % creatorsPool.length];
      final desc = 'Демонстрационная запись #$i ($title, $releaseYear) для проверки каталога, фильтров и производительности.';

      int? totalPages;
      int? currentPage;
      int? totalChapters;
      int? currentChapter;
      int? totalVolumes;
      int? currentVolume;
      int? durationMinutes;
      String? director;
      String? author;
      String? mangaAuthor;
      String? mangaFormat;
      String? bookFormat;
      String? platform;
      int? hoursPlayed;
      String? tvStudio;
      int? tvEpDuration;
      String? movieStudio;

      if (mediaType == 'Book') {
        totalPages = 240 + (i % 7) * 80;
        currentPage = status == 2
            ? totalPages
            : (status == 0 ? 0 : (totalPages * (20 + (i % 65)) ~/ 100));
        author = creator;
        bookFormat = 'book';
      } else if (mediaType == 'Manga') {
        totalChapters = 60 + (i % 10) * 25;
        currentChapter = status == 2
            ? totalChapters
            : (status == 0 ? 0 : (totalChapters * (15 + (i % 70)) ~/ 100));
        totalVolumes = (totalChapters / 10).ceil();
        currentVolume = (currentChapter / 10).ceil();
        mangaAuthor = creator;
        mangaFormat = 'manga';
      } else if (mediaType == 'Movie') {
        durationMinutes = 95 + (i % 8) * 10;
        director = creator;
        movieStudio = studio;
      } else if (mediaType == 'Game') {
        platform = platformsPool[i % platformsPool.length];
        hoursPlayed = status == 0 ? 0 : (8 + (i % 120));
      } else if (mediaType == 'TvShow') {
        tvStudio = studio;
        tvEpDuration = tvIsAnime == 1 ? 24 : 48;
      }

      db.exec('''
        INSERT INTO MediaItems (
          Id, Title, Status, Score, StartedAt, FinishedAt, LastActivityAt,
          Description, CoverUrl, SyncStatus, CreatedAt, UpdatedAt,
          ExternalRating, AutoRefreshIntervalDays, ReleaseYear,
          Genres, IsCustomEdited, MediaType,
          Author, CurrentPage, TotalPages, Book_Format,
          CurrentChapter, TotalChapters, Manga_Author, Manga_Format, CurrentVolume, Manga_TotalVolumes,
          DurationMinutes, Director, Movie_IsAnime, Movie_Studio,
          TvShow_IsAnime, TvShow_Studio, TvShow_EpisodeDurationMinutes,
          Platform, HoursPlayed, Studio
        ) VALUES (
          ${sqlLit(id)}, ${sqlLit(title)}, $status, ${sqlLit(score)}, ${sqlLit(startedAt)}, ${sqlLit(finishedAt)}, ${sqlLit(lastActivityAt)},
          ${sqlLit(desc)}, ${sqlLit(coverUrl)}, 0, ${sqlLit(toSqliteDate(createdAt))}, ${sqlLit(toSqliteDate(updatedAt))},
          $extRating, 7, $releaseYear,
          ${sqlLit(genres)}, 0, ${sqlLit(mediaType)},
          ${sqlLit(author)}, ${sqlLit(currentPage)}, ${sqlLit(totalPages)}, ${sqlLit(bookFormat)},
          ${sqlLit(currentChapter)}, ${sqlLit(totalChapters)}, ${sqlLit(mangaAuthor)}, ${sqlLit(mangaFormat)}, ${sqlLit(currentVolume)}, ${sqlLit(totalVolumes)},
          ${sqlLit(durationMinutes)}, ${sqlLit(director)}, ${sqlLit(movieIsAnime)}, ${sqlLit(movieStudio)},
          ${sqlLit(tvIsAnime)}, ${sqlLit(tvStudio)}, ${sqlLit(tvEpDuration)},
          ${sqlLit(platform)}, ${sqlLit(hoursPlayed)}, ${sqlLit(studio)}
        )
      ''');

      if (mediaType == 'TvShow') {
        final seasonCount = 1 + (i % 2);
        for (var s = 1; s <= seasonCount; s++) {
          final totalEps = tvIsAnime == 1 ? (12 + (s % 2) * 12) : (8 + (i % 5) * 2);
          final curEp = status == 2
              ? totalEps
              : (status == 0 ? 0 : (1 + rng.nextInt(totalEps)));
          final sStatus = curEp >= totalEps ? 2 : (curEp > 0 ? 1 : 0);
          db.exec('''
            INSERT INTO TvSeasons (Id, SeasonNumber, Title, CurrentEpisode, TotalEpisodes, Status, TvShowId)
            VALUES (${sqlLit(upperUuid())}, $s, ${sqlLit('Сезон $s')}, $curEp, $totalEps, $sStatus, ${sqlLit(id)})
          ''');
        }
      }

      if (i % 3 == 0) {
        final evType = status == 2 ? 1 : 0;
        final oldVal = evType == 1 ? '1' : null;
        final newVal = evType == 1 ? '2' : title;
        db.exec(
            'INSERT INTO Events (Id, MediaId, Type, OldValue, NewValue, CreatedAt) VALUES ('
            '${sqlLit(upperUuid())}, ${sqlLit(id)}, $evType, ${sqlLit(oldVal)}, ${sqlLit(newVal)}, '
            '${sqlLit(toSqliteDate(updatedAt))})');
      }
    }
    db.exec('COMMIT');
  } catch (_) {
    db.exec('ROLLBACK');
    rethrow;
  }

  stdout.writeln('  ✓ Bulk-seeded $toAdd additional media items (total: $targetTotal)');
}

Future<void> main(List<String> args) async {
  stdout.encoding = utf8;
  stderr.encoding = utf8;
  root = _detectRoot();
  final parsed = parseArgs(args);
  if (parsed.help) {
    printHelp();
    await stdout.flush();
    exit(0);
  }
  dataDir = parsed.dataDir;
  port = parsed.port;
  keep = parsed.keep;
  targetCount = parsed.count;
  baseUrl = 'http://127.0.0.1:$port';
  dbPath = pJoin([dataDir, 'tracker.db']);
  mediaDir = pJoin([dataDir, 'data', 'media']);

  try {
    await runSeeding();
  } catch (err) {
    stderr.writeln('❌ Seeding failed: $err');
    await stderr.flush();
    exit(1);
  }
}
