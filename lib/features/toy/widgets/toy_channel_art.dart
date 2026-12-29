import 'dart:math' as math;
import 'dart:ui' as ui;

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

ToyShape _line(String data, int color, double width) =>
    (path: toyPath(data), color: Color(color), stroke: width);

ToyShape _oval(double x, double y, double rx, double ry, int color) => (
      path: Path()
        ..addOval(Rect.fromCenter(
            center: Offset(x, y), width: rx * 2, height: ry * 2)),
      color: Color(color),
      stroke: 0,
    );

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
      text: TextSpan(
          text: emoji,
          style: TextStyle(
            inherit: false,
            fontSize: size,
            // For systems that would rather draw a black outline.
            fontFamilyFallback: const [
              'Noto Color Emoji',
              'Apple Color Emoji',
              'Segoe UI Emoji',
            ],
          )),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, -painter.size.center(Offset.zero));
  } catch (e) {
    appLog('LOOK', 'Could not draw an emoji: $e');
  }
}

/// The sticker of a channel, on a speaker with radius [r] around the origin.
/// An emoji sits on a white disc; a picture brings its own shape, except the
/// first ones, which are square ([isCut] false).
void paintSticker(
  Canvas canvas,
  double r,
  StickerSpot spot, {
  String? emoji,
  ui.Image? picture,
  bool isCut = true,
}) {
  if (emoji == null && picture == null) return;
  const radius = 17.0;
  final paint = Paint()..filterQuality = FilterQuality.medium;
  canvas
    ..save()
    ..translate(spot.x * r, spot.y * r)
    ..rotate(spot.turn)
    // On a small speaker not as small as that would make it.
    ..scale(math.max(r * 0.33, 7) / radius * spot.scale);
  if (picture != null && isCut) {
    final all = Offset.zero &
        Size(picture.width.toDouble(), picture.height.toDouble());
    const place = Rect.fromLTRB(-21, -21, 21, 21);
    canvas
      ..drawImageRect(
          picture,
          all,
          place.shift(const Offset(1.2, 2)),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter =
                const ColorFilter.mode(Color(0x591A1210), BlendMode.srcIn))
      ..drawImageRect(picture, all, place, paint)
      ..restore();
    return;
  }
  canvas
    ..drawCircle(const Offset(1.5, 2.5), radius,
        paint..color = const Color(0x591A1210))
    ..drawCircle(Offset.zero, radius, paint..color = const Color(0xFFFFFFFF));
  if (picture != null) {
    final all = Rect.fromCircle(center: Offset.zero, radius: radius - 1.5);
    canvas
      ..clipPath(Path()..addOval(all))
      ..drawImageRect(
          picture,
          Offset.zero &
              Size(picture.width.toDouble(), picture.height.toDouble()),
          all,
          paint);
  } else {
    paintEmoji(canvas, emoji!, 21);
  }
  canvas.restore();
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

  static const cable = Color(_black);
  static const cableWidth = 6.0;

  /// The cable of a plug in its socket at the origin: up over the [edge] of the
  /// channel that far away, round in a bow and down behind it, [side] further
  /// on. [lift] is how far the plug is out of its socket. The bow is painted
  /// before the channel and its rising half once more after it.
  static Path cableLoop(double edge, {required double side, double lift = 0}) {
    final top = -edge - 8 - lift;
    return Path()
      ..moveTo(0, -12 - lift)
      ..cubicTo(0, top + 5, side * 0.1, top, side * 0.48, top)
      ..cubicTo(side * 0.86, top, side, top + 5, side, 40 - edge);
  }

  /// From behind the channel over its [edge] to where [looseCable] hangs.
  static Path looseLoop(double edge) => Path()
    ..moveTo(16, 40 - edge)
    ..cubicTo(16, -edge - 6, 8, -edge - 11, -1, -edge - 11)
    ..quadraticBezierTo(-6, -edge - 11, -8.6, -edge - 9);

  /// In its socket, seen from the front: a round cap that fills it, so no
  /// metal shows.
  static final plugIn = [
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
    ToyMuffler.pillow: [
      _fill(_pillow, 0xFF9A86C9),
      _line(_pillow, 0xFF9A86C9, 9),
      _line(
          'M-32 -24 Q0 -17 32 -24 Q26 0 32 24 Q0 17 -32 24 Q-26 0 -32 -24 Z',
          0xFFCDBFEA,
          3),
      _oval(0, 0, 5.5, 5.5, 0xFFCDBFEA),
    ],
    ToyMuffler.hat: [
      _fill('M-35 16 V6 Q-35 -32 0 -32 Q35 -32 35 6 V16 Z', 0xFFD8553F),
      _line('M-31 -3 L-21 -12 L-11 -3 L0 -12 L11 -3 L21 -12 L31 -3', _cream, 5),
      _box(-42, 9, 84, 25, 10, _cream),
      _line('M-28 16 V27 M-14 16 V27 M0 16 V27 M14 16 V27 M28 16 V27',
          0xFFD9C7A3, 4),
      _oval(0, -36, 12, 12, _cream),
    ],
    ToyMuffler.pacifier: [
      _fill(
          'M-43 -4 Q-43 -30 -19 -26 Q0 -20 19 -26 Q43 -30 43 -4 '
          'Q43 22 19 18 Q0 12 -19 18 Q-43 22 -43 -4 Z',
          0xFF6FB3D6),
      _oval(-29, -4, 4.5, 4.5, 0xFF2C6388),
      _oval(29, -4, 4.5, 4.5, 0xFF2C6388),
      (
        path: Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, 21), radius: 19)),
        color: const Color(0xFFE0A21B),
        stroke: 8,
      ),
      _oval(0, -3, 14, 14, _cream),
    ],
    ToyMuffler.teddy: [
      _oval(-27, -26, 14, 14, 0xFFA8733F),
      _oval(27, -26, 14, 14, 0xFFA8733F),
      _oval(-27, -26, 7, 7, 0xFFE2BC88),
      _oval(27, -26, 7, 7, 0xFFE2BC88),
      _oval(0, 5, 39, 36, 0xFFA8733F),
      _oval(0, 19, 19, 15, 0xFFE2BC88),
      // Asleep, as the room is not heard.
      _line('M-23 -1 Q-17 5 -11 -1 M11 -1 Q17 5 23 -1', _black, 3.5),
      _oval(0, 12, 6, 4.5, _black),
      _line('M0 15 V20 Q-4 25 -8 22 M0 20 Q4 25 8 22', _black, 2.5),
    ],
    ToyMuffler.duck: [
      _fill('M-22 40 Q-46 36 -45 6 Q-45 -2 -38 2 Q-26 12 -10 8 L16 0 '
          'Q36 6 36 20 Q36 40 14 40 Z', 0xFFFFD25A),
      _oval(13, -17, 22, 22, 0xFFFFD25A),
      _fill('M31 -22 Q47 -23 47 -15 Q45 -7 30 -9 Z', 0xFFE8792B),
      _oval(18, -22, 4, 4, _black),
      _fill('M-22 17 Q-4 10 12 19 Q6 34 -10 31 Q-21 28 -22 17 Z', 0xFFE0A21B),
    ],
  };

  static const _pillow =
      'M-38 -30 Q0 -22 38 -30 Q31 0 38 30 Q0 22 -38 30 Q-31 0 -38 -30 Z';

  static final _ballShine = toyPath('M-17 -9 Q-12 -20 0 -20');
  static final _wheels = toyPath('M-27 -24 h8 v14 h-8 z M19 -24 h8 v14 h-8 z '
      'M-27 12 h8 v14 h-8 z M19 12 h8 v14 h-8 z');
  static final _windscreen =
      toyPath('M-15 -20 Q0 -28 15 -20 L13 -14 Q0 -19 -13 -14 Z');

  /// A disc with eight blunt rays, far enough apart for the disc to show
  /// between them.
  static final sun = () {
    final p = Path()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 20));
    final ray = Path()
      ..addRRect(RRect.fromRectAndRadius(
          const Rect.fromLTRB(12, -4, 29.5, 4), const Radius.circular(4)));
    for (var i = 0; i < 8; i++) {
      p.addPath(ray, Offset.zero,
          matrix4: Matrix4.rotationZ(i * math.pi / 4).storage);
    }
    return p;
  }();
  static final flower = () {
    final p = Path()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 18));
    for (var i = 0; i < 6; i++) {
      p.addOval(Rect.fromCircle(
          center: Offset.fromDirection(-math.pi / 2 + i * math.pi / 3, 18.5),
          radius: 11.5));
    }
    return p;
  }();

  /// To be stroked as wide as [_starRound] as well, which rounds its points.
  static final star = Path()
    ..addPolygon([
      for (var i = 0; i < 10; i++)
        Offset.fromDirection(
            -math.pi / 2 + i * math.pi / 5, i.isEven ? 26.5 : 17),
    ], true);
  static const _starRound = 6.0;
  static final cloud = toyPath('M-22 20 Q-35 20 -35 8 Q-35 -3 -24 -4 '
      'Q-22 -16 -10 -15 Q-3 -26 9 -21 Q18 -17 19 -8 Q35 -8 35 6 Q35 20 21 20 Z');

  /// Where the windscreen of the car is, from the middle of the cap.
  @visibleForTesting
  static Rect carWindscreen(bool standing) {
    final r = _windscreen.getBounds();
    return standing ? r : Rect.fromLTRB(-r.bottom, r.left, -r.top, r.right);
  }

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
    void body(Path path, Color c, {double round = 0}) {
      canvas
        ..save()
        ..translate(0, 3);
      paintShapes(canvas, [
        (path: path, color: edge, stroke: 0),
        if (round > 0) (path: path, color: edge, stroke: round),
      ]);
      canvas.restore();
      paintShapes(canvas, [
        (path: path, color: c, stroke: 0),
        if (round > 0) (path: path, color: c, stroke: round),
      ]);
    }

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
      case ToyKnob.sun:
        body(sun, color);
      case ToyKnob.flower:
        body(flower, color);
      case ToyKnob.star:
        body(star, color, round: _starRound);
      case ToyKnob.cloud:
        body(cloud, color);
    }
  }

  /// Where the middle of the number is, from the middle of the cap, and how
  /// much width it has there. On the car that is the roof, behind the
  /// windscreen, whichever way the car points.
  static ({Offset at, double room}) capLabel(ToyKnob knob, bool standing) =>
      switch (knob) {
        ToyKnob.car when standing => (at: const Offset(0, 9), room: 36),
        ToyKnob.car => (at: const Offset(-10.5, 0), room: 41),
        ToyKnob.ball => (at: Offset.zero, room: 46),
        ToyKnob.sun => (at: Offset.zero, room: 37),
        ToyKnob.flower => (at: Offset.zero, room: 42),
        ToyKnob.star => (at: const Offset(0, 2), room: 36),
        ToyKnob.cloud => (at: const Offset(0, 3), room: 52),
        ToyKnob.block || ToyKnob.brick => (at: Offset.zero, room: 58),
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
  SpeakerHoles(this.pattern, this.radius)
      : rings = _rings(pattern, radius),
        centre = _centre(pattern, radius);

  final ToySpeaker pattern;
  final double radius;
  final List<Path> rings;

  /// The hole in the middle, which glows while the room is heard, however
  /// quiet it is.
  final Path centre;

  double get step => radius / 5.4;

  /// How many rings light up at [level] (0..1).
  static int litRings(double level) =>
      level.isFinite ? (level * 5.6 - 0.6).floor().clamp(0, 4) : 0;

  /// Part of the pattern, so in the shape its holes have.
  static Path _centre(ToySpeaker pattern, double radius) {
    final step = radius / 5.4;
    Rect around(double part) => Rect.fromCircle(
        center: Offset.zero, radius: math.max(2.6, step * part));
    switch (pattern) {
      case ToySpeaker.dots:
        return Path()..addOval(around(0.36));
      case ToySpeaker.swirl:
        return Path()..addOval(around(0.42));
      case ToySpeaker.sun || ToySpeaker.rings:
        return Path()..addOval(around(0.5));
      case ToySpeaker.grid:
        return Path()..addRect(around(0.3));
      case ToySpeaker.honeycomb:
        return _cell(step);
      case ToySpeaker.slots:
        final t = step * 0.26;
        return Path()
          ..addRRect(RRect.fromLTRBR(
              -step * 1.2, -t, step * 1.2, t, Radius.circular(t)));
      case ToySpeaker.waves:
        // One whole wave.
        return _wave(1.2, step);
    }
  }

  static Path _cell(double step) => Path()
    ..addPolygon([
      for (var c = 0; c < 6; c++)
        Offset.fromDirection(math.pi / 6 + c * math.pi / 3, step * 0.58),
    ], true);

  /// A slot in waves, [half] steps to either side.
  static Path _wave(double half, double step) {
    const points = 36, t = 0.23;
    double y(double x) => 0.34 * math.sin(x * 2 * math.pi / 2.4);
    final xs = [
      for (var k = 0; k <= points; k++) half * (2 * k / points - 1),
    ];
    return Path()
      ..addPolygon([
        for (final x in xs) Offset(x, y(x) - t) * step,
        for (final x in xs.reversed) Offset(x, y(x) + t) * step,
      ], true);
  }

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
      case ToySpeaker.rings:
        for (var r = 1; r <= 4; r++) {
          final t = step * 0.22;
          ring(r)
            ..fillType = PathFillType.evenOdd
            ..addOval(Rect.fromCircle(
                center: Offset.zero, radius: r * step + t))
            ..addOval(Rect.fromCircle(
                center: Offset.zero, radius: r * step - t));
        }
      case ToySpeaker.swirl:
        for (var arm = 0; arm < 6; arm++) {
          for (var i = 0; i < 7; i++) {
            final d = 1.05 + i * 0.55;
            ring(d).addOval(Rect.fromCircle(
                center: Offset.fromDirection(
                    math.pi * arm / 3 + d * 0.62, d * step),
                radius: step * (0.12 + d * 0.065)));
          }
        }
      case ToySpeaker.honeycomb:
        for (var q = -3; q <= 3; q++) {
          for (var r = -3; r <= 3; r++) {
            if ((q + r).abs() > 3 || (q == 0 && r == 0)) continue;
            final at = Offset(q + r / 2, r * math.sqrt(3) / 2) * 1.32;
            ring(at.distance).addPath(_cell(step), at * step);
          }
        }
      case ToySpeaker.waves:
        for (var i = -3; i <= 3; i++) {
          final y = i * 1.2;
          final half = math.sqrt(4.5 * 4.5 - math.pow(y.abs() + 0.3, 2));
          ring(i.abs() + 1).addPath(_wave(half, step), Offset(0, y * step));
        }
    }
    return rings;
  }
}
