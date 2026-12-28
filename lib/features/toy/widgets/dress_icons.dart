import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/channel_dress.dart';
import '../models/channel_palette.dart';

/// The small pictures on the option buttons, drawn on a 34 by 34 field with
/// the origin in the middle.
@immutable
class DressGlyph {
  const DressGlyph(this.path, {this.color = ink, this.fill = true, this.line = 0});

  static const ink = Color(0xFF1A1210);

  final Path path;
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
DressGlyph stickerGlyph(ToySticker sticker) => _stickers[sticker]!;
DressGlyph mufflerGlyph(ToyMuffler muffler) => _mufflers[muffler]!;

final _speakers = {for (final s in ToySpeaker.values) s: _speaker(s)};
final _knobs = {for (final k in ToyKnob.values) k: DressGlyph(_knob(k))};
final _stickers = {for (final s in ToySticker.values) s: _sticker(s)};
final _mufflers = {for (final m in ToyMuffler.values) m: _muffler(m)};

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
  }
}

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
  }
  return p;
}

DressGlyph _sticker(ToySticker sticker) {
  final p = Path();
  switch (sticker) {
    case ToySticker.none:
      p
        ..moveTo(-9, 9)
        ..lineTo(9, -9);
      return DressGlyph(p,
          color: const Color(0xFF8C7A5A), fill: false, line: 3);
    case ToySticker.moon:
      p
        ..moveTo(4, -10)
        ..arcToPoint(const Offset(9, 6),
            radius: const Radius.circular(10.5),
            largeArc: true,
            clockwise: false)
        ..arcToPoint(const Offset(4, -10), radius: const Radius.circular(8.5))
        ..close();
      return DressGlyph(p, color: const Color(0xFF25709F));
    case ToySticker.star:
      p.addPolygon(const [
        Offset(0, -11),
        Offset(3, -3.5),
        Offset(11, -3),
        Offset(5, 2.5),
        Offset(7, 10),
        Offset(0, 6),
        Offset(-7, 10),
        Offset(-5, 2.5),
        Offset(-11, -3),
        Offset(-3, -3.5),
      ], true);
      return DressGlyph(p, color: const Color(0xFFB97A0A));
    case ToySticker.paw:
      p
        ..moveTo(-6, 5)
        ..quadraticBezierTo(0, -4, 6, 5)
        ..quadraticBezierTo(7, 10, 0, 9)
        ..quadraticBezierTo(-7, 10, -6, 5)
        ..close();
      for (final (x, y) in const [
        (-9.0, -2.0),
        (-4.0, -7.0),
        (4.0, -7.0),
        (9.0, -2.0),
      ]) {
        _dot(p, x, y, 2.4);
      }
      return DressGlyph(p, color: const Color(0xFF8F4A2B));
    case ToySticker.leaf:
      p
        ..moveTo(-8, 8)
        ..quadraticBezierTo(-10, -8, 9, -9)
        ..quadraticBezierTo(10, 8, -8, 8)
        ..close();
      return DressGlyph(p, color: const Color(0xFF2B7856));
    case ToySticker.wrench:
      p
        ..moveTo(-9, 9)
        ..lineTo(2, -2)
        ..moveTo(2, -2)
        ..quadraticBezierTo(0, -9, 7, -10)
        ..lineTo(5, -5)
        ..lineTo(8, -3)
        ..lineTo(11, -7)
        ..quadraticBezierTo(12, 1, 4, 0);
      return DressGlyph(p, color: const Color(0xFF545B5C), line: 3);
    case ToySticker.heart:
      p
        ..moveTo(0, 9)
        ..quadraticBezierTo(-12, 0, -8, -7)
        ..quadraticBezierTo(-3, -11, 0, -4)
        ..quadraticBezierTo(3, -11, 8, -7)
        ..quadraticBezierTo(12, 0, 0, 9)
        ..close();
      return DressGlyph(p, color: const Color(0xFFBC3928));
  }
}

DressGlyph _muffler(ToyMuffler muffler) {
  final p = Path();
  switch (muffler) {
    case ToyMuffler.sock:
      p
        ..moveTo(-6, -13)
        ..relativeLineTo(9, 0)
        ..relativeLineTo(0, 12)
        ..relativeQuadraticBezierTo(0, 4, 5, 5)
        ..relativeQuadraticBezierTo(6, 1, 5, 6)
        ..relativeQuadraticBezierTo(-1, 4, -6, 4)
        ..relativeLineTo(-8, 0)
        ..relativeQuadraticBezierTo(-5, -1, -5, -6)
        ..close();
      return DressGlyph(p, color: const Color(0xFF25709F));
    case ToyMuffler.cork:
      p.addPolygon(const [
        Offset(-11, -11),
        Offset(11, -11),
        Offset(7, 11),
        Offset(-7, 11),
      ], true);
      return DressGlyph(p, color: const Color(0xFFA87638));
    case ToyMuffler.mitten:
      p
        ..moveTo(-10, 12)
        ..relativeLineTo(0, -14)
        ..relativeQuadraticBezierTo(0, -10, 8, -10)
        ..relativeQuadraticBezierTo(8, 0, 8, 9)
        ..relativeQuadraticBezierTo(3, -4, 6, -1)
        ..relativeQuadraticBezierTo(2, 4, -6, 9)
        ..relativeLineTo(0, 7)
        ..close();
      return DressGlyph(p, color: const Color(0xFF2B7856));
  }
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
