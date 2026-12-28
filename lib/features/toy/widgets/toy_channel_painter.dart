import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/helpers/audio_level_meter.dart';
import '../helpers/cover_picture.dart' show kCoverReach;
import '../models/channel_dress.dart';
import '../models/channel_geometry.dart';
import '../models/channel_mood.dart';
import '../models/channel_palette.dart';
import 'toy_channel_art.dart';
import 'toy_channel_motion.dart';

/// The last minute as [count] bars of 0..1, newest at the right. While less
/// than a minute has been heard the left side stays empty. For [total] see
/// [levelBars].
List<double> soundBars(List<double> history, int count, {int total = 0}) => [
      for (final v in levelBars(history, count, total: total))
        // Whole steps, so that a flicker nobody can see does not repaint.
        ((v ?? 0) * 50).round() / 50,
    ];

/// The moulded body with everything that only shows something: plug, speaker,
/// battery and sound bars. Paints a little outside its size (the cable).
class ToyChannelPainter extends CustomPainter {
  ToyChannelPainter({
    required this.geometry,
    required this.palette,
    required this.dress,
    required this.mood,
    required this.bars,
    required this.threshold,
    required this.holes,
    required this.motion,
    this.covered = false,
    this.picture,
    this.cover,
    this.coverFailed = false,
    this.wired = false,
  }) : super(repaint: motion);

  final ChannelGeometry geometry;
  final ChannelPalette palette;
  final ChannelDress dress;
  final ChannelMood mood;
  final List<double> bars;
  final double threshold;
  final SpeakerHoles? holes;
  final ChannelMotion motion;

  /// A cable to the picture of this room goes on from the edge. Otherwise it
  /// bends over the edge and goes behind the channel.
  final bool wired;

  /// The sticker, when it is a picture and once it is open.
  final ui.Image? picture;

  /// What is stuffed into the speaker, when that is a picture and once it is
  /// open. Until then nothing is, unless it [coverFailed].
  final ui.Image? cover;
  final bool coverFailed;

  /// The menu lies over the readings: what would stick out from under it is
  /// left out.
  final bool covered;

  int get _litRings => SpeakerHoles.litRings(mood.level);

  /// The cone jumps with the level, in steps too small to see.
  double get _pulse =>
      mood.isHushed ? 1 : 1 + (mood.level * 20).round() / 20 * 0.07;

  @override
  void paint(Canvas canvas, Size size) {
    if (geometry.size.isEmpty) return;
    _paintCableBehind(canvas);
    if (geometry.hasHandle) _paintHandle(canvas);
    _paintBody(canvas);
    _paintPlug(canvas);
    if (geometry.speaker != null && holes != null) _paintSpeaker(canvas);
    if (mood.lowBattery != null && !covered) _paintBattery(canvas);
    if (geometry.bars != null && !mood.resting && !covered) {
      _paintBars(canvas);
    }
  }

