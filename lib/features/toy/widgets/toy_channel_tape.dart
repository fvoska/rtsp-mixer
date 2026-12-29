import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import 'toy_channel_label.dart';
import 'toy_channel_motion.dart';

/// Masking tape over the fader of a muted room, torn off at both ends.
class ToyChannelTape extends StatelessWidget {
  const ToyChannelTape({super.key, required this.motion});

  final ChannelMotion motion;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: motion.hush,
          builder: (context, child) {
            final pose = motion.tapePose;
            return Opacity(
              opacity: motion.tapeOpacity,
              child: Transform(
                alignment: Alignment.center,
                transform:
                    Matrix4.diagonal3Values(pose.scaleX, pose.scaleY, 1)
                      ..rotateZ(pose.angle),
                child: child,
              ),
            );
          },
          child: CustomPaint(
            painter: const _TapePainter(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Muted',
                  style: toyText(21,
                      color: ToyColors.black,
                      height: 1,
                      weight: FontWeight.w900),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The same tape as a small mark in a line of text.
class MaskingTape extends StatelessWidget {
  const MaskingTape({super.key});

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -3 * math.pi / 180,
        child: CustomPaint(
          painter: const _TapePainter(shade: true),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 5),
            child: Text(
              'Muted',
              maxLines: 1,
              style: toyText(13,
                  color: ToyColors.black, height: 1, weight: FontWeight.w900),
            ),
          ),
        ),
      );
}

class _TapePainter extends CustomPainter {
  const _TapePainter({this.shade = false});

  /// A thin shadow, for tape on something as pale as itself.
  final bool shade;

  /// The torn outline, in hundredths of the size.
  static const _outline = [
    (0, 0), (100, 0), (98, 14), (100, 28), (98, 42), (100, 56), (98, 70), //
    (100, 84), (98, 100), (1, 100), (3, 86), (0, 72), (3, 58), (0, 44),
    (3, 30), (0, 16),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final tape = Path()
      ..addPolygon([
        for (final (x, y) in _outline)
          Offset(size.width * x / 100, size.height * y / 100),
      ], true);
    if (shade) {
      canvas.drawPath(tape.shift(const Offset(0, 2)),
          Paint()..color = const Color(0x661C1310));
    }
    canvas.drawPath(tape, Paint()..color = ToyColors.tape);
  }

  @override
  bool shouldRepaint(_TapePainter old) => shade != old.shade;
}
