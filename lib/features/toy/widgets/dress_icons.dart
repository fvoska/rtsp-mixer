import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/channel_dress.dart';
import '../models/channel_palette.dart';
import 'toy_channel_art.dart';

/// The small pictures on the option buttons, drawn on a 34 by 34 field with
/// the origin in the middle.
@immutable
class DressGlyph {
  const DressGlyph(this.path, {this.color = ink, this.fill = true, this.line = 0})
      : art = const [];

  /// The thing itself, small and with an outline.
  DressGlyph.of(this.art)
      : path = Path(),
        color = ink,
        fill = false,
        line = 0;

  static const ink = Color(0xFF1A1210);

  final Path path;
  final List<ToyShape> art;
  final Color color;
  final bool fill;

  /// Stroke width, 0 for none.
  final double line;
}

/// Colour of the button that picks this plastic: the bright one in every
/// mode, or the choices could not be told apart on OLED black.
Color plasticSwatch(ToyPlastic plastic) =>
    ChannelPalette.of(plastic, ToyMode.night).base;

DressGlyph speakerGlyph(ToySpeaker speaker) => _speakers[speaker]!;
DressGlyph knobGlyph(ToyKnob knob) => _knobs[knob]!;
DressGlyph mufflerGlyph(ToyMuffler muffler) => _mufflers[muffler]!;

final _speakers = {for (final s in ToySpeaker.values) s: _speaker(s)};
final _knobs = {for (final k in ToyKnob.values) k: DressGlyph(_knob(k))};

/// No sticker at all.
final noStickerGlyph = DressGlyph(
  Path()
    ..moveTo(-9, 9)
    ..lineTo(9, -9),
  color: const Color(0xFF8C7A5A),
  fill: false,
  line: 3,
);
final _mufflers = {
  for (final m in ToyMuffler.values) m: DressGlyph.of(ToyArt.mufflers[m]!),
};

void _dot(Path path, double x, double y, double r) =>
    path.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

DressGlyph _speaker(ToySpeaker speaker) {
  final p = Path();
  switch (speaker) {
    case ToySpeaker.dots:
      _dot(p, 0, 0, 2.4);
      for (var ring = 1; ring <= 2; ring++) {
        for (var i = 0; i < ring * 6; i++) {
          final a = i * math.pi / (3 * ring);
          _dot(p, math.cos(a) * ring * 6.5, math.sin(a) * ring * 6.5, 2);
        }
      }
      return DressGlyph(p);
    case ToySpeaker.slots:
      for (final (y, half) in const [
        (-10.0, 7.0),
        (-3.5, 12.0),
        (3.5, 12.0),
        (10.0, 7.0),
      ]) {
        p
          ..moveTo(-half, y)
          ..lineTo(half, y);
      }
      return DressGlyph(p, fill: false, line: 3);
    case ToySpeaker.sun:
      for (var i = 0; i < 10; i++) {
        final a = i * math.pi / 5;
        p
          ..moveTo(math.cos(a) * 6, math.sin(a) * 6)
          ..lineTo(math.cos(a) * 13, math.sin(a) * 13);
      }
      return DressGlyph(p, fill: false, line: 3);
    case ToySpeaker.grid:
      for (var x = -2; x <= 2; x++) {
        for (var y = -2; y <= 2; y++) {
          p.addRect(Rect.fromLTWH(x * 6 - 1.9, y * 6 - 1.9, 3.8, 3.8));
        }
      }
      return DressGlyph(p);
    case ToySpeaker.rings:
      _dot(p, 0, 0, 1.2);
      _dot(p, 0, 0, 6.5);
      _dot(p, 0, 0, 12);
      return DressGlyph(p, fill: false, line: 2.8);
    case ToySpeaker.swirl:
      for (var arm = 0; arm < 6; arm++) {
        for (var i = 0; i < 3; i++) {
          final at = Offset.fromDirection(
              arm * math.pi / 3 + i * 0.42, 4.5 + i * 4.3);
          _dot(p, at.dx, at.dy, 1.4 + i * 0.5);
        }
      }
      return DressGlyph(p);
    case ToySpeaker.honeycomb:
      for (var i = 0; i < 7; i++) {
        final at = i == 0
            ? Offset.zero
            : Offset.fromDirection(i * math.pi / 3, 9.6);
        p.addPolygon([
          for (var c = 0; c < 6; c++)
            at + Offset.fromDirection(math.pi / 6 + c * math.pi / 3, 4.5),
        ], true);
      }
      return DressGlyph(p);
    case ToySpeaker.waves:
      for (final (y, half) in const [(-8.0, 9.0), (0.0, 13.0), (8.0, 9.0)]) {
        p.moveTo(-half, y);
        for (var x = -half; x <= half; x += 0.5) {
          p.lineTo(x, y + 2.2 * math.sin(x * math.pi / 4.5));
        }
      }
      return DressGlyph(p, fill: false, line: 3);
  }
}

Path _small(Path path, double scale) =>
    path.transform(Matrix4.diagonal3Values(scale, scale, 1).storage);

Path _knob(ToyKnob knob) {
  final p = Path();
  RRect round(double w, double h) => RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        const Radius.circular(3),
      );
  switch (knob) {
    case ToyKnob.block:
      p.addRRect(round(28, 20));
    case ToyKnob.ball:
      _dot(p, 0, 0, 12);
    case ToyKnob.car:
      p.addRRect(round(20, 30));
      for (final x in const [-13.0, 10.0]) {
        for (final y in const [-10.0, 4.0]) {
          p.addRect(Rect.fromLTWH(x, y, 3, 7));
        }
      }
    case ToyKnob.brick:
      p.addRect(const Rect.fromLTWH(-14, -6, 28, 17));
      for (final x in const [-12.0, -3.5, 5.0]) {
        p.addRect(Rect.fromLTWH(x, -10, 7, 4));
      }
    case ToyKnob.sun:
      _dot(p, 0, 0, 7);
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        p.addPolygon([
          Offset.fromDirection(a - 0.22, 9.5),
          Offset.fromDirection(a, 15),
          Offset.fromDirection(a + 0.22, 9.5),
        ], true);
      }
    case ToyKnob.flower:
      return Path.combine(
        PathOperation.difference,
        _small(ToyArt.petals, 0.48),
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 5)),
      );
    case ToyKnob.star:
      return _small(ToyArt.star, 0.5);
    case ToyKnob.cloud:
      return _small(ToyArt.cloud, 0.42);
  }
  return p;
}

class DressGlyphPainter extends CustomPainter {
  const DressGlyphPainter(this.glyph);

  static const field = 34.0;

  final DressGlyph glyph;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / field);
    final paint = Paint()
      ..color = glyph.color
      ..isAntiAlias = true;
    if (glyph.art.isNotEmpty) {
      canvas.scale(0.31);
      paintShapes(canvas, [
        for (final s in glyph.art)
          (path: s.path, color: DressGlyph.ink, stroke: s.stroke + 7),
      ]);
      paintShapes(canvas, glyph.art);
      return;
    }
    if (glyph.fill) canvas.drawPath(glyph.path, paint);
    if (glyph.line > 0) {
      canvas.drawPath(
        glyph.path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = glyph.line
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(DressGlyphPainter old) => !identical(old.glyph, glyph);
}