  void _paintHandle(Canvas canvas) {
    final w = geometry.size.width, foot = geometry.body.top + 10;
    final path = Path()
      ..moveTo(74, foot)
      ..lineTo(74, 34)
      ..quadraticBezierTo(74, 12, 96, 12)
      ..lineTo(w - 96, 12)
      ..quadraticBezierTo(w - 74, 12, w - 74, 34)
      ..lineTo(w - 74, foot);
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
        path,
        paint
          ..color = ToyColors.black
          ..strokeWidth = 22);
    canvas.drawPath(
        path,
        paint
          ..color = ToyColors.cream
          ..strokeWidth = 13);
  }

  void _paintBody(Canvas canvas) {
    final b = geometry.body, paint = Paint();
    void layer(double top, double bottom, Color color) => canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(b.left, b.top + top, b.right,
              math.max(b.top + top, b.bottom - bottom)),
          Radius.circular(geometry.bodyRadius),
        ),
        paint..color = color);
    layer(0, 0, palette.dark);
    layer(0, 6, palette.light);
    layer(4, 6, palette.base);

    // A lost channel hangs by one screw.
    final lost = mood.state == ChannelState.lost;
    for (final screw in lost ? geometry.screws.take(1) : geometry.screws) {
      canvas.drawCircle(screw, 4, paint..color = palette.dark);
    }
  }

  void _paintPlug(Canvas canvas) {
    final paint = Paint();
    final at = geometry.plug;
    canvas.drawCircle(
        at, geometry.plugRadius, paint..color = palette.dark);
    canvas.drawCircle(at, geometry.standing ? 7 : 6,
        paint..color = ToyColors.black);

    canvas.save();
    _toPlug(canvas);
    if (ChannelMotion.isPlugged(mood)) {
      final lift = -motion.plugDrop;
      if (wired) {
        // Straight to the edge, where the cable to the picture goes on.
        canvas.drawLine(Offset(0, -8 - lift), Offset(0, -_edge - 1), _cable);
      } else {
        final side = _loopSide;
        canvas.save();
        // Only the half that comes over the edge; the other one is behind.
        canvas.clipRect(Rect.fromLTRB(side > 0 ? -60 : side * 0.48, -120,
            side > 0 ? side * 0.48 : 60, 60));
        canvas.drawPath(
            ToyArt.cableLoop(_edge, side: side, lift: math.max(0, lift)),
            _cable);
        canvas.restore();
      }
      canvas.translate(0, -lift);
      paintShapes(canvas, ToyArt.plugIn);
    } else {
      final swing = motion.loosePlug;
      canvas.translate(-12, -_edge - 4);
      canvas.rotate(swing.angle);
      canvas.translate(swing.dx, swing.dy);
      paintShapes(canvas, ToyArt.looseCable);
      canvas.translate(-6, 32);
      canvas.rotate(10 * math.pi / 180);
      paintShapes(canvas, ToyArt.looseHead);
    }
    canvas.restore();
  }

  static final _cable = Paint()
    ..color = ToyArt.cable
    ..style = PaintingStyle.stroke
    ..strokeWidth = ToyArt.cableWidth
    ..strokeCap = StrokeCap.round;

  /// To the socket, with up being where the cable leaves.
  void _toPlug(Canvas canvas) {
    canvas.translate(geometry.plug.dx, geometry.plug.dy);
    if (!geometry.standing) canvas.rotate(-math.pi / 2);
    canvas.scale(geometry.plugScale);
  }

  /// From the socket to the edge the cable goes over.
  double get _edge =>
      (geometry.standing
          ? geometry.plug.dy - geometry.body.top
          : geometry.plug.dx - geometry.body.left) /
      geometry.plugScale;

  /// Which way the cable bends, and how far: to where the edge is straight. On
  /// a lying channel it hangs down.
  double get _loopSide {
    if (!geometry.standing) return -27;
    final right = geometry.body.right - geometry.bodyRadius;
    return geometry.plug.dx + 30 < right ? 28 : -24;
  }

  /// No cable ends in the air: they all come from behind the channel.
  void _paintCableBehind(Canvas canvas) {
    final plugged = ChannelMotion.isPlugged(mood);
    if (plugged && wired) return;
    canvas.save();
    _toPlug(canvas);
    canvas.drawPath(
      plugged
          ? ToyArt.cableLoop(_edge,
              side: _loopSide, lift: math.max(0, -motion.plugDrop))
          : ToyArt.looseLoop(_edge),
      _cable,
    );
    canvas.restore();
  }

  void _paintSpeaker(Canvas canvas) {
    final centre = geometry.speaker!.center;
    final r = geometry.speaker!.width / 2;
    final paint = Paint();
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.drawCircle(Offset.zero, r, paint..color = palette.dark);

    if (mood.state == ChannelState.silent) {
      _paintLooseCone(canvas, r);
    } else if (mood.resting) {
      _paintSleepingSpeaker(canvas, r);
    } else {
      final lit = _litRings;
      canvas.save();
      canvas.scale(_pulse);
      for (var i = 0; i < holes!.rings.length; i++) {
        canvas.drawPath(
          holes!.rings[i],
          paint..color = i < lit ? palette.lit : palette.unlit,
        );
      }
      canvas.restore();
      if (mood.isLive) {
        canvas.drawPath(
          holes!.centre,
          paint..color = palette.lit.withValues(alpha: motion.breath),
        );
        final ripple = motion.ripple;
        if (ripple != null) {
          canvas.drawCircle(
            Offset.zero,
            r * ripple.scale,
            Paint()
              ..color = palette.lit.withValues(alpha: ripple.opacity)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5 * ripple.scale,
          );
        }
      }
    }

    if (mood.isHushed) {
      final unit = r / 73, pose = motion.muffler;
      canvas.save();
      if (cover case final cover?) {
        canvas.translate(pose.dx * 1.32 * unit, pose.dy * 1.32 * unit);
        canvas.scale(pose.scaleX, pose.scaleY);
        canvas.drawImageRect(
          cover,
          Offset.zero & Size(cover.width.toDouble(), cover.height.toDouble()),
          Rect.fromCircle(center: Offset.zero, radius: r * kCoverReach),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      canvas.translate(-6 * unit, 4 * unit);
      canvas.scale(1.32 * unit);
      canvas.rotate(-6 * math.pi / 180);
      canvas.translate(pose.dx, pose.dy);
      canvas.scale(pose.scaleX, pose.scaleY);
      if (dress.cover == null || coverFailed) {
        paintShapes(canvas, ToyArt.mufflers[dress.muffler] ?? const []);
      }
      canvas.restore();
    }

    final emoji = dress.emoji, picture = this.picture;
    if (emoji != null || picture != null) {
      canvas.translate(r * 0.74, r * 0.74);
      if (!geometry.standing || geometry.tight) canvas.scale(0.75);
      canvas.rotate(-10 * math.pi / 180);
      const radius = ToyArt.stickerRadius;
      canvas.drawCircle(const Offset(1.5, 2.5), radius,
          paint..color = ToyColors.black.withValues(alpha: 0.35));
      canvas.drawCircle(
          Offset.zero, radius, paint..color = const Color(0xFFFFFFFF));
      if (picture != null) {
        final all = Rect.fromCircle(center: Offset.zero, radius: radius - 1.5);
        canvas
          ..clipPath(Path()..addOval(all))
          ..drawImageRect(
            picture,
            Offset.zero &
                Size(picture.width.toDouble(), picture.height.toDouble()),
            all,
            Paint()..filterQuality = FilterQuality.medium,
          );
      } else {
        paintEmoji(canvas, emoji!, 21);
      }
    }
    canvas.restore();
  }

  /// Connected but silent: the cone hangs out on its spring.
  void _paintLooseCone(Canvas canvas, double r) {
    final paint = Paint();
    canvas.drawCircle(Offset.zero, r * 0.86, paint..color = ToyColors.black);
    canvas.save();
    canvas.rotate(motion.looseCone);
    final spring = Path()..moveTo(0, -r * 0.3);
    for (final (x, y) in const [
      (0.16, -0.2),
      (-0.14, -0.08),
      (0.16, 0.04),
      (-0.14, 0.16),
      (0.14, 0.28),
      (0.0, 0.4),
    ]) {
      spring.lineTo(r * x, r * y);
    }
    canvas.drawPath(
        spring,
        Paint()
          ..color = const Color(0xFFB9B2A2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeJoin = StrokeJoin.round);
    canvas.translate(0, r * 0.62);
    canvas.rotate(-8 * math.pi / 180);
    Rect oval(double w, double h) => Rect.fromCenter(
        center: Offset.zero, width: 2 * r * w, height: 2 * r * h);
    canvas.drawOval(oval(0.62, 0.4), paint..color = palette.light);
    canvas.drawOval(oval(0.46, 0.28), paint..color = palette.dark);
    canvas.drawCircle(Offset.zero, 6, paint..color = ToyColors.black);
    canvas.restore();
  }

  /// Battery saver: the meter rests behind a closed eye.
  void _paintSleepingSpeaker(Canvas canvas, double r) {
    canvas.drawCircle(Offset.zero, r * 0.8, Paint()..color = palette.light);
    final lid = Path()
      ..moveTo(-r * 0.42, 0)
      ..quadraticBezierTo(0, r * 0.4, r * 0.42, 0);
    for (final (x, y, dx, dy) in const [
      (-0.34, 0.2, -0.1, 0.13),
      (0.0, 0.24, 0.0, 0.17),
      (0.34, 0.2, 0.1, 0.13),
    ]) {
      lid
        ..moveTo(r * x, r * y)
        ..relativeLineTo(r * dx, r * dy);
    }
    canvas.drawPath(
        lid,
        Paint()
          ..color = palette.dark
          ..style = PaintingStyle.stroke
          ..strokeWidth = (r * 5 / 73).clamp(3, 5)
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(
        Offset(0, -r * 0.45),
        (r * 4 / 73).clamp(2.5, 4),
        Paint()..color = palette.keyInk);
  }

  void _paintBattery(Canvas canvas) {
    final pose = motion.battery;
    canvas.save();
    canvas.translate(geometry.batteryAt.dx, geometry.batteryAt.dy);
    canvas.scale(geometry.batteryScale);
    paintShapes(canvas, ToyArt.batteryBay);
    canvas.translate(pose.dx, pose.dy);
    canvas.rotate(pose.angle);
    paintShapes(canvas, ToyArt.battery);
    canvas.restore();
  }

  void _paintBars(Canvas canvas) {
    final area = geometry.bars!, paint = Paint();
    if (bars.isEmpty) return;
    final step = area.width / bars.length;
    for (var i = 0; i < bars.length; i++) {
      final height = math.max(4.0, bars[i] * area.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            area.left + i * step + 1.5,
            area.bottom - height,
            area.left + math.max(i * step + 2, (i + 1) * step - 1.5),
            area.bottom,
          ),
          const Radius.circular(2.5),
        ),
        paint..color = bars[i] > threshold ? palette.ink : palette.dark,
      );
    }
  }

  @override
  bool shouldRepaint(ToyChannelPainter old) =>
      geometry != old.geometry ||
      palette != old.palette ||
      dress != old.dress ||
      picture != old.picture ||
      cover != old.cover ||
      coverFailed != old.coverFailed ||
      wired != old.wired ||
      holes != old.holes ||
      motion != old.motion ||
      threshold != old.threshold ||
      covered != old.covered ||
      mood.state != old.mood.state ||
      mood.muted != old.mood.muted ||
      mood.resting != old.mood.resting ||
      (mood.lowBattery == null) != (old.mood.lowBattery == null) ||
      _litRings != old._litRings ||
      _pulse != old._pulse ||
      !listEquals(bars, old.bars);
}
