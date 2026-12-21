import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// One optional observer per mounted, eligible detail. Never resolves an image.
/// The single waiting observer only requests a fresh frame, retaining no pixels.
final class DetailArtwork with WidgetsBindingObserver {
  DetailArtwork({
    required this.current,
    required this.rebuild,
    this.sample = readArtwork,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final bool Function() current;
  final VoidCallback rebuild;
  final Future<int?> Function(ui.Image, bool Function()) sample;
  static bool _busy = false;
  static DetailArtwork? _waiting;
  bool _disposed = false;
  bool _scheduled = false;
  bool _done = false;
  int _revision = 0;
  Color? _color;

  Color? get color => _color;
  bool get _eligible =>
      !_disposed &&
      current() &&
      (switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed => true,
        _ => false,
      });

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed || _done) return;
    if (state == AppLifecycleState.resumed) {
      if (current()) rebuild();
    } else {
      suspend();
    }
  }

  void suspend() {
    _revision++;
    _scheduled = false;
  }

  void dispose() {
    _disposed = true;
    if (identical(_waiting, this)) _waiting = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  /// Same-path replacement or a failed rendition invalidates its old color.
  void invalidate() {
    if (_disposed) return;
    _revision++;
    _scheduled = _done = false;
    if (_color == null) return;
    _color = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && current()) rebuild();
    });
  }

  void observe(Widget child, int? frame) {
    if (frame != 0 || _done || _scheduled || !_eligible) return;
    // Image currently wraps RawImage in Semantics. Fail closed if this changes.
    final raw = child is Semantics ? child.child : child;
    if (raw is! RawImage || raw.image == null) return;
    if (_busy) {
      _waiting = this;
      return;
    }
    _scheduled = true;
    final revision = _revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_revision != revision || !_eligible) return;
      _scheduled = false;
      if (_busy) {
        _waiting = this;
      } else {
        unawaited(_read(raw.image!, revision));
      }
    });
  }

  Future<void> _read(ui.Image frame, int revision) async {
    bool valid() => revision == _revision && _eligible;
    _busy = true;
    int? seed;
    try {
      seed = await sample(frame, valid);
    } catch (_) {
      // Disposed frame, unsupported renderer or unavailable worker. Keep the
      // palette, including on subsequent builds of the same cover.
    } finally {
      _busy = false;
      final next = _waiting;
      _waiting = null;
      if (valid()) {
        _done = true;
        if (seed != null) {
          _color = Color(seed);
          rebuild();
        }
      }
      if (next != null && !next._done && next._eligible) next.rebuild();
    }
  }
}

@visibleForTesting
Future<int?> readArtwork(ui.Image frame, bool Function() valid) async {
  final bytes = await _sample(frame.clone(), valid);
  if (bytes == null || !valid()) return null;
  return compute(artworkColor, bytes);
}

Future<Uint8List?> _sample(ui.Image image, bool Function() valid) async {
  ui.Picture? picture;
  ui.Image? small;
  try {
    final scale = math.min(1.0, 32 / math.max(image.width, image.height));
    final w = math.max(1, (image.width * scale).round());
    final h = math.max(1, (image.height * scale).round());
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.low,
    );
    picture = recorder.endRecording();
    small = await picture.toImage(w, h);
    if (!valid()) return null;
    final bytes = await small.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return bytes?.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    small?.dispose();
    picture?.dispose();
    image.dispose();
  }
}

class _HueBin {
  int count = 0;
  double weight = 0;
  double lightness = 0;
  double a = 0;
  double b = 0;
}

double _linear(int byte) {
  final v = byte / 255;
  return v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
}

/// Worker input is only a bounded, straight-alpha sRGB pixel buffer. Bins
/// follow OKLab hue, then capped chroma, then bin order for deterministic ties.
@visibleForTesting
int? artworkColor(Uint8List rgba) {
  if (rgba.length % 4 != 0 || rgba.length > 4096) return null;
  final bins = List.generate(24, (_) => _HueBin());
  var usable = 0;
  for (var i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 3] < 224) continue;
    final r = _linear(rgba[i]);
    final g = _linear(rgba[i + 1]);
    final b = _linear(rgba[i + 2]);
    final l = math.pow(
      .4122214708 * r + .5363325363 * g + .0514459929 * b,
      1 / 3,
    );
    final m = math.pow(
      .2119034982 * r + .6806995451 * g + .1073969566 * b,
      1 / 3,
    );
    final s = math.pow(
      .0883024619 * r + .2817188376 * g + .6299787005 * b,
      1 / 3,
    );
    final lightness = .2104542553 * l + .793617785 * m - .0040720468 * s;
    if (lightness < .18 || lightness > .90) continue;
    final axisA = 1.9779984951 * l - 2.428592205 * m + .4505937099 * s;
    final axisB = .0259040371 * l + .7827717662 * m - .808675766 * s;
    final chroma = math.sqrt(axisA * axisA + axisB * axisB);
    if (chroma < .035) continue;
    usable++;
    final index = (math.atan2(axisB, axisA) * 12 / math.pi).floor() % 24;
    final bin = bins[index];
    bin.count++;
    bin.weight += math.min(chroma, .16);
    bin.lightness += lightness;
    bin.a += axisA;
    bin.b += axisB;
  }
  final pixels = rgba.length ~/ 4;
  if (usable < 16 || usable < pixels * .10) return null;
  final best = bins.reduce(
    (prev, bin) =>
        bin.count > prev.count ||
            (bin.count == prev.count && bin.weight > prev.weight)
        ? bin
        : prev,
  );
  if (best.count < 8 || best.count < pixels * .05) return null;
  return _toSrgb(
    best.lightness / best.count,
    best.a / best.count,
    best.b / best.count,
  );
}

// Compress chroma along a constant OKLab hue instead of clipping channels.
int _toSrgb(double lightness, double a, double b) {
  double cube(double v) => v * v * v;
  int byte(double v) =>
      (255 * (v <= .0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - .055))
          .round();
  var high = math.min(1.0, .16 / math.sqrt(a * a + b * b));
  var low = 0.0;
  var result = 0;
  for (var i = 0; i < 16; i++) {
    final t = i == 0 ? high : (low + high) / 2;
    final l = cube(lightness + t * (.3963377774 * a + .2158037573 * b));
    final m = cube(lightness - t * (.1055613458 * a + .0638541728 * b));
    final s = cube(lightness - t * (.0894841775 * a + 1.291485548 * b));
    final r = 4.0767416621 * l - 3.3077115913 * m + .2309699292 * s;
    final g = -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s;
    final blue = -.0041960863 * l - .7034186147 * m + 1.707614701 * s;
    if (r < 0 || r > 1 || g < 0 || g > 1 || blue < 0 || blue > 1) {
      high = t;
      continue;
    }
    low = t;
    result = 0xff000000 | (byte(r) << 16) | (byte(g) << 8) | byte(blue);
    if (i == 0) break;
  }
  return result;
}
