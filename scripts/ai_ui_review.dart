// scripts/ai_ui_review.dart
//
// AI design review of the Flutter UI: captures screenshots through the Flutter
// screenshot runner (replacing Playwright + sharp), optionally downscales them
// with a pure-Dart PNG codec, and asks Gemini via the plain REST API
// (replacing @google/genai). Writes reports/ai-ui-review.json and regenerates
// the audit report.
//
// Requires GEMINI_API_KEY in the environment or in .env at the repo root.
//
// Usage: dart run scripts/ai_ui_review.dart <synthetic-screenshots-dir>

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

final String _rootDir = Directory(
  '${File(Platform.script.toFilePath()).parent.path}/..',
).absolute.path;
final String _reportsDir = '$_rootDir/reports';
final String _skillFile = '$_rootDir/SKILL.md';

final Map<String, String> _dotenv = {};
final HttpClient _http = HttpClient()
  ..connectionTimeout = const Duration(seconds: 30);

String? envGet(String name) => Platform.environment[name] ?? _dotenv[name];

Future<void> _loadDotenv() async {
  for (final envPath in ['$_rootDir/.env', '${Directory.current.path}/.env']) {
    final f = File(envPath);
    if (f.existsSync()) {
      for (final rawLine
          in f.readAsStringSync(encoding: utf8).split(RegExp(r'\r?\n'))) {
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        final eq = line.indexOf('=');
        if (eq <= 0) continue;
        final key = line.substring(0, eq).trim();
        var value = line.substring(eq + 1).trim();
        if (value.length >= 2 &&
            ((value.startsWith('"') && value.endsWith('"')) ||
                (value.startsWith("'") && value.endsWith("'")))) {
          value = value.substring(1, value.length - 1);
        }
        _dotenv[key] = value;
      }
      break;
    }
  }
}

// ---------------------------------------------------------------------------
// Pure-Dart PNG codec (decode 8-bit RGB/RGBA non-interlaced, downscale, encode)
// ---------------------------------------------------------------------------

final ZLibDecoder _zlibDecoder = ZLibDecoder();
final ZLibEncoder _zlibEncoder = ZLibEncoder();

