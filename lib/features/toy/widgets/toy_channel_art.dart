import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../core/logging/app_logger.dart';
import '../models/channel_dress.dart';

/// Reads the SVG path notation the drawings of the toy channel are kept in:
/// M L H V Q A Z and their relative forms, circular arcs only.
Path toyPath(String data) {
  final path = Path();
  final tokens = [
    for (final m in RegExp(r'[A-Za-z]|-?\d*\.?\d+').allMatches(data)) m[0]!,
  ];
  var i = 0, x = 0.0, y = 0.0, startX = 0.0, startY = 0.0, command = '';
  double next() => double.parse(tokens[i++]);
  try {
    while (i < tokens.length) {
      if (double.tryParse(tokens[i]) == null) command = tokens[i++];
      final relative = command == command.toLowerCase();
      final fromX = relative ? x : 0.0, fromY = relative ? y : 0.0;
      switch (command.toUpperCase()) {
        case 'M':
          startX = x = fromX + next();
          startY = y = fromY + next();
          path.moveTo(x, y);
          // Pairs after the first are lines.
          command = relative ? 'l' : 'L';
        case 'L':
          x = fromX + next();
          y = fromY + next();
          path.lineTo(x, y);
        case 'H':
          x = fromX + next();
          path.lineTo(x, y);
        case 'V':
          y = fromY + next();
          path.lineTo(x, y);
        case 'Q':
          final cx = fromX + next(), cy = fromY + next();
          x = fromX + next();
          y = fromY + next();
          path.quadraticBezierTo(cx, cy, x, y);
        case 'A':
          final radius = next();
          i += 2;
          final large = next() == 1, sweep = next() == 1;
          x = fromX + next();
          y = fromY + next();
          path.arcToPoint(
            Offset(x, y),
            radius: Radius.circular(radius),
            largeArc: large,
            clockwise: sweep,
          );
        case 'Z':
          path.close();
          x = startX;
          y = startY;
          command = '';
        default:
          throw FormatException('unknown command', data);
      }
    }
  } catch (e) {
    appLog('LOOK', 'Could not read a drawing: $e');
  }
  return path;
}

/// A flat shape in one colour.
typedef ToyShape = ({Path path, Color color, double stroke});

ToyShape _fill(String data, int color) =>
    (path: toyPath(data), color: Color(color), stroke: 0);

ToyShape _box(double l, double t, double w, double h, double r, int color) => (
      path: Path()
        ..addRRect(RRect.fromRectAndRadius(
            Rect.fromLTWH(l, t, w, h), Radius.circular(r))),
      color: Color(color),
      stroke: 0,
    );

void paintShapes(Canvas canvas, List<ToyShape> shapes) {
  final paint = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  for (final s in shapes) {
    paint
      ..color = s.color
      ..strokeWidth = s.stroke
      ..style = s.stroke > 0 ? PaintingStyle.stroke : PaintingStyle.fill;
    canvas.drawPath(s.path, paint);
  }
}

final _emojis = <(String, double), TextPainter>{};

