import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';

/// Draws in the canvas's own measures, scaled to the width there is.
abstract class _ArtPainter extends CustomPainter {
  const _ArtPainter({super.repaint});

  Size get area;
  void draw(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.scale(size.width / area.width);
    draw(canvas);
  }
}

RRect _round(double x, double y, double w, double h, double r) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

Widget _framed(_ArtPainter painter) => ExcludeSemantics(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: painter.area.width),
          child: AspectRatio(
            aspectRatio: painter.area.aspectRatio,
            child: CustomPaint(painter: painter),
          ),
        ),
      ),
    );

/// A plug that keeps reaching for the console.
class PlugArt extends StatefulWidget {
  const PlugArt({super.key, required this.still});

  /// Battery saver: nothing moves by itself.
  final bool still;

  @override
  State<PlugArt> createState() => _PlugArtState();
}

class _PlugArtState extends State<PlugArt> {
  static const _frame = Duration(milliseconds: 100);
  static const _steps = 24;

  final _reach = ValueNotifier<double>(0);
  Timer? _timer;
  int _tick = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(PlugArt old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final still = widget.still ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    if (still) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(_frame, (_) {
      _tick = (_tick + 1) % _steps;
      _reach.value = 17 * (1 - math.cos(_tick / _steps * 2 * math.pi));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reach.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _framed(_PlugPainter(_reach));
}

class _PlugPainter extends _ArtPainter {
  const _PlugPainter(this.reach) : super(repaint: reach);

  final ValueNotifier<double> reach;

  @override
  Size get area => const Size(350, 126);

  @override
  void draw(Canvas canvas) {
    Paint fill(Color color) => Paint()..color = color;
    canvas
      ..save()
      ..translate(120 + reach.value, 63)
      ..drawPath(
        Path()
          ..moveTo(-190, 34)
          ..cubicTo(-90, 47, -80, -23, -28, -1),
        Paint()
          ..color = ToyColors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round,
      )
      ..drawRRect(_round(36, -7, 30, 14, 4), fill(const Color(0xFFE9DFC9)))
      ..drawRRect(_round(-34, -25, 72, 50, 15), fill(ToyColors.black));
    for (final x in const [-14.5, 3.5]) {
      canvas.drawRect(
          Rect.fromLTWH(x, -25, 5, 50), fill(const Color(0xFF5B4A42)));
    }
    const pale = Color(0xFFCDBE9E);
    canvas
      ..restore()
      ..drawRRect(_round(236, 4, 114, 122, 22), fill(const Color(0xFFB9A584)))
      ..drawRRect(_round(236, 0, 114, 120, 22), fill(ToyColors.cream))
      ..drawCircle(const Offset(268, 62), 21, fill(pale))
      ..drawCircle(const Offset(268, 62), 11, fill(ToyColors.black))
      ..drawCircle(const Offset(318, 32), 7, fill(ToyColors.tomato))
      ..drawRRect(_round(303, 75, 30, 6, 3), fill(pale))
      ..drawRRect(_round(303, 89, 30, 6, 3), fill(pale));
  }

  @override
  bool shouldRepaint(_PlugPainter old) => old.reach != reach;
}

/// Two batteries, each in its bay once its permission is there.
class BatteriesArt extends StatelessWidget {
  const BatteriesArt({
    super.key,
    required this.notification,
    required this.battery,
  });

  final bool notification;
  final bool battery;

  @override
  Widget build(BuildContext context) {
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450);
    Widget slide(bool inside, Widget Function(double) builder) =>
        TweenAnimationBuilder<double>(
          tween: Tween(end: inside ? 0.0 : 1.0),
          duration: time,
          curve: Curves.easeOutBack,
          builder: (_, out, _) => builder(out),
        );
    return slide(
      notification,
      (first) => slide(
        battery,
        (second) => _framed(_BatteriesPainter(first, second)),
      ),
    );
  }
}

class _BatteriesPainter extends _ArtPainter {
  const _BatteriesPainter(this.first, this.second);

  /// How far each battery is out of its bay.
  final double first;
  final double second;

  @override
  Size get area => const Size(350, 170);

  @override
  void draw(Canvas canvas) {
    canvas.drawRRect(
        _round(0, 4, 350, 164, 26), Paint()..color = const Color(0xFF0A2C2F));
    final sign = Paint()
      ..color = const Color(0xFF7F9C9C)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final y in const [50.0, 122.0]) {
      canvas
        ..drawRRect(
            _round(16, y - 30, 318, 60, 14), Paint()..color = ToyColors.black)
        ..drawLine(Offset(30, y), Offset(40, y), sign)
        ..drawLine(Offset(306, y), Offset(318, y), sign)
        ..drawLine(Offset(312, y - 6), Offset(312, y + 6), sign);
    }
    _cell(canvas, 'Notification', ToyColors.tomato, 50, first);
    _cell(canvas, 'Battery limits', const Color(0xFF25709F), 122, second);
  }

  void _cell(Canvas canvas, String name, Color color, double y, double out) {
    final body = _round(0, -24, 238, 48, 10);
    canvas
      ..save()
      ..translate(48 + 26 * out, y + 16 * out)
      ..rotate(-9 * math.pi / 180 * out)
      ..drawRRect(_round(236, -10, 14, 20, 4),
          Paint()..color = const Color(0xFFE9DFC9))
      ..drawRRect(body, Paint()..color = color)
      ..save()
      ..clipRRect(body)
      ..drawRect(const Rect.fromLTWH(0, -24, 70, 48),
          Paint()..color = ToyColors.cream)
      ..restore();
    final text = TextPainter(
      text: TextSpan(
        text: name,
        style: const TextStyle(
          fontFamily: ToyTheme.family,
          fontWeight: FontWeight.w800,
          fontSize: 18,
          color: ToyColors.cream,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text
      ..paint(canvas, Offset(92, -text.height / 2))
      ..dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BatteriesPainter old) =>
      old.first != first || old.second != second;
}
