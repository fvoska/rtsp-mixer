import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Matrix4, Size;

/// Closest the picture can be zoomed.
const kMaxVideoZoom = 5.0;

/// Below this the picture snaps back to the whole frame: a leftover 1.02x
/// crop looks like 1x but would still trap one-finger scrolling.
const _snapZoom = 1.03;

/// Which part of a camera's picture is shown: how far in, and around where.
///
/// The centre is a fraction of the picture (0..1), not pixels, so a remembered
/// view means the same thing on a phone, a tablet and after a rotation. Every
/// instance made by the methods below is in range: the picture always fills
/// its frame.
@immutable
class VideoView {
  final double scale;
  final double centerX;
  final double centerY;

  const VideoView({this.scale = 1, this.centerX = 0.5, this.centerY = 0.5});

  /// The uncropped picture.
  static const whole = VideoView();

  bool get isZoomed => scale > 1;

  static VideoView _inRange(double scale, double x, double y) {
    if (!scale.isFinite || scale < _snapZoom) return whole;
    final s = math.min(scale, kMaxVideoZoom);
    final half = 0.5 / s;
    double fit(double c) => c.isFinite ? c.clamp(half, 1 - half) : 0.5;
    return VideoView(scale: s, centerX: fit(x), centerY: fit(y));
  }

  /// Zooms to [newScale] while the point at [focalX], [focalY] (fractions of
  /// the frame) stays under the finger, as far as the edges allow.
  VideoView zoomedTo(double newScale,
      {double focalX = 0.5, double focalY = 0.5}) {
    if (!newScale.isFinite) return this;
    final s = newScale.clamp(1.0, kMaxVideoZoom);
    return _inRange(
      s,
      centerX + (focalX - 0.5) * (1 / scale - 1 / s),
      centerY + (focalY - 0.5) * (1 / scale - 1 / s),
    );
  }

  /// Moves the picture with a finger that travelled [dx], [dy] fractions of
  /// the frame.
  VideoView pannedBy(double dx, double dy) =>
      _inRange(scale, centerX - dx / scale, centerY - dy / scale);

  /// Whether a drag of [dx], [dy] would move the picture. False at an edge, so
  /// the page can take the drag and scroll instead.
  bool canPan(double dx, double dy) {
    if (!isZoomed) return false;
    final half = 0.5 / scale;
    const eps = 1e-3;
    bool room(double delta, double c) =>
        delta > 0 ? c > half + eps : c < 1 - half - eps;
    return dx.abs() > dy.abs() ? room(dx, centerX) : room(dy, centerY);
  }

  Matrix4 toMatrix(Size size) =>
      Matrix4.diagonal3Values(scale, scale, 1)
        ..setTranslationRaw(
          size.width * (0.5 - scale * centerX),
          size.height * (0.5 - scale * centerY),
          0,
        );

  Map<String, dynamic> toJson() => {'scale': scale, 'x': centerX, 'y': centerY};

  /// Tolerant: anything unreadable shows the whole picture, never an error.
  factory VideoView.fromJson(Object? raw) {
    if (raw is! Map) return whole;
    double number(Object? v, double fallback) =>
        v is num && v.isFinite ? v.toDouble() : fallback;
    return _inRange(
      number(raw['scale'], 1),
      number(raw['x'], 0.5),
      number(raw['y'], 0.5),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoView &&
      scale == other.scale &&
      centerX == other.centerX &&
      centerY == other.centerY;

  @override
  int get hashCode => Object.hash(scale, centerX, centerY);

  @override
  String toString() =>
      'VideoView(${scale.toStringAsFixed(2)}x at '
      '${centerX.toStringAsFixed(2)}, ${centerY.toStringAsFixed(2)})';
}