/// Draws [emoji] around the origin, [size] high, in the system's own style.
/// Laid out once: a channel repaints several times a second.
void paintEmoji(Canvas canvas, String emoji, double size) {
  try {
    if (_emojis.length > 40) {
      for (final painter in _emojis.values) {
        painter.dispose();
      }
      _emojis.clear();
    }
    final painter = _emojis[(emoji, size)] ??= TextPainter(
      // No family: the system knows which font has the emojis.
      text: TextSpan(
          text: emoji, style: TextStyle(inherit: false, fontSize: size)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, -painter.size.center(Offset.zero));
  } catch (e) {
    appLog('LOOK', 'Could not draw an emoji: $e');
  }
}

/// The drawings of the channel, all around their own origin.
abstract final class ToyArt {
  static const _black = 0xFF1A1210, _cream = 0xFFFFF4E0;
  static const _brass = 0xFFE9DFC9, _groove = 0xFF5B4A42;

  /// The head of a loose plug with its brass tip, [y] is the top of the head.
  static List<ToyShape> _plugHead(double y) => [
        _box(-3, y + 22, 6, 14, 2, _brass),
        _box(-10, y, 20, 24, 6, _black),
        (
          path: toyPath('M-10 ${y + 9} h20 M-10 ${y + 15} h20'),
          color: const Color(_groove),
          stroke: 2,
        ),
      ];

  /// In its socket, seen from the front: a round cap that fills it, so no
  /// metal shows. The cable leaves upwards.
  static final plugIn = [
    (
      path: toyPath('M0 -44 V-8'),
      color: const Color(_black),
      stroke: 6.0,
    ),
    _box(-6, -21, 12, 14, 4, _black),
    (
      path: toyPath('M-6 -15 h12'),
      color: const Color(_groove),
      stroke: 2.0,
    ),
    _box(-12, -12, 24, 24, 12, _black),
    (
      path: Path()
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: 7.5)),
      color: const Color(_groove),
      stroke: 2.0,
    ),
  ];

  /// Hanging loose: the piece of cable, and the head at its end.
  static final looseCable = [
    (
      path: toyPath('M0 -6 Q2 12 -4 22'),
      color: const Color(_black),
      stroke: 6.0,
    ),
  ];
  static final looseHead = _plugHead(-12);

  static final batteryBay = [_box(-13, 6, 26, 14, 4, _black)];
  static final battery = [
    _box(-4, -22, 8, 6, 2, _brass),
    _box(-9, -17, 18, 32, 4, _cream),
    _box(-6, 6, 12, 6, 1.5, 0xFFD8442F),
  ];

  static final mufflers = <ToyMuffler, List<ToyShape>>{
    ToyMuffler.sock: [
      _fill(
          'M-17 -40 H15 V4 Q17 14 30 17 Q46 21 44 36 Q42 47 24 47 H-2 '
          'Q-17 45 -17 28 Z',
          _cream),
      _fill('M-17 -20 H15 V-10 H-17 Z M-17 -2 H15 L16 8 H-17 Z', 0xFF2C79AD),
      _fill(
          'M30 17 Q46 21 44 36 Q42 47 24 47 Q22 30 30 17 Z '
          'M-17 26 Q-2 28 -2 47 Q-17 45 -17 28 Z',
          0xFFE0A21B),
      _box(-20, -46, 38, 13, 5, 0xFFE0A21B),
    ],
    ToyMuffler.cork: [
      _fill('M-30 -34 H38 L30 40 H-22 Z', 0xFFC99A62),
      (
        path: toyPath('M-30 -34 H38 L30 40 H-22 Z'),
        color: const Color(0xFFC99A62),
        stroke: 8,
      ),
      (
        path: Path()..addOval(const Rect.fromLTRB(-32, -46, 40, -22)),
        color: const Color(0xFFE2BC88),
        stroke: 0,
      ),
      (
        path: Path()
          ..addOval(Rect.fromCircle(center: const Offset(-12, -6), radius: 3))
          ..addOval(Rect.fromCircle(center: const Offset(14, 6), radius: 4))
          ..addOval(
              Rect.fromCircle(center: const Offset(22, -14), radius: 2.5))
          ..addOval(Rect.fromCircle(center: const Offset(-6, 22), radius: 3.5))
          ..addOval(Rect.fromCircle(center: const Offset(10, 28), radius: 2.5)),
        color: const Color(0xFF96693A),
        stroke: 0,
      ),
    ],
    ToyMuffler.mitten: [
      _fill(
          'M-22 34 V-14 Q-22 -46 4 -46 Q30 -46 30 -14 V34 Z '
          'M26 12 Q30 -10 44 -12 Q56 -8 48 8 Q42 24 28 30 Z',
          0xFF2E8F7A),
      _fill(
          'M-22 -8.5 h7 v5 h-7 z M-9 -8.5 h7 v5 h-7 z M4 -8.5 h7 v5 h-7 z '
          'M17 -8.5 h7 v5 h-7 z M-22 3.5 h7 v5 h-7 z M-9 3.5 h7 v5 h-7 z '
          'M4 3.5 h7 v5 h-7 z M17 3.5 h7 v5 h-7 z',
          _cream),
      _box(-26, 28, 60, 18, 7, _cream),
    ],
  };

  static const stickerRadius = 17.0;

  /// Filled, and stroked 2 wide in the same colour.
  static final stickers = <ToySticker, ToyShape>{
    ToySticker.moon: _fill(
        'M4 -10 A10.5 10.5 0 1 0 9 6 A8.5 8.5 0 0 1 4 -10 Z', 0xFF25709F),
    ToySticker.star: _fill(
        'M0 -11 L3 -3.5 L11 -3 L5 2.5 L7 10 L0 6 L-7 10 L-5 2.5 L-11 -3 '
        'L-3 -3.5 Z',
        0xFFE0A21B),
    ToySticker.paw: _fill(
        'M-6 5 Q0 -4 6 5 Q7 10 0 9 Q-7 10 -6 5 Z M-9 -2 h0.1 M-4 -7 h0.1 '
        'M4 -7 h0.1 M9 -2 h0.1',
        0xFF8F4A2B),
    ToySticker.leaf: _fill('M-8 8 Q-10 -8 9 -9 Q10 8 -8 8 Z', 0xFF2B7856),
    ToySticker.wrench: _fill(
        'M-9 9 L2 -2 M2 -2 Q0 -9 7 -10 L5 -5 L8 -3 L11 -7 Q12 1 4 0',
        0xFF545B5C),
    ToySticker.heart: _fill(
        'M0 9 Q-12 0 -8 -7 Q-3 -11 0 -4 Q3 -11 8 -7 Q12 0 0 9 Z', 0xFFD8442F),
  };

  static final _ballShine = toyPath('M-17 -9 Q-12 -20 0 -20');
  static final _wheels = toyPath('M-27 -24 h8 v14 h-8 z M19 -24 h8 v14 h-8 z '
      'M-27 12 h8 v14 h-8 z M19 12 h8 v14 h-8 z');
  static final _windscreen =
      toyPath('M-15 -17 Q0 -26 15 -17 L13 -11 Q0 -17 -13 -11 Z');

  /// The cap of the fader around its middle. [width] is that of the plain
  /// block; the other caps have their own.
  static void paintCap(
    Canvas canvas,
    ToyKnob knob, {
    required Color color,
    required double width,
    required bool standing,
  }) {
    const edge = Color(0xFFB9A584);
    final paint = Paint();
    void box(double l, double t, double w, double h, double r, Color c) =>
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
            paint..color = c);
    void dot(double x, double y, double r, Color c) =>
        canvas.drawCircle(Offset(x, y), r, paint..color = c);
    switch (knob) {
      case ToyKnob.block:
        box(-width / 2, -19, width, 44, 11, edge);
        box(-width / 2, -21, width, 40, 11, color);
      case ToyKnob.ball:
        dot(0, 3, 27, edge);
        dot(0, 0, 27, color);
        canvas.drawPath(
          _ballShine,
          Paint()
            ..color = const Color(0xFFFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round,
        );
      case ToyKnob.car:
        canvas.save();
        if (!standing) canvas.rotate(math.pi / 2);
        paintShapes(canvas, [
          (path: _wheels, color: const Color(_black), stroke: 0),
          (path: _wheels, color: const Color(_black), stroke: 3),
        ]);
        box(-22, -35, 44, 70, 14, color);
        canvas.drawPath(_windscreen, paint..color = const Color(0xFF2C79AD));
        dot(-13, -30, 3.5, const Color(0xFFFFD25A));
        dot(13, -30, 3.5, const Color(0xFFFFD25A));
        canvas.restore();
      case ToyKnob.brick:
        for (final x in const [-26.0, -7.0, 12.0]) {
          box(x, -27, 14, 10, 3, color);
        }
        box(-34, -17, 68, 40, 4, edge);
        box(-34, -20, 68, 38, 4, color);
    }
  }

  /// How far below the middle of the cap its number sits, and how much width
  /// it has there.
  static ({double drop, double room}) capLabel(ToyKnob knob, bool standing) =>
      switch (knob) {
        ToyKnob.car => (drop: standing ? 8 : 0, room: standing ? 42 : 56),
        ToyKnob.ball => (drop: 0, room: 46),
        ToyKnob.block || ToyKnob.brick => (drop: 0, room: 58),
      };

  /// Key icons on a 24 by 24 field.
  static final speakerIcon =
      toyPath('M4 9.5 v5 h3.5 l4.5 4 v-13 l-4.5 4 z');
  static final wavesIcon =
      toyPath('M15.5 9 q2.6 3 0 6 M18.5 6.5 q4.6 5.5 0 11');
  static final lensIcon = toyPath('M17 11 L22 7.5 L22 16.5 L17 13 Z');
  static final crossIcon = toyPath('M16 9.5 l5 5 M21 9.5 l-5 5');
}

