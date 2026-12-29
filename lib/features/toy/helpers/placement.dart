import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Two fingers never keep quite level: a small turn does not count.
double steadyTurn(double rotation) {
  const slack = 0.12;
  return rotation.abs() < slack ? 0 : rotation - slack * rotation.sign;
}

/// Where something lies that fingers can move, zoom and turn. The middle of
/// what it lies on is the origin.
@immutable
class Placement {
  const Placement({this.at = Offset.zero, this.scale = 1, this.turn = 0});

  final Offset at;
  final double scale;
  final double turn;

  /// Moved [by], and zoomed and turned so that what is under the fingers
  /// [around] stays there. No smaller than [least], no larger than [most], and
  /// never further away than [reach] to any side.
  Placement changed({
    Offset around = Offset.zero,
    Offset by = Offset.zero,
    double? scale,
    double? turn,
    required double least,
    required double most,
    required double Function(double scale) reach,
  }) {
    final next = (scale ?? this.scale).clamp(least, most);
    final to = turn ?? this.turn, angle = to - this.turn;
    final d = (at + by - around) * (next / this.scale);
    final c = math.cos(angle), s = math.sin(angle);
    final moved = around + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
    if (!moved.isFinite || !next.isFinite || !to.isFinite) return this;
    final far = reach(next);
    return Placement(
      at: Offset(moved.dx.clamp(-far, far), moved.dy.clamp(-far, far)),
      scale: next,
      turn: to,
    );
  }

  /// From what it lies on to its own coordinates.
  Offset inside(Offset p) {
    final d = (p - at) / scale, c = math.cos(-turn), s = math.sin(-turn);
    return Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
  }

  void apply(Canvas canvas) => canvas
    ..translate(at.dx, at.dy)
    ..rotate(turn)
    ..scale(scale);
}
