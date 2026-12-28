import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/monitoring/widgets/zoom_surface.dart';

/// The zooming picture without a frame or buttons of its own, as the full
/// screen uses it.
void main() {
  late VideoView kept;
  late List<VideoView> reported;
  late ZoomHandle zoom;

  setUp(() {
    kept = VideoView.whole;
    reported = [];
  });

  Future<void> pump(
    WidgetTester t, {
    Size size = const Size(640, 360),
    double reach = kPinchReach,
    bool still = false,
  }) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: StatefulBuilder(
            builder: (context, setState) => Center(
              child: SizedBox.fromSize(
                size: size,
                child: ClipRect(
                  child: ZoomSurface(
                    view: kept,
                    reach: reach,
                    onViewChanged: (v) {
                      reported.add(v);
                      setState(() => kept = v);
                    },
                    builder: (context, handle, picture) {
                      zoom = handle;
                      return picture;
                    },
                    child: const ColoredBox(
                        key: Key('pic'), color: Colors.teal),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double drawnScale() => (find
          .ancestor(
              of: find.byKey(const Key('pic')), matching: find.byType(Transform))
          .evaluate()
          .first
          .widget as Transform)
      .transform
      .storage[0];

  for (final size in const [
    Size(160, 90),
    Size(292, 164),
    Size(644, 362),
    Size(980, 551),
    Size(300, 300),
    Size(200, 700),
  ]) {
    group('$size', () {
      testWidgets('fills its size', (t) async {
        await pump(t, size: size);
        expect(t.getSize(find.byKey(const Key('pic'))), size);
        expect(drawnScale(), 1);
      });

      testWidgets('pinches around the fingers', (t) async {
        await pump(t, size: size);
        final frame = t.getRect(find.byType(ZoomSurface));
        final at = frame.topLeft + Offset(size.width / 4, size.height / 4);
        final a = await t.startGesture(at - const Offset(12, 0), pointer: 1);
        final b = await t.startGesture(at + const Offset(12, 0), pointer: 2);
        for (var i = 0; i < 6; i++) {
          await a.moveBy(const Offset(-3, 0));
          await b.moveBy(const Offset(3, 0));
          await t.pump(const Duration(milliseconds: 8));
        }
        await a.up();
        await b.up();
        await t.pumpAndSettle();
        expect(kept.scale, closeTo(2.5, 0.01));
        expect(drawnScale(), kept.scale);
        // The point between the fingers did not move.
        final shownAt = kept.centerX + (0.25 - 0.5) / kept.scale;
        expect(shownAt, closeTo(0.25, 0.01));
      });

      testWidgets('double-tap zooms to the spot, and back', (t) async {
        await pump(t, size: size);
        final frame = t.getRect(find.byType(ZoomSurface));
        final at = frame.topLeft + Offset(size.width * 0.75, size.height / 2);
        for (final want in [kDoubleTapZoom, 1.0]) {
          await t.tapAt(at);
          await t.pump(const Duration(milliseconds: 80));
          await t.tapAt(at);
          await t.pumpAndSettle();
          expect(kept.scale, want);
          if (want > 1) expect(kept.centerX, greaterThan(0.6));
        }
      });
    });
  }

  testWidgets('no size at all is survived', (t) async {
    await pump(t, size: Size.zero);
    zoom.stepIn();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(kept.scale, 1.5);
  });

  group('the handle', () {
    testWidgets('steps in and out and shows all', (t) async {
      await pump(t);
      expect(zoom.canZoomIn, isTrue);
      expect(zoom.canZoomOut, isFalse);
      zoom.stepIn();
      // Buttons can already show where the glide is going.
      expect(zoom.heading.scale, 1.5);
      await t.pump(const Duration(milliseconds: 60));
      expect(zoom.shown.scale, lessThan(1.5));
      zoom.stepIn();
      await t.pumpAndSettle();
      expect(zoom.shown.scale, closeTo(2.25, 1e-9));
      expect(zoom.canZoomOut, isTrue);
      zoom.stepOut();
      await t.pumpAndSettle();
      expect(kept.scale, closeTo(1.5, 1e-9));
      zoom.showAll();
      await t.pumpAndSettle();
      expect(kept, VideoView.whole);
      expect(reported.length, 4, reason: 'one report per finished change');
    });

    testWidgets('stops at the closest zoom', (t) async {
      await pump(t);
      for (var i = 0; i < 8; i++) {
        zoom.stepIn();
      }
      await t.pumpAndSettle();
      expect(kept.scale, kMaxVideoZoom);
      expect(zoom.canZoomIn, isFalse);
    });

    testWidgets('holding zooms until released and reports once', (t) async {
      await pump(t);
      zoom.startZoomIn();
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(zoom.shown.scale, greaterThan(1.8));
      expect(reported, isEmpty);
      zoom.stopZoom();
      expect(reported, [zoom.shown]);
      zoom.startZoomOut();
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      zoom.stopZoom();
      zoom.stopZoom(); // a cancelled press may end twice
      expect(kept, VideoView.whole);
      expect(reported.length, 2);
    });

    testWidgets('jumps instead of gliding when animations are off', (t) async {
      await pump(t, still: true);
      zoom.stepIn();
      await t.pump();
      expect(drawnScale(), 1.5);
      expect(t.binding.transientCallbackCount, 0);
    });

    testWidgets('leaves no timer behind when removed mid-hold', (t) async {
      await pump(t);
      zoom.startZoomIn();
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the reach beside the picture is up to the owner', (t) async {
    Future<double> pinchFromBeside(double reach) async {
      kept = VideoView.whole;
      await t.pumpWidget(const SizedBox());
      await pump(t, reach: reach);
      final frame = t.getRect(find.byType(ZoomSurface));
      final a = await t.startGesture(
          frame.centerRight - const Offset(30, 0), pointer: 1);
      final b = await t.startGesture(
          frame.centerRight + const Offset(20, 0), pointer: 2);
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(-8, 0));
        await t.pump(const Duration(milliseconds: 8));
      }
      await a.up();
      await b.up();
      await t.pumpAndSettle();
      return kept.scale;
    }

    expect(await pinchFromBeside(kPinchReach), greaterThan(1.5));
    expect(await pinchFromBeside(10), 1);
  });

  testWidgets('a view remembered elsewhere is taken over', (t) async {
    await pump(t);
    kept = const VideoView(scale: 3, centerX: 0.3, centerY: 0.6);
    await pump(t);
    expect(drawnScale(), 3);
    expect(zoom.shown, kept);
  });

  testWidgets('the wheel zooms without a page around it', (t) async {
    await pump(t);
    final mouse = TestPointer(9, PointerDeviceKind.mouse)
      ..hover(t.getCenter(find.byType(ZoomSurface)));
    await t.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    await t.pumpAndSettle();
    expect(kept.scale, greaterThan(1.3));
  });
}
