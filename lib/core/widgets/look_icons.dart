import 'package:flutter/material.dart';

import '../look/app_look.dart';

/// The five tabs.
enum LookGlyph { landing, monitor, sessions, logs, settings }

/// A tab's icon as the current look draws it. Size and colour come from the
/// [IconTheme], like [Icon].
class LookIcon extends StatelessWidget {
  const LookIcon(this.glyph, {super.key, required this.look});

  final LookGlyph glyph;
  final AppLook look;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final color = theme.color ?? Theme.of(context).colorScheme.onSurface;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(theme.size ?? 24),
        painter: LookIconPainter(
          glyph,
          look,
          color.withValues(alpha: color.a * (theme.opacity ?? 1)),
        ),
      ),
    );
  }
}

/// Line drawings on a 24 by 24 grid.
class LookIconPainter extends CustomPainter {
  const LookIconPainter(this.glyph, this.look, this.color);

  final LookGlyph glyph;
  final AppLook look;
  final Color color;

  bool get _toy => look == AppLook.toy;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _toy ? 2.3 : 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case LookGlyph.landing:
        _house(canvas, pen);
      case LookGlyph.monitor:
        _toy ? _faders(canvas, pen) : _meter(canvas, pen);
      case LookGlyph.sessions:
        _toy ? _cassette(canvas, pen) : _clock(canvas, pen);
      case LookGlyph.logs:
        _lines(canvas, pen, const [(5, 6, 14), (5, 12, 14), (5, 18, 8)]);
      case LookGlyph.settings:
        _lines(canvas, pen,
            const [(4, 8, 8), (18, 8, 2), (4, 16, 2), (12, 16, 8)]);
        canvas.drawCircle(const Offset(15, 8), 2.6, pen);
        canvas.drawCircle(const Offset(9, 16), 2.6, pen);
    }
  }

  void _house(Canvas canvas, Paint pen) {
    canvas.drawPath(
      Path()
        ..moveTo(3.5, 11.5)
        ..lineTo(12, 4.5)
        ..lineTo(20.5, 11.5)
        ..moveTo(6, 10)
        ..lineTo(6, 19.5)
        ..lineTo(18, 19.5)
        ..lineTo(18, 10)
        ..moveTo(12, 19.5)
        ..lineTo(12, 15),
      pen,
    );
  }

  /// Level lines as (x, y, length).
  void _lines(Canvas canvas, Paint pen, List<(double, double, double)> lines) {
    for (final (x, y, length) in lines) {
      canvas.drawLine(Offset(x, y), Offset(x + length, y), pen);
    }
  }

  /// Upright lines as (x, top, bottom).
  void _bars(Canvas canvas, Paint pen, List<(double, double, double)> bars) {
    for (final (x, top, bottom) in bars) {
      canvas.drawLine(Offset(x, top), Offset(x, bottom), pen);
    }
  }

  void _faders(Canvas canvas, Paint pen) {
    _bars(canvas, pen, const [(6, 4, 20), (12, 4, 20), (18, 4, 20)]);
    final caps = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    _lines(canvas, caps, const [(3.5, 9, 5), (9.5, 15, 5), (15.5, 8, 5)]);
  }

  void _meter(Canvas canvas, Paint pen) => _bars(canvas, pen, const [
        (4, 10, 14),
        (8, 7, 17),
        (12, 4, 20),
        (16, 8, 16),
        (20, 10.5, 13.5),
      ]);

  void _cassette(Canvas canvas, Paint pen) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(3, 5.5, 18, 13), const Radius.circular(2.5)),
      pen,
    );
    canvas.drawCircle(const Offset(8.5, 11.5), 1.8, pen);
    canvas.drawCircle(const Offset(15.5, 11.5), 1.8, pen);
    canvas.drawPath(
      Path()
        ..moveTo(8, 18.5)
        ..lineTo(9.5, 15.5)
        ..lineTo(14.5, 15.5)
        ..lineTo(16, 18.5),
      pen,
    );
  }

  void _clock(Canvas canvas, Paint pen) {
    canvas.drawCircle(const Offset(12, 12), 8.5, pen);
    canvas.drawPath(
      Path()
        ..moveTo(12, 7)
        ..lineTo(12, 12)
        ..lineTo(15.5, 14),
      pen,
    );
  }

  @override
  bool shouldRepaint(LookIconPainter old) =>
      old.glyph != glyph || old.look != look || old.color != color;
}
