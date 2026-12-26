import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/oklab.dart';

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

/// Worker input is only a bounded, straight-alpha sRGB pixel buffer. Bins
/// follow OKLab hue, then capped chroma, then bin order for deterministic ties.
@visibleForTesting
int? artworkColor(Uint8List rgba) {
  if (rgba.length % 4 != 0 || rgba.length > 4096) return null;
  final bins = List.generate(24, (_) => _HueBin());
  var usable = 0;
  for (var i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 3] < 224) continue;
    final sample = Oklab.fromRgb(rgba[i], rgba[i + 1], rgba[i + 2]);
    final lightness = sample.lightness;
    if (lightness < .18 || lightness > .90) continue;
    final axisA = sample.a;
    final axisB = sample.b;
    final chroma = sample.chroma;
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
  return Oklab(
    best.lightness / best.count,
    best.a / best.count,
    best.b / best.count,
  ).toArgb(maxChroma: .16);
}
