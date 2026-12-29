import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';

/// A colour by lightness (0..1), chroma and hue (degrees), as the eye sees
/// them: two colours of the same [l] look equally bright, whatever their hue.
/// That is what lets a background change its hue and keep its text readable.
@immutable
class Oklch {
  const Oklch(this.l, this.c, this.h);

  factory Oklch.of(Color color) {
    final (l, a, b) = _lab(color);
    return Oklch(l, math.sqrt(a * a + b * b),
        (math.atan2(b, a) * 180 / math.pi + 360) % 360);
  }

  final double l, c, h;

  /// Where a screen cannot show it, chroma gives way, never lightness or hue.
  Color toColor() {
    final light = l.clamp(0.0, 1.0);
    var (r, g, b) = _linear(light, c, h);
    bool fits((double, double, double) v) =>
        [v.$1, v.$2, v.$3].every((x) => x > -0.0005 && x < 1.0005);
    if (!fits((r, g, b))) {
      var low = 0.0, high = c;
      for (var i = 0; i < 14; i++) {
        final middle = (low + high) / 2;
        fits(_linear(light, middle, h)) ? low = middle : high = middle;
      }
      (r, g, b) = _linear(light, low, h);
    }
    int byte(double v) => (255 * _encode(v.clamp(0.0, 1.0))).round();
    return Color.fromARGB(255, byte(r), byte(g), byte(b));
  }

  static double _decode(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  static double _encode(double v) => v <= 0.0031308
      ? v * 12.92
      : 1.055 * math.pow(v, 1 / 2.4).toDouble() - 0.055;

  static double _root(double v) => math.pow(v, 1 / 3).toDouble();

  static (double, double, double) _lab(Color color) {
    final r = _decode(color.r), g = _decode(color.g), b = _decode(color.b);
    final l = _root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = _root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = _root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return (
      0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
    );
  }

  static (double, double, double) _linear(double light, double c, double h) {
    final a = c * math.cos(h * math.pi / 180);
    final b = c * math.sin(h * math.pi / 180);
    double cube(double v) => v * v * v;
    final l = cube(light + 0.3963377774 * a + 0.2158037573 * b);
    final m = cube(light - 0.1055613458 * a - 0.0638541728 * b);
    final s = cube(light - 0.0894841775 * a - 1.291485548 * b);
    return (
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
    );
  }
}

/// How different two colours look: 0 is the same, 0.05 can just be told apart
/// at a glance, black to white is 1.
double colorDistance(Color a, Color b) {
  final (l, x, y) = Oklch._lab(a);
  final (m, u, v) = Oklch._lab(b);
  return math.sqrt(
      (l - m) * (l - m) + (x - u) * (x - u) + (y - v) * (y - v));
}

/// WCAG contrast, 1 to 21.
double contrastOf(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

double _least(Color color, List<Color> grounds) =>
    grounds.map((g) => contrastOf(color, g)).reduce(math.min);

/// [color], as much lighter or darker as it takes to be read on every one of
/// [grounds]. Unchanged when it can be read already.
Color readableOn(Color color, List<Color> grounds, {double contrast = 4.5}) {
  if (_least(color, grounds) >= contrast) return color;
  final start = Oklch.of(color);
  final step = grounds.first.computeLuminance() < 0.18 ? 0.01 : -0.01;
  var best = color;
  for (var l = start.l; l >= 0 && l <= 1; l += step) {
    best = Oklch(l, start.c, start.h).toColor();
    if (_least(best, grounds) >= contrast) return best;
  }
  return best;
}

/// The one of two inks that reads better on [ground]. [first] is kept as long
/// as it reads well enough.
Color inkOn(Color ground, Color first, Color second) =>
    contrastOf(first, ground) >= 4.5 ||
            contrastOf(first, ground) >= contrastOf(second, ground)
        ? first
        : second;

/// [color] with room for words on it: between two inks, where neither reads,
/// it becomes light enough for [dark].
Color carrying(Color color, Color dark, Color light) =>
    contrastOf(color, dark) >= 4.5 || contrastOf(color, light) >= 4.5
        ? color
        : readableOn(color, [dark]);

/// The edge that [edge] is to [face], for another [now].
Color edgeLike(Color edge, Color face, Color now) {
  if (face == now) return edge;
  final n = Oklch.of(now);
  return Oklch(n.l + Oklch.of(edge).l - Oklch.of(face).l, n.c, n.h).toColor();
}

/// [color] moved in hue and chroma the way [from] became [to]; as light as it
/// was.
Color followColor(Color color, Color from, Color to) {
  if (from == to) return color;
  final c = Oklch.of(color), f = Oklch.of(from), t = Oklch.of(to);
  return Oklch(c.l, c.c * math.min(t.c / math.max(f.c, 0.001), 4),
          c.h + t.h - f.h)
      .toColor();
}
