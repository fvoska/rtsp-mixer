import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../toy/models/channel_palette.dart';

/// The cable of a desk with no rooms, hanging from the top of its box. Swings
/// a little when it appears and then hangs still.
class LooseCable extends StatefulWidget {
  const LooseCable({super.key});

  static const swing = Duration(milliseconds: 2600);

  @override
  State<LooseCable> createState() => _LooseCableState();
}

class _LooseCableState extends State<LooseCable>
    with SingleTickerProviderStateMixin {
  late final _swing =
      AnimationController(vsync: this, duration: LooseCable.swing);
  bool _arrived = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _swing.value = 1;
    } else if (!_arrived) {
      _swing.forward();
    }
    _arrived = true;
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Black plastic disappears on a black ground.
    final oled = ToyMode.of(context) == ToyMode.oled;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ClipRect(
          child: CustomPaint(
            size: Size.infinite,
            painter: _CablePainter(
              _swing,
              cable: oled ? const Color(0xFF3B3430) : ToyColors.black,
              band: oled ? const Color(0xFF8A7568) : const Color(0xFF5B4A42),
            ),
          ),
        ),
      ),
    );
  }
}

class _CablePainter extends CustomPainter {
  _CablePainter(this.swing, {required this.cable, required this.band})
      : super(repaint: swing);

  final Animation<double> swing;
  final Color cable;
  final Color band;

  /// The part of the canvas drawing that is not empty.
  static const _left = 88.0, _width = 170.0, _height = 322.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(size.height / _height, size.width / _width);
    if (!scale.isFinite || scale <= 0) return;
    final t = swing.value;
    final sway = math.pow(1 - t, 2) * math.cos(t * math.pi * 6);
    double degrees(double d) => d * math.pi / 180;

    canvas
      ..save()
      ..translate((size.width - _width * scale) / 2, 0)
      ..scale(scale)
      ..translate(-_left, 0)
      ..translate(150, 0)
      ..rotate(degrees(2.5 * sway))
      ..translate(-150, 0)
      ..drawPath(
        Path()
          ..moveTo(150, -16)
          ..cubicTo(150, 64, 90, 84, 110, 144)
          ..cubicTo(130, 204, 230, 164, 214, 220),
        Paint()
          ..color = cable
          ..style = PaintingStyle.stroke
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round,
      )
      ..translate(214, 220)
      ..rotate(degrees(8 + 15 * sway));
    canvas.drawRRect(
      RRect.fromLTRBR(-7, 52, 7, 90, const Radius.circular(4)),
      Paint()..color = const Color(0xFFE9DFC9),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(-26, -6, 26, 56, const Radius.circular(15)),
      Paint()..color = cable,
    );
    final stripe = Paint()
      ..color = band
      ..strokeWidth = 5;
    canvas
      ..drawLine(const Offset(-26, 14), const Offset(26, 14), stripe)
      ..drawLine(const Offset(-26, 30), const Offset(26, 30), stripe)
      ..restore();
  }

  @override
  bool shouldRepaint(_CablePainter old) =>
      cable != old.cable || band != old.band;
}
