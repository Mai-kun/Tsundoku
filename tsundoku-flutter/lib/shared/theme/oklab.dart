import 'dart:math' as math;

double _linear(int byte) {
  final v = byte / 255;
  return v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
}

/// Shared sRGB conversion for bounded artwork samples and semantic accents.
/// The OKLCH chroma limit scales both axes together to preserve hue.
final class Oklab {
  const Oklab(this.lightness, this.a, this.b);

  final double lightness;
  final double a;
  final double b;

  double get chroma => math.sqrt(a * a + b * b);

  factory Oklab.fromArgb(int argb) =>
      Oklab.fromRgb((argb >> 16) & 255, (argb >> 8) & 255, argb & 255);

  factory Oklab.fromRgb(int red, int green, int blue) {
    final r = _linear(red);
    final g = _linear(green);
    final b = _linear(blue);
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
    final axisA = 1.9779984951 * l - 2.428592205 * m + .4505937099 * s;
    final axisB = .0259040371 * l + .7827717662 * m - .808675766 * s;
    return Oklab(lightness, axisA, axisB);
  }

  /// Reduce chroma further only when necessary to stay in the sRGB gamut.
  int toArgb({required double maxChroma}) {
    double cube(double v) => v * v * v;
    int byte(double v) =>
        (255 *
                (v <= .0031308
                    ? 12.92 * v
                    : 1.055 * math.pow(v, 1 / 2.4) - .055))
            .round();
    final c = chroma;
    var high = c > maxChroma ? maxChroma / c : 1.0;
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
}
