import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The picture on the Playful card: two faders on two halves, filling any
/// size.
class FadersPainter extends CustomPainter {
  const FadersPainter();

  static const _black = Color(0xFF1A1210);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFFCF3F2B))
      ..translate(size.width / 2, size.height / 2)
      ..scale(math.max(size.width / 120, size.height / 78))
      ..translate(-54, -53)
      ..drawRect(const Rect.fromLTWH(54, -1000, 1000, 3000),
          Paint()..color = const Color(0xFFF2B632));
    void block(double x, double y, double w, double h, double r, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
          Paint()..color = color,
        );
    for (final (x, y) in const [(26.0, 35.5), (59.0, 57.5)]) {
      block(x + 8, 28, 7, 52, 3.5, _black);
      block(x, y + 2, 23, 15, 4.5, const Color(0xFFB9A584));
      block(x, y, 23, 14, 4.5, const Color(0xFFFFF4E0));
    }
  }

  @override
  bool shouldRepaint(FadersPainter oldDelegate) => false;
}

/// The picture on the Plain card: an evening of sound with two loud moments.
class ChartPainter extends CustomPainter {
  const ChartPainter();

  static const _size = Size(324, 150);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale =
        math.min(size.width / _size.width, size.height / _size.height);
    canvas
      ..translate((size.width - _size.width * scale) / 2,
          (size.height - _size.height * scale) / 2)
      ..scale(scale);
    final line = Paint()..color = const Color(0xFF9DB1B1);
    for (var x = 0.0; x < _size.width; x += 7) {
      canvas.drawRect(Rect.fromLTWH(x, 111.5, 3, 1), line);
    }
    for (var i = 0; i < 40; i++) {
      final q = (i * 37) % 17 / 17;
      final level = i > 25 && i < 37
          ? 0.45 + q * 0.5
          : i > 7 && i < 11
              ? 0.34
              : 0.06 + q * 0.12;
      canvas.drawRect(
        Rect.fromLTRB(i * 8.1, 150 - level * 148, i * 8.1 + 6.3, 150),
        Paint()
          ..color = level > 0.25
              ? const Color(0xFF3FBFAD)
              : const Color(0xFF4B6668),
      );
    }
  }

  @override
  bool shouldRepaint(ChartPainter oldDelegate) => false;
}
