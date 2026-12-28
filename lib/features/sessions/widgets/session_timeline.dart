import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/session_summary.dart';

/// A [Stretch] on a bar, in pixels from its left end.
@immutable
class TimelinePart {
  final double left;
  final double right;
  final StretchKind kind;

  const TimelinePart(this.left, this.right, this.kind);

  double get width => right - left;
}

/// Lays [stretches] out over [width]. A drop is at least [minDrop] wide so
/// that forty seconds of a night can be seen, less when there are many: they
/// must not look like a night without sound. Drops overlap their neighbours.
List<TimelinePart> timelineParts(
  List<Stretch> stretches,
  double width, {
  required double minDrop,
}) {
  if (stretches.isEmpty || !width.isFinite || width <= 0) return const [];
  final from = stretches.first.from;
  final span = stretches.last.to.difference(from).inMilliseconds;
  if (span <= 0) return [TimelinePart(0, width, stretches.last.kind)];
  double x(DateTime t) =>
      (t.difference(from).inMilliseconds / span * width).clamp(0, width);

  final drops = stretches.where((s) => s.kind == StretchKind.dropped).length;
  final least = drops == 0 ? 0.0 : math.min(minDrop, width * 0.3 / drops);
  return [
    for (final s in stretches)
      if (s.kind == StretchKind.dropped && x(s.to) - x(s.from) < least)
        _around((x(s.from) + x(s.to)) / 2, least, width)
      else
        TimelinePart(x(s.from), x(s.to), s.kind),
  ];
}

TimelinePart _around(double middle, double size, double width) {
  final left = (middle - size / 2).clamp(0.0, width - size);
  return TimelinePart(left, left + size, StretchKind.dropped);
}

/// The room's night as a length of tape: brown where there was sound, spliced
/// where it dropped, clear leader where it was not there.
class TapeTimeline extends StatelessWidget {
  const TapeTimeline({super.key, required this.room});

  final RoomSummary room;

  static const height = 22.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size(double.infinity, height),
        painter: _TapePainter(room.stretches, ToyColors.of(context).display),
      );
}

class _TapePainter extends CustomPainter {
  const _TapePainter(this.stretches, this.background);

  final List<Stretch> stretches;
  final Color background;

  static const _tape = Color(0xFF8A5A45);
  static const _overhang = 3.0;
  static const _lean = 4.0;

  /// The splice of a short drop; a longer one is a gap between two of these.
  static const _splice = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    final parts = timelineParts(stretches, size.width, minDrop: _splice);
    if (parts.isEmpty) return;
    final bar = Rect.fromLTWH(
        0, _overhang, size.width, size.height - 2 * _overhang);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(
        -_lean, 0, size.width + _lean, size.height));

    canvas.save();
    canvas.clipRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(4)));
    for (final p in parts) {
      final box = Rect.fromLTRB(p.left, bar.top, p.right, bar.bottom);
      switch (p.kind) {
        case StretchKind.live:
          canvas.drawRect(box, Paint()..color = _tape);
        case StretchKind.off:
          _leader(canvas, box);
        case StretchKind.unknown:
          paintHatch(canvas, box, _tape);
        case StretchKind.dropped:
          break;
      }
    }
    canvas.restore();

    final cream = Paint()..color = ToyColors.cream;
    for (final p in parts) {
      if (p.kind != StretchKind.dropped) continue;
      if (p.width <= _splice * 2) {
        _patch(canvas, p.left, p.right, size.height, cream);
        continue;
      }
      final box = Rect.fromLTRB(p.left, 0, p.right, size.height);
      canvas.drawRect(box, Paint()..color = background);
      for (var x = p.left + 10; x < p.right - 10; x += 8) {
        canvas.drawCircle(Offset(x, bar.center.dy), 1.4, cream);
      }
      const edge = _splice * 0.6;
      _patch(canvas, p.left, p.left + edge, size.height, cream);
      // Still gone at the end: nothing to splice it to.
      if (p.right < size.width - 0.5) {
        _patch(canvas, p.right - edge, p.right, size.height, cream);
      }
    }
    canvas.restore();
  }

  void _leader(Canvas canvas, Rect box) {
    canvas.drawRect(
      Rect.fromLTRB(box.left, box.center.dy - 1, box.right, box.center.dy + 1),
      Paint()..color = ToyColors.cream.withValues(alpha: 0.4),
    );
  }

  void _patch(
      Canvas canvas, double left, double right, double height, Paint paint) {
    final lean = math.min(_lean, right - left) / 2;
    canvas.drawPath(
      Path()
        ..moveTo(left + lean, 0)
        ..lineTo(right + lean, 0)
        ..lineTo(right - lean, height)
        ..lineTo(left - lean, height)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_TapePainter old) =>
      old.stretches != stretches || old.background != background;
}

/// The same as a chart row: a solid bar, with every drop a mark that stands
/// free of it, and a long drop an empty box.
class ChartTimeline extends StatelessWidget {
  const ChartTimeline({
    super.key,
    required this.room,
    required this.live,
    required this.dropped,
    required this.quiet,
    required this.background,
  });

  final RoomSummary room;
  final Color live;
  final Color dropped;

  /// Off and unknown.
  final Color quiet;
  final Color background;

  static const height = 20.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size(double.infinity, height),
        painter: _ChartPainter(
            room.stretches, live, dropped, quiet, background),
      );
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter(
      this.stretches, this.live, this.dropped, this.quiet, this.background);

  final List<Stretch> stretches;
  final Color live;
  final Color dropped;
  final Color quiet;
  final Color background;

  static const _mark = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final parts = timelineParts(stretches, size.width, minDrop: _mark);
    if (parts.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final p in parts) {
      final box = Rect.fromLTRB(p.left, 0, p.right, size.height);
      switch (p.kind) {
        case StretchKind.live:
          canvas.drawRect(box, Paint()..color = live);
        case StretchKind.off:
          final y = box.center.dy;
          canvas.drawRect(Rect.fromLTRB(p.left, y - 0.5, p.right, y + 0.5),
              Paint()..color = quiet);
        case StretchKind.unknown:
          paintHatch(canvas, box, quiet);
        case StretchKind.dropped:
          break;
      }
    }
    final clear = Paint()..color = background;
    final mark = Paint()..color = dropped;
    for (final p in parts) {
      if (p.kind != StretchKind.dropped) continue;
      final box = Rect.fromLTRB(p.left, 0, p.right, size.height);
      final gap = math.min(3.0, p.width / 2);
      canvas.drawRect(
          Rect.fromLTRB(p.left - gap, 0, p.right + gap, size.height), clear);
      if (p.width <= _mark * 2) {
        canvas.drawRect(box, mark);
      } else {
        canvas.drawRect(
          box.deflate(1),
          Paint()
            ..color = dropped
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.stretches != stretches ||
      old.live != live ||
      old.dropped != dropped ||
      old.quiet != quiet ||
      old.background != background;
}

/// Slanted lines: nobody knows.
void paintHatch(Canvas canvas, Rect box, Color color) {
  if (box.isEmpty || !box.isFinite) return;
  final pen = Paint()
    ..color = color
    ..strokeWidth = 2;
  canvas.save();
  canvas.clipRect(box);
  // On a grid of its own, so that neighbouring parts line up.
  final first = ((box.left - box.height) / 7).floor() * 7.0;
  for (var x = first; x < box.right; x += 7) {
    canvas.drawLine(
        Offset(x, box.bottom), Offset(x + box.height, box.top), pen);
  }
  canvas.restore();
}