/// The holes of a speaker as four rings from the middle outwards, so they can
/// light up with the level.
class SpeakerHoles {
  SpeakerHoles(this.pattern, this.radius) : rings = _rings(pattern, radius);

  final ToySpeaker pattern;
  final double radius;
  final List<Path> rings;

  double get step => radius / 5.4;

  /// How many rings light up at [level] (0..1).
  static int litRings(double level) =>
      level.isFinite ? (level * 5.6 - 0.6).floor().clamp(0, 4) : 0;

  static List<Path> _rings(ToySpeaker pattern, double radius) {
    final rings = [for (var i = 0; i < 4; i++) Path()];
    final step = radius / 5.4;
    Path ring(num distance) => rings[distance.round().clamp(1, 4) - 1];
    switch (pattern) {
      case ToySpeaker.slots:
        final inner = math.max(0.0, radius - 12);
        for (var i = -4; i <= 4; i++) {
          final y = i * step, t = step * 0.26;
          final half = math.sqrt(math.max(0, inner * inner - y * y));
          if (half <= 6) continue;
          ring(i.abs()).addRRect(RRect.fromLTRBR(
              -half - t, y - t, half + t, y + t, Radius.circular(t)));
        }
      case ToySpeaker.grid:
        for (var i = -4; i <= 4; i++) {
          for (var j = -4; j <= 4; j++) {
            final d = math.sqrt(i * i + j * j);
            if (d < 0.5 || d > 4.6) continue;
            ring(d).addRect(Rect.fromCircle(
                center: Offset(i * step, j * step), radius: step * 0.3));
          }
        }
      case ToySpeaker.dots:
        for (var r = 1; r <= 4; r++) {
          for (var q = 0; q < r * 6; q++) {
            final a = 2 * math.pi * q / (r * 6) + r * 0.26;
            ring(r).addOval(Rect.fromCircle(
                center: Offset.fromDirection(a, r * step),
                radius: step * 0.31));
          }
        }
      case ToySpeaker.sun:
        for (var r = 1; r <= 4; r++) {
          final from = (r - 0.19) * step, to = (r + 0.49) * step;
          final t = step * (0.1 + r * 0.055);
          for (var q = 0; q < 14; q++) {
            final along = Offset.fromDirection(2 * math.pi * q / 14);
            final side = Offset(-along.dy, along.dx) * t;
            ring(r).addPolygon([
              along * from + side,
              along * to + side,
              along * to - side,
              along * from - side,
            ], true);
          }
        }
    }
    return rings;
  }
}
