import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/channel_contract.dart';
import '../models/channel_geometry.dart';
import '../models/monitor_layout.dart';

/// One cable between a channel and its own picture, on the whole monitor.
@immutable
class PictureWire {
  const PictureWire(this.room, this.points, {required this.scrolls});

  final int room;

  /// From the edge of the channel to the frame of the picture.
  final List<Offset> points;

  /// The picture moves with the channel; otherwise it stays while the channel
  /// scrolls, and the last points stay with it.
  final bool scrolls;
}

/// Which rooms are wired to their picture, and how. Only where nobody can take
/// it for the cable of another room: the picture stands right above the
/// channel, or it is the only one. [wired] says whether a room can be.
List<PictureWire> pictureWires(
  MonitorLayout layout, {
  required Set<int> pictures,
  required bool Function(int room) wired,
}) {
  final wires = <PictureWire>[];
  for (final spot in layout.rooms) {
    if (!pictures.contains(spot.room) || !wired(spot.room)) continue;
    final own = spot.picture;
    final Rect tile;
    final bool scrolls;
    if (own != null && own.kind == TileKind.picture) {
      tile = own.rect.shift(layout.desk.topLeft);
      scrolls = true;
    } else if (pictures.length == 1) {
      final only = layout.wall.where((t) => t.room == spot.room).firstOrNull;
      if (only == null) continue;
      tile = only.rect;
      scrolls = false;
    } else {
      continue;
    }
    final channel = spot.rect.shift(layout.desk.topLeft);
    final from =
        channel.topLeft + ChannelGeometry.cableLeaves(spot.form, channel.size);
    final points = _route(spot.form, channel, from, tile);
    if (points != null) {
      wires.add(PictureWire(spot.room, points, scrolls: scrolls));
    }
  }
  return wires;
}

List<Offset>? _route(
    ChannelForm form, Rect channel, Offset from, Rect tile) {
  bool above(double x) => x >= tile.left + 30 && x <= tile.right - 30;
  if (form == ChannelForm.strip || form == ChannelForm.radio) {
    return above(from.dx) ? [from, Offset(from.dx, tile.bottom)] : null;
  }
  // Up beside the channels: in the margin, or halfway between two columns.
  final lane = channel.left < 40 ? channel.left - 7 : channel.left - 11;
  final turn = Offset(lane, from.dy);
  if (above(lane)) return [from, turn, Offset(lane, tile.bottom)];
  final y = tile.center.dy;
  return [
    from,
    turn,
    Offset(lane, y),
    Offset(lane < tile.left ? tile.left : tile.right, y),
  ];
}

/// Draws [wires] over pictures and desk. Follows [scroll], so a cable stays on
/// its channel.
class PictureWirePainter extends CustomPainter {
  PictureWirePainter({
    required this.wires,
    required this.desk,
    required this.scroll,
  }) : super(repaint: scroll);

  final List<PictureWire> wires;
  final Rect desk;
  final ScrollController scroll;

  static const _groove = Color(0xFF5B4A42);

  double get _offset =>
      scroll.hasClients && scroll.position.hasPixels ? scroll.offset : 0;

  @override
  void paint(Canvas canvas, Size size) {
    for (final wire in wires) {
      final by = Offset(0, -_offset);
      final points = [
        for (final (i, p) in wire.points.indexed)
          if (wire.scrolls || i < 2) p + by else p,
      ];
      // The channel has gone under the picture that stays.
      if (!wire.scrolls && points.first.dy < desk.top + 4) continue;
      canvas.save();
      if (wire.scrolls) canvas.clipRect(desk);
      _paint(canvas, points);
      canvas.restore();
    }
  }

  void _paint(Canvas canvas, List<Offset> points) {
    const bend = 7.0;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      final at = points[i];
      final before = at - points[i - 1], after = points[i + 1] - at;
      final r = math.min(
          bend, math.min(before.distance, after.distance) / 2);
      if (r <= 0) continue;
      final into = at - before / before.distance * r;
      final out = at + after / after.distance * r;
      path
        ..lineTo(into.dx, into.dy)
        ..quadraticBezierTo(at.dx, at.dy, out.dx, out.dy);
    }
    final end = points.last;
    if (points.length == 2) {
      // Short and straight up: with a little slack.
      final from = points.first, way = end - from;
      path.cubicTo(from.dx + 7, from.dy + way.dy * 0.3, end.dx - 7,
          from.dy + way.dy * 0.7, end.dx, end.dy);
    } else {
      path.lineTo(end.dx, end.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = ToyColors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = points.length == 2 ? 6 : 5,
    );
    // The plug on the frame, as deep in it as the frame is wide.
    final last = end - points[points.length - 2];
    final level = last.dx.abs() > last.dy.abs();
    final into = level
        ? Offset(last.dx.sign * 3, 0)
        : Offset(0, last.dy.sign * 3);
    final across = level ? const Offset(0, 9) : const Offset(9, 0);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: end + into,
              width: level ? 14 : 18,
              height: level ? 18 : 14),
          const Radius.circular(5),
        ),
        Paint()..color = ToyColors.black,
      )
      ..drawLine(
        end + into - across,
        end + into + across,
        Paint()
          ..color = _groove
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(PictureWirePainter old) => true;
}