int _crc32(List<int> bytes, [int crc = 0]) {
  crc ^= 0xFFFFFFFF;
  for (final b in bytes) {
    crc ^= b;
    for (var i = 0; i < 8; i++) {
      crc = (crc >> 1) ^ (0xEDB88320 & -(crc & 1));
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint8List decodePngRgba(List<int> bytes) {
  final signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (bytes.length < 8) {
    throw const FormatException('Not a PNG file (too small)');
  }
  for (var i = 0; i < 8; i++) {
    if (bytes[i] != signature[i]) {
      throw const FormatException('Not a PNG file (bad signature)');
    }
  }

  var offset = 8;
  int width = 0, height = 0, colorType = 0, bitDepth = 0, interlace = 0;
  final idat = BytesBuilder();

  while (offset + 8 <= bytes.length) {
    final bd = ByteData.sublistView(
      Uint8List.fromList(bytes.sublist(offset, offset + 8)),
    );
    final length = bd.getUint32(0);
    final type = latin1.decode(bytes.sublist(offset + 4, offset + 8));
    final dataStart = offset + 8;
    final dataEnd = dataStart + length;
    if (dataEnd + 4 > bytes.length) break;

    switch (type) {
      case 'IHDR':
        final ihdr = ByteData.sublistView(
          Uint8List.fromList(bytes.sublist(dataStart, dataEnd)),
        );
        width = ihdr.getUint32(0);
        height = ihdr.getUint32(4);
        bitDepth = ihdr.getUint8(8);
        colorType = ihdr.getUint8(9);
        interlace = ihdr.getUint8(12);
        break;
      case 'IDAT':
        idat.add(bytes.sublist(dataStart, dataEnd));
        break;
      case 'IEND':
        offset = bytes.length; // stop parsing
        break;
    }
    offset = dataEnd + 4; // skip CRC
  }

  if (width == 0 || height == 0) {
    throw const FormatException('PNG has no IHDR');
  }
  if (bitDepth != 8 || (colorType != 2 && colorType != 6) || interlace != 0) {
    throw FormatException(
      'Unsupported PNG: bitDepth=$bitDepth colorType=$colorType interlace=$interlace '
      '(only 8-bit RGB/RGBA non-interlaced is supported)',
    );
  }

  final channels = colorType == 6 ? 4 : 3;
  final raw = _zlibDecoder.convert(idat.takeBytes());
  final stride = width * channels;
  final bpp = channels;

  final pixels = Uint8List(width * height * 4);
  final prevRow = Uint8List(stride);
  final curRow = Uint8List(stride);

  int paethPredictor(int a, int b, int c) {
    final p = a + b - c;
    final pa = (p - a).abs(), pb = (p - b).abs(), pc = (p - c).abs();
    if (pa <= pb && pa <= pc) return a;
    if (pb <= pc) return b;
    return c;
  }

  var pos = 0;
  for (var y = 0; y < height; y++) {
    if (pos >= raw.length) throw const FormatException('PNG IDAT truncated');
    final filter = raw[pos++];
    for (var x = 0; x < stride; x++) {
      final rawByte = pos + x < raw.length ? raw[pos + x] : 0;
      final a = x >= bpp ? curRow[x - bpp] : 0;
      final b = prevRow[x];
      final c = x >= bpp ? prevRow[x - bpp] : 0;
      int pred;
      switch (filter) {
        case 0:
          pred = 0;
          break;
        case 1:
          pred = a;
          break;
        case 2:
          pred = b;
          break;
        case 3:
          pred = (a + b) >> 1;
          break;
        case 4:
          pred = paethPredictor(a, b, c);
          break;
        default:
          throw FormatException('Unknown PNG filter $filter');
      }
      curRow[x] = (rawByte + pred) & 0xFF;
    }
    pos += stride;

    final rowOut = y * width * 4;
    for (var x = 0; x < width; x++) {
      pixels[rowOut + x * 4] = curRow[x * channels];
      pixels[rowOut + x * 4 + 1] = curRow[x * channels + 1];
      pixels[rowOut + x * 4 + 2] = curRow[x * channels + 2];
      pixels[rowOut + x * 4 + 3] = channels == 4
          ? curRow[x * channels + 3]
          : 255;
    }
    prevRow.setAll(0, curRow);
  }

  return pixels;
}

/// Box-average downscale to [targetWidth] (never enlarges).
Uint8List downscaleRgba(
  Uint8List pixels,
  int width,
  int height,
  int targetWidth,
) {
  if (targetWidth >= width) {
    return pixels;
  }
  final scale = width / targetWidth;
  final targetHeight = math.max(1, (height / scale).round());
  final out = Uint8List(targetWidth * targetHeight * 4);

  for (var ty = 0; ty < targetHeight; ty++) {
    final y0 = (ty * scale).floor();
    final y1 = math.min(height, math.max(y0 + 1, ((ty + 1) * scale).ceil()));
    for (var tx = 0; tx < targetWidth; tx++) {
      final x0 = (tx * scale).floor();
      final x1 = math.min(width, math.max(x0 + 1, ((tx + 1) * scale).ceil()));
      var r = 0, g = 0, b = 0, a = 0, n = 0;
      for (var y = y0; y < y1; y++) {
        var idx = (y * width + x0) * 4;
        for (var x = x0; x < x1; x++) {
          r += pixels[idx];
          g += pixels[idx + 1];
          b += pixels[idx + 2];
          a += pixels[idx + 3];
          idx += 4;
          n++;
        }
      }
      final o = (ty * targetWidth + tx) * 4;
      out[o] = r ~/ n;
      out[o + 1] = g ~/ n;
      out[o + 2] = b ~/ n;
      out[o + 3] = a ~/ n;
    }
  }
  return out;
}

void _pngChunk(BytesBuilder out, String type, List<int> data) {
  final header = ByteData(8)..setUint32(0, data.length);
  header.buffer.asUint8List().setRange(4, 8, latin1.encode(type));
  out.add(header.buffer.asUint8List());
  out.add(data);
  final crcInput = BytesBuilder()
    ..add(latin1.encode(type))
    ..add(data);
  final crc = ByteData(4)..setUint32(0, _crc32(crcInput.takeBytes()));
  out.add(crc.buffer.asUint8List());
}

Uint8List encodePngRgba(Uint8List pixels, int width, int height) {
  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6) // color type RGBA
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);

  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.add([0]); // filter: None
    raw.add(pixels.sublist(y * width * 4, (y + 1) * width * 4));
  }
  final compressed = _zlibEncoder.convert(raw.takeBytes());

  final out = BytesBuilder()
    ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _pngChunk(out, 'IHDR', ihdr.buffer.asUint8List());
  _pngChunk(out, 'IDAT', compressed);
  _pngChunk(out, 'IEND', const <int>[]);
  return out.takeBytes();
}

