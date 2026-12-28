import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';

/// Where a point of the picture (0..1) lands in the frame (0..1).
double _onScreen(double content, double center, double scale) =>
    0.5 + (content - center) * scale;

void main() {
  test('zooming keeps the point under the fingers where it is', () {
    const start = VideoView(scale: 2, centerX: 0.5, centerY: 0.5);
    final zoomed = start.zoomedTo(3, focalX: 0.6, focalY: 0.4);
    // The picture point that was at 0.6/0.4 of the frame.
    final px = 0.5 + 0.1 / 2, py = 0.5 - 0.1 / 2;
    expect(_onScreen(px, zoomed.centerX, zoomed.scale), closeTo(0.6, 1e-9));
    expect(_onScreen(py, zoomed.centerY, zoomed.scale), closeTo(0.4, 1e-9));
  });

  test('zooming without a focal point keeps the middle in the middle', () {
    const start = VideoView(scale: 2, centerX: 0.6, centerY: 0.4);
    final zoomed = start.zoomedTo(4);
    expect(zoomed.centerX, closeTo(0.6, 1e-9));
    expect(zoomed.centerY, closeTo(0.4, 1e-9));
  });

  test('the picture can never leave its frame', () {
    final v = const VideoView(scale: 2).pannedBy(9, -9);
    expect(v.centerX, 0.25);
    expect(v.centerY, 0.75);
    // Zooming out near an edge pulls the view back inside.
    final out = const VideoView(scale: 4, centerX: 0.125, centerY: 0.125)
        .zoomedTo(1.25);
    expect(out.centerX, greaterThanOrEqualTo(0.4));
    expect(const VideoView().pannedBy(0.5, 0.5), VideoView.whole);
  });

  test('scale stays within limits, and barely zoomed means the whole picture',
      () {
    expect(VideoView.whole.zoomedTo(99).scale, kMaxVideoZoom);
    expect(const VideoView(scale: 2, centerX: 0.3).zoomedTo(0.2),
        VideoView.whole);
    expect(const VideoView(scale: 2, centerX: 0.3).zoomedTo(1.01),
        VideoView.whole);
  });

  test('canPan is false at 1x and towards an edge already reached', () {
    expect(VideoView.whole.canPan(0, 10), isFalse);
    const top = VideoView(scale: 2, centerX: 0.5, centerY: 0.25);
    // Dragging down would show what is above the top edge: nothing.
    expect(top.canPan(0, 10), isFalse);
    expect(top.canPan(0, -10), isTrue);
    expect(top.canPan(10, 0), isTrue);
    // Judged by the main direction of the drag, not by a stray pixel.
    expect(top.canPan(1, 10), isFalse);
  });

  test('the matrix puts the centre in the middle of a frame of any size', () {
    const v = VideoView(scale: 2.5, centerX: 0.3, centerY: 0.6);
    for (final size in const [Size(290, 163), Size(800, 450)]) {
      final p = MatrixUtils.transformPoint(
        v.toMatrix(size),
        Offset(0.3 * size.width, 0.6 * size.height),
      );
      expect(p.dx, closeTo(size.width / 2, 1e-6));
      expect(p.dy, closeTo(size.height / 2, 1e-6));
    }
  });

  test('round-trips through json', () {
    const v = VideoView(scale: 2.5, centerX: 0.3, centerY: 0.6);
    expect(VideoView.fromJson(v.toJson()), v);
  });

  test('damaged json reads as the whole picture or is pulled into range', () {
    for (final raw in [
      null,
      'x',
      <String, dynamic>{},
      {'scale': 'two', 'x': 0.5, 'y': 0.5},
      {'scale': double.nan, 'x': 0.5, 'y': 0.5},
      {'scale': 0.1, 'x': 0.5, 'y': 0.5},
    ]) {
      expect(VideoView.fromJson(raw), VideoView.whole, reason: '$raw');
    }
    final far = VideoView.fromJson({'scale': 40, 'x': -3, 'y': 'no'});
    expect(far.scale, kMaxVideoZoom);
    expect(far.centerX, closeTo(0.5 / kMaxVideoZoom, 1e-9));
    expect(far.centerY, 0.5);
  });
}
