import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import 'tape_colors.dart';

/// A cassette on a 366 by 232 grid.
class CassettePainter extends CustomPainter {
  const CassettePainter(this.colors);

  final TapeColors colors;

  static const grid = Size(366, 232);
  static const _wound = Color(0xFF4A3026);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.scale(size.width / grid.width, size.height / grid.height);
    Paint fill(Color color) => Paint()..color = color;
    RRect round(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h), Radius.circular(r));

    canvas.drawRRect(round(0, 6, 366, 226, 20), fill(colors.edge));
    canvas.drawRRect(round(0, 0, 366, 224, 20), fill(colors.body));
    for (final x in const [16.0, 350.0]) {
      for (final y in const [16.0, 208.0]) {
        canvas.drawCircle(Offset(x, y), 5, fill(colors.edge));
      }
    }

    canvas.save();
    canvas.clipRRect(round(26, 18, 314, 154, 12));
    canvas.drawColor(colors.label, BlendMode.srcOver);
    _band(canvas, const Rect.fromLTWH(26, 92, 314, 80));
    canvas.restore();

    canvas.drawRRect(round(78, 98, 210, 56, 28), fill(ToyColors.black));
    canvas.save();
    canvas.clipRRect(round(82, 102, 202, 48, 24));
    _reel(canvas, const Offset(114, 126), 40);
    _reel(canvas, const Offset(252, 126), 20);
    canvas.restore();

    canvas.drawPath(
      Path()
        ..moveTo(70, 224)
        ..lineTo(84, 186)
        ..lineTo(282, 186)
        ..lineTo(296, 224)
        ..close(),
      fill(colors.edge),
    );
    canvas.drawCircle(const Offset(112, 206), 6, fill(colors.body));
    canvas.drawCircle(const Offset(254, 206), 6, fill(colors.body));

    final outline = colors.outline;
    if (outline != null) {
      canvas.drawRRect(
        round(1, 1, 364, 222, 19),
        fill(outline)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  /// Light and dark rooms lie next to each other, so there is a seam between
  /// any two.
  void _band(Canvas canvas, Rect band) {
    const lean = 10.0;
    final seam = Paint()
      ..color = ToyColors.black
      ..strokeWidth = 2;
    final rooms = colors.band;
    final width = band.width / rooms.length;
    canvas.save();
    canvas.clipRect(band);
    canvas.drawColor(colors.body, BlendMode.srcOver);
    for (final (i, color) in rooms.indexed) {
      final left = band.left + i * width;
      // The next one is painted over the rest.
      canvas.drawPath(
        Path()
          ..moveTo(i == 0 ? band.left : left + lean, band.top)
          ..lineTo(band.right, band.top)
          ..lineTo(band.right, band.bottom)
          ..lineTo(i == 0 ? band.left : left - lean, band.bottom)
          ..close(),
        Paint()..color = color,
      );
      if (i > 0) {
        canvas.drawLine(Offset(left + lean, band.top),
            Offset(left - lean, band.bottom), seam);
      }
    }
    canvas.drawLine(band.topLeft, band.topRight, seam);
    canvas.restore();
  }

  void _reel(Canvas canvas, Offset centre, double wound) {
    canvas.drawCircle(centre, wound, Paint()..color = _wound);
    canvas.drawCircle(centre, 13, Paint()..color = ToyColors.cream);
    final tooth = Paint()..color = ToyColors.black;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    for (var i = 0; i < 6; i++) {
      canvas.drawRect(const Rect.fromLTWH(-1.8, -8, 3.6, 5), tooth);
      canvas.rotate(math.pi / 3);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CassettePainter old) => old.colors != colors;
}
