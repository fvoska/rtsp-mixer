import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/logging/app_logger.dart';
import '../../monitoring/helpers/audio_level_meter.dart';
import '../models/plain_palette.dart';

/// The last minute, as the loudest moment of each bar's share of it.
@immutable
class PlainBars {
  const PlainBars._(this.values, this.threshold);

  /// [history] is oldest first, one sample per level poll. A short one fills
  /// the chart from the right.
  factory PlainBars.of(
    List<double> history, {
    required int count,
    required double threshold,
  }) {
    final values = List<double?>.filled(count, null);
    final perBar = kLevelHistoryCapacity / count;
    final extra = history.length - kLevelHistoryCapacity;
    for (var i = math.max(0, extra); i < history.length; i++) {
      final bar =
          math.max(0, ((i - extra) / perBar).floor()).clamp(0, count - 1);
      final raw = history[i];
      final value = raw.isNaN ? 0.0 : raw.clamp(0.0, 1.0).toDouble();
      values[bar] = math.max(values[bar] ?? 0, value);
    }
    return PlainBars._(
      values,
      threshold.isFinite ? threshold.clamp(0.0, 1.0).toDouble() : 0.25,
    );
  }

  /// Null where nothing was measured yet.
  final List<double?> values;

  /// What counts as loud, 0..1.
  final double threshold;

  bool isLoud(int bar) => (values[bar] ?? 0) > threshold;
}

/// Bars over a dashed line at the trigger.
class PlainChart extends StatelessWidget {
  const PlainChart({
    super.key,
    required this.history,
    required this.threshold,
    required this.count,
    required this.palette,
  });

  final List<double> history;
  final double threshold;
  final int count;
  final PlainPalette palette;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ChartPainter(history, threshold, count, palette),
        ),
      );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.history, this.threshold, this.count, this.palette);

  final List<double> history;
  final double threshold;
  final int count;
  final PlainPalette palette;

  @override
  void paint(Canvas canvas, Size size) => _guarded(() {
        if (size.isEmpty || count <= 0) return;
        final bars =
            PlainBars.of(history, count: count, threshold: threshold);

        final y = size.height * (1 - bars.threshold);
        final dash = Paint()
          ..color = palette.muted
          ..strokeWidth = 1;
        for (var x = 0.0; x < size.width; x += 7) {
          canvas.drawLine(
              Offset(x, y), Offset(math.min(x + 3, size.width), y), dash);
        }

        final step = size.width / count;
        final width = math.max(1.0, step - 1.6);
        final quiet = Path(), loud = Path();
        for (var i = 0; i < count; i++) {
          final value = bars.values[i];
          if (value == null) continue;
          final height = math.max(2.0, value * size.height);
          (bars.isLoud(i) ? loud : quiet).addRect(Rect.fromLTWH(
              i * step, size.height - height, width, height));
        }
        canvas
          ..drawPath(quiet, Paint()..color = palette.quiet)
          ..drawPath(loud, Paint()..color = palette.accent);
      });

  @override
  bool shouldRepaint(_ChartPainter old) =>
      // Every poll brings a new list, so identity is enough.
      !identical(history, old.history) ||
      threshold != old.threshold ||
      count != old.count ||
      palette != old.palette;
}

/// How loud the room is right now, standing beside the fader.
class PlainMeter extends StatelessWidget {
  const PlainMeter({
    super.key,
    required this.level,
    required this.threshold,
    required this.palette,
  });

  /// 0..1.
  final double level;
  final double threshold;
  final PlainPalette palette;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _MeterPainter(level, level > threshold, palette),
        ),
      );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.level, this.loud, this.palette);

  final double level;
  final bool loud;
  final PlainPalette palette;

  @override
  void paint(Canvas canvas, Size size) => _guarded(() {
        final all = Offset.zero & size;
        canvas.drawRect(all, Paint()..color = palette.line);
        if (!level.isFinite || level <= 0) return;
        canvas.drawRect(
          Rect.fromLTRB(
              0, size.height * (1 - math.min(1, level)), all.right, all.bottom),
          Paint()..color = loud ? palette.accent : palette.quiet,
        );
      });

  @override
  bool shouldRepaint(_MeterPainter old) =>
      level != old.level || loud != old.loud || palette != old.palette;
}

/// What the channel lies on: plain, or hatched while muted.
class PlainPaper extends StatelessWidget {
  const PlainPaper({super.key, required this.paper, this.hatch});

  final Color paper;
  final Color? hatch;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _PaperPainter(paper, hatch),
        ),
      );
}

class _PaperPainter extends CustomPainter {
  _PaperPainter(this.paper, this.hatch);

  static const _stripe = 9.0;

  final Color paper;
  final Color? hatch;

  @override
  void paint(Canvas canvas, Size size) => _guarded(() {
        canvas.drawRect(Offset.zero & size, Paint()..color = paper);
        final hatch = this.hatch;
        if (hatch == null || size.isEmpty) return;
        final stripes = Path();
        const step = 2 * _stripe * math.sqrt2;
        for (var x = 0.75 * step; x < size.width + size.height; x += step) {
          stripes
            ..moveTo(x, 0)
            ..lineTo(x - size.height, size.height);
        }
        canvas
          ..save()
          ..clipRect(Offset.zero & size)
          ..drawPath(
            stripes,
            Paint()
              ..color = hatch
              ..style = PaintingStyle.stroke
              ..strokeWidth = _stripe,
          )
          ..restore();
      });

  @override
  bool shouldRepaint(_PaperPainter old) =>
      paper != old.paper || hatch != old.hatch;
}

/// A drawing that fails is a blank spot, never a lost frame.
void _guarded(VoidCallback paint) {
  try {
    paint();
  } catch (e) {
    if (_warned) return;
    _warned = true;
    appLog('LOOK', 'Could not draw part of a plain channel: $e');
  }
}

bool _warned = false;