// ---------------------------------------------------------------------------
// Backend + screenshot capture
// ---------------------------------------------------------------------------

void _configureProxy() {
  final proxyUrl =
      envGet('HTTPS_PROXY') ??
      envGet('https_proxy') ??
      envGet('HTTP_PROXY') ??
      envGet('http_proxy') ??
      envGet('ALL_PROXY') ??
      envGet('all_proxy');
  if (proxyUrl != null && proxyUrl.isNotEmpty) {
    stdout.writeln('🌐 [AI-Review] Прокси из окружения: $proxyUrl');
    _http.findProxy = (uri) => 'PROXY ${Uri.parse(proxyUrl).authority}';
  } else {
    _http.findProxy = HttpClient.findProxyFromEnvironment;
  }
}

Future<Map<String, dynamic>?> _getJson(String url, String apiKey) async {
  final req = await _http.getUrl(Uri.parse(url));
  req.headers.set('x-goog-api-key', apiKey);
  final res = await req.close();
  final body = await utf8.decodeStream(res);
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw StateError('GET $url -> ${res.statusCode}: ${_clip(body)}');
  }
  return jsonDecode(body) as Map<String, dynamic>;
}

Future<Map<String, dynamic>> _postJson(
  String url,
  String apiKey,
  Map<String, dynamic> payload,
) async {
  final req = await _http.postUrl(Uri.parse(url));
  req.headers.set('x-goog-api-key', apiKey);
  req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
  req.add(utf8.encode(jsonEncode(payload)));
  final res = await req.close();
  final body = await utf8.decodeStream(res);
  final data = jsonDecode(body);
  if (res.statusCode < 200 || res.statusCode >= 300) {
    final err = data is Map<String, dynamic> ? (data['error'] ?? data) : data;
    throw StateError('Google API вернул ${res.statusCode}: ${jsonEncode(err)}');
  }
  return data as Map<String, dynamic>;
}

String _clip(String s, [int max = 300]) =>
    s.length <= max ? s : '${s.substring(0, max)}…';

// ---------------------------------------------------------------------------
// Main flow
// ---------------------------------------------------------------------------

Future<void> main(List<String> args) async {
  if (args.length != 1 || args.single.startsWith('-')) {
    stderr.writeln(
      'Usage: dart run scripts/ai_ui_review.dart <synthetic-screenshots-dir>',
    );
    exit(2);
  }
  final screenshotsDir = Directory(args.single).resolveSymbolicLinksSync();
  if (screenshotsDir
      .split(RegExp(r'[/\\]'))
      .any((part) => part.toLowerCase() == 'databases')) {
    throw ArgumentError('Use a directory of synthetic screenshots');
  }
  await _loadDotenv();
  final apiKey = envGet('GEMINI_API_KEY');
  if (apiKey == null || apiKey.isEmpty) {
    stderr.writeln('GEMINI_API_KEY is required for this optional review');
    exit(2);
  }
  _configureProxy();

  final files =
      Directory(screenshotsDir)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.png'))
          .map((f) => f.path.split(RegExp(r'[/\\]')).last)
          .toList()
        ..sort();
  if (files.isEmpty) {
    stderr.writeln('❌ [AI-Review] Нет скриншотов для анализа.');
    exit(1);
  }

  final skillRules = File(_skillFile).existsSync()
      ? File(_skillFile).readAsStringSync(encoding: utf8)
      : '';
  final promptText =
      '''Ты — ведущий UI/UX дизайнер и арт-директор. Проведи строгое дизайн-ревью приложения Tsundoku по предоставленным скриншотам и правилам дизайн-системы из приложенного SKILL.md.
  Правила дизайна:
  ${_clip(skillRules, 20000)}

  Проанализируй: 1) Визуальную иерархию и акценты; 2) Баланс отступов и плотность информации; 3) Читаемость и типографику в темной теме; 4) Мобильную адаптивность; 5) Дай 3-5 конкретных практических советов по улучшению внешнего вида (какой элемент изменить и как).''';

  final parts = <Map<String, dynamic>>[
    {'text': promptText},
  ];

  stdout.writeln('🗜️ [AI-Review] Сжатие скриншотов для отправки в Gemini...');
  // Cap the number of images so the inline request stays within API limits.
  const maxImages = 12;
  final selected = files.length > maxImages
      ? files.sublist(0, maxImages)
      : files;
  for (final file in selected) {
    try {
      final bytes = File('$screenshotsDir/$file').readAsBytesSync();
      final png = decodePngRgba(bytes);
      final dims = pngDimensions(bytes);
      final scaled = downscaleRgba(png, dims.$1, dims.$2, 1280);
      final outW = dims.$1 > 1280 ? 1280 : dims.$1;
      final outH = scaled.length ~/ (outW * 4);
      final encoded = encodePngRgba(scaled, outW, outH);
      parts.add({
        'inlineData': {'mimeType': 'image/png', 'data': base64Encode(encoded)},
      });
      stdout.writeln(
        '   📦 $file: ${dims.$1}x${dims.$2} -> ${outW}x${outH} (${(encoded.length / 1024).toStringAsFixed(0)} KB)',
      );
    } catch (err) {
      stdout.writeln('   ⚠️ $file: пропуск (${_clip('$err', 120)})');
    }
  }
  stdout.writeln(
    '📦 [AI-Review] Подготовлено ${selected.length} оптимизированных изображений.',
  );

  // Выбор модели
  var activeModel = 'models/gemini-2.0-flash';
  try {
    final listData = await _getJson(
      'https://generativelanguage.googleapis.com/v1beta/models',
      apiKey,
    );
    final models = (listData?['models'] as List<dynamic>?) ?? const <dynamic>[];
    final available = models
        .whereType<Map<String, dynamic>>()
        .where(
          (m) =>
              ((m['supportedGenerationMethods'] as List<dynamic>?) ??
                      const <dynamic>[])
                  .contains('generateContent'),
        )
        .toList();
    Map<String, dynamic>? preferred;
    for (final m in available) {
      if ((m['name'] as String? ?? '').contains('gemini-2.0-flash')) {
        preferred = m;
        break;
      }
    }
    preferred ??= available.firstWhere(
      (m) =>
          (m['name'] as String? ?? '').contains('flash') &&
          !(m['name'] as String? ?? '').contains('1.5'),
      orElse: () =>
          available.isNotEmpty ? available.first : <String, dynamic>{},
    );
    if (preferred.isNotEmpty) activeModel = preferred['name'] as String;
  } catch (err) {
    stdout.writeln('⚠️ [AI-Review] Пропуск списка моделей: $err');
  }

  stdout.writeln('🤖 [AI-Review] Отправка скриншотов в $activeModel...');
  final modelPath = activeModel.startsWith('models/')
      ? activeModel
      : 'models/$activeModel';
  final generateUrl =
      'https://generativelanguage.googleapis.com/v1beta/$modelPath:generateContent';

  String? reviewText;
  try {
    final data = await _postJson(generateUrl, apiKey, {
      'contents': [
        {'role': 'user', 'parts': parts},
      ],
    });
    final candidates =
        (data['candidates'] as List<dynamic>?) ?? const <dynamic>[];
    if (candidates.isNotEmpty) {
      final content = candidates.first['content'] as Map<String, dynamic>?;
      final contentParts =
          (content?['parts'] as List<dynamic>?) ?? const <dynamic>[];
      if (contentParts.isNotEmpty) {
        reviewText = contentParts.first['text'] as String?;
      }
    }
    if (reviewText != null) {
      stdout.writeln('✅ [AI-Review] Рецензия успешно получена от $modelPath!');
    }
  } catch (err) {
    stdout.writeln('⚠️ [AI-Review] Ошибка вызова Gemini: $err');
  }

  if (reviewText != null) {
    Directory(_reportsDir).createSync(recursive: true);
    File('$_reportsDir/ai-ui-review.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ')
          .convert({'review': reviewText, 'screenshots': files}),
      encoding: utf8,
    );
  } else {
    stderr.writeln('No review text returned');
    exitCode = 1;
  }
}

/// Minimal IHDR re-parse to get (width, height).
/// Layout from byte 8: length(4) | 'IHDR'(4) | width(4) | height(4) | ...
(int, int) pngDimensions(List<int> bytes) {
  final bd = ByteData.sublistView(Uint8List.fromList(bytes.sublist(8, 8 + 16)));
  return (bd.getUint32(8), bd.getUint32(12));
}
