import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/monitoring/providers/video_views_provider.dart';
import 'package:rtsp_mixer/features/monitoring/widgets/zoomable_picture.dart';

import '../../../support/logging.dart';

/// The picture sits in a scrolling page, exactly like the live view: that is
/// what made pinching and panning unreliable.
void main() {
  installAppLoggerTestIsolation();

  late StorageService storage;
  late ProviderContainer container;
  late ScrollController page;

  setUp(() => storage = StorageService.inMemory());

  Future<void> pump(WidgetTester tester, {List<String> ids = const ['cam']}) async {
    container = ProviderContainer(
      overrides: [storageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              controller: page,
              child: Column(
                children: [
                  const SizedBox(height: 150),
                  for (final id in ids)
                    SizedBox(
                      width: 290,
                      child: CameraPicture(
                        cameraId: id,
                        child: ColoredBox(key: Key('pic-$id'), color: Colors.teal),
                      ),
                    ),
                  const SizedBox(height: 1500),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  VideoView view([String id = 'cam']) =>
      container.read(videoViewsProvider)[id] ?? VideoView.whole;

  /// What is really on screen, read back from the transform.
  double shownScale([String id = 'cam']) => transformOf(id).transform.storage[0];

  Finder picture([String id = 'cam']) => find.byKey(ValueKey('picture-$id'));
  Offset middle(WidgetTester t, [String id = 'cam']) => t.getCenter(
        find.descendant(of: picture(id), matching: find.byType(AspectRatio)),
      );

  Future<void> pinch(
    WidgetTester t, {
    required double lead,
    required Offset dir,
    double by = 60,
  }) async {
    final c = middle(t);
    final a = await t.startGesture(c - dir * 10, pointer: 1);
    for (var moved = 0.0; moved < lead; moved += 4) {
      await a.moveBy(-dir * 4);
      await t.pump(const Duration(milliseconds: 8));
    }
    final b = await t.startGesture(c + dir * 10, pointer: 2);
    for (var i = 0; i < 12; i++) {
      await a.moveBy(-dir * (by / 12));
      await b.moveBy(dir * (by / 12));
      await t.pump(const Duration(milliseconds: 8));
    }
    await a.up();
    await b.up();
    await t.pumpAndSettle();
  }

  group('pinch', () {
    const dirs = {
      'vertical': Offset(0, 1),
      'horizontal': Offset(1, 0),
      'diagonal': Offset(0.7, 0.7),
    };
    for (final MapEntry(key: name, value: dir) in dirs.entries) {
      for (final lead in [0.0, 12.0, 24.0]) {
        testWidgets('$name works when the first finger moved $lead px early',
            (t) async {
          await pump(t);
          await pinch(t, lead: lead, dir: dir, by: 40);
          expect(view().scale, greaterThan(1.5));
          expect(shownScale(), closeTo(view().scale, 1e-6));
        });
      }
    }

    testWidgets('stops a page scroll the first finger had started', (t) async {
      await pump(t);
      page.jumpTo(40);
      await t.pump();
      final c = middle(t);
      final a = await t.startGesture(c, pointer: 1);
      for (var i = 0; i < 8; i++) {
        await a.moveBy(const Offset(0, -4));
        await t.pump(const Duration(milliseconds: 8));
      }
      final scrolled = page.offset;
      expect(scrolled, greaterThan(40), reason: 'the page has the finger');
      final b = await t.startGesture(c + const Offset(0, 20), pointer: 2);
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(0, -4));
        await b.moveBy(const Offset(0, 4));
        await t.pump(const Duration(milliseconds: 8));
      }
      expect(page.offset, scrolled);
      expect(shownScale(), greaterThan(1.5));
      await a.up();
      await b.up();
      await t.pumpAndSettle();
      expect(page.offset, scrolled);

      // And the page scrolls again afterwards.
      await t.dragFrom(Offset(c.dx, 450), const Offset(0, -100));
      await t.pumpAndSettle();
      expect(page.offset, greaterThan(scrolled));
    });

    testWidgets('works when the second finger lands just above the picture',
        (t) async {
      await pump(t);
      page.jumpTo(40);
      await t.pump();
      final frame = t.getRect(find.byType(AspectRatio));
      final a = await t.startGesture(
          Offset(frame.center.dx, frame.top + 30), pointer: 1);
      final b = await t.startGesture(
          Offset(frame.center.dx, frame.top - 20), pointer: 2);
      for (var i = 0; i < 12; i++) {
        await a.moveBy(const Offset(0, 4));
        await b.moveBy(const Offset(0, -4));
        await t.pump(const Duration(milliseconds: 8));
      }
      expect(shownScale(), greaterThan(1.8));
      expect(page.offset, closeTo(40, 1));
      await a.up();
      await b.up();
      await t.pumpAndSettle();
      expect(view().scale, greaterThan(1.8));
      expect(page.offset, closeTo(40, 1));
    });

    testWidgets('a finger left down after a pinch goes on moving the picture',
        (t) async {
      await pump(t);
      final c = middle(t);
      final a = await t.startGesture(c - const Offset(20, 0), pointer: 1);
      final b = await t.startGesture(c + const Offset(20, 0), pointer: 2);
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(-4, 0));
        await b.moveBy(const Offset(4, 0));
        await t.pump(const Duration(milliseconds: 8));
      }
      await b.up();
      await t.pump();
      final scale = view().scale, x = view().centerX;
      for (var i = 0; i < 6; i++) {
        await a.moveBy(const Offset(6, 0));
        await t.pump(const Duration(milliseconds: 8));
      }
      await a.up();
      await t.pumpAndSettle();
      expect(view().scale, scale);
      expect(view().centerX, lessThan(x - 0.02));
      expect(page.offset, 0);
    });

    testWidgets('being removed mid-pinch is harmless', (t) async {
      await pump(t);
      final c = middle(t);
      final a = await t.startGesture(c - const Offset(20, 0), pointer: 1);
      final b = await t.startGesture(c + const Offset(20, 0), pointer: 2);
      await b.moveBy(const Offset(20, 0));
      await t.pump();
      await t.pumpWidget(const SizedBox());
      await a.moveBy(const Offset(-20, 0));
      await a.up();
      await b.up();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('pinching back out returns to the whole picture', (t) async {
      await pump(t);
      container.read(videoViewsProvider.notifier).setView(
          'cam', const VideoView(scale: 1.6, centerX: 0.4, centerY: 0.4));
      await t.pumpAndSettle();
      final c = middle(t);
      final a = await t.startGesture(c - const Offset(70, 0), pointer: 1);
      final b = await t.startGesture(c + const Offset(70, 0), pointer: 2);
      for (var i = 0; i < 12; i++) {
        await a.moveBy(const Offset(4, 0));
        await b.moveBy(const Offset(-4, 0));
        await t.pump(const Duration(milliseconds: 8));
      }
      await a.up();
      await b.up();
      await t.pumpAndSettle();
      expect(view(), VideoView.whole);
    });
  });

  group('one finger', () {
    testWidgets('scrolls the page over a whole picture', (t) async {
      await pump(t);
      await t.dragFrom(middle(t), const Offset(0, -60));
      await t.pumpAndSettle();
      expect(page.offset, greaterThan(20));
      expect(view(), VideoView.whole);
    });

    testWidgets('moves a zoomed picture and leaves the page alone', (t) async {
      await pump(t);
      container
          .read(videoViewsProvider.notifier)
          .setView('cam', const VideoView(scale: 3));
      await t.pumpAndSettle();
      await t.timedDragFrom(middle(t), const Offset(0, -50),
          const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(page.offset, 0);
      expect(view().centerY, greaterThan(0.55));
      expect(view().scale, 3);
    });

    testWidgets('scrolls the page once the picture is at that edge', (t) async {
      await pump(t);
      container.read(videoViewsProvider.notifier).setView(
          'cam', const VideoView(scale: 2, centerX: 0.5, centerY: 0.75));
      await t.pumpAndSettle();
      await t.timedDragFrom(middle(t), const Offset(0, -60),
          const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(page.offset, greaterThan(20));
      expect(view().centerY, 0.75);
    });
  });

  testWidgets('double-tap zooms to the spot, and back', (t) async {
    await pump(t);
    final spot = middle(t) + const Offset(-72.5, 0); // a quarter in
    await t.tapAt(spot);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(spot);
    await t.pumpAndSettle();
    expect(view().scale, kDoubleTapZoom);
    expect(view().centerX, lessThan(0.4));
    expect(shownScale(), kDoubleTapZoom);

    await t.tapAt(spot);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(spot);
    await t.pumpAndSettle();
    expect(view(), VideoView.whole);
  });

  group('buttons', () {
    testWidgets('zoom around the middle, one step per tap', (t) async {
      await pump(t);
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      expect(view(), const VideoView(scale: 1.5));
      // Two quick taps count as two, even mid-animation.
      await t.tap(find.byTooltip('Zoom in'));
      await t.pump(const Duration(milliseconds: 30));
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      expect(view().scale, closeTo(1.5 * 1.5 * 1.5, 1e-9));
      await t.tap(find.byTooltip('Zoom out'));
      await t.pumpAndSettle();
      expect(view().scale, closeTo(2.25, 1e-9));
      expect(find.text('2.3×'), findsOneWidget);
    });

    testWidgets('holding zooms smoothly and saves once released', (t) async {
      await pump(t);
      final g = await t.startGesture(t.getCenter(find.byTooltip('Zoom in')));
      await t.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(shownScale(), greaterThan(1.8));
      expect(view(), VideoView.whole, reason: 'not saved while held');
      await g.up();
      await t.pumpAndSettle();
      expect(view().scale, greaterThan(1.8));
    });

    testWidgets('Show all appears only while zoomed', (t) async {
      await pump(t);
      expect(find.text('Show all'), findsNothing);
      expect(find.byKey(const ValueKey('picture-map')), findsNothing);
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('picture-map')), findsOneWidget);
      await t.tap(find.text('Show all'));
      await t.pumpAndSettle();
      expect(view(), VideoView.whole);
      expect(find.text('Show all'), findsNothing);
    });

    testWidgets('nothing covers the picture except the small map', (t) async {
      await pump(t);
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      final frame = t.getRect(find.descendant(
          of: picture(), matching: find.byType(AspectRatio)));
      for (final tip in ['Zoom in', 'Zoom out']) {
        expect(t.getRect(find.byTooltip(tip)).overlaps(frame), isFalse);
        expect(t.getSize(find.byTooltip(tip)).shortestSide,
            greaterThanOrEqualTo(48));
      }
    });
  });

  testWidgets('the mouse wheel zooms, and scrolls the page when it cannot',
      (t) async {
    await pump(t);
    final mouse = TestPointer(9, PointerDeviceKind.mouse)..hover(middle(t));
    await t.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    await t.pumpAndSettle();
    expect(view().scale, greaterThan(1.3));
    expect(page.offset, 0);
    await t.sendEventToBinding(mouse.scroll(const Offset(0, 400)));
    await t.pumpAndSettle();
    expect(view(), VideoView.whole);
    await t.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    await t.pumpAndSettle();
    expect(page.offset, greaterThan(0));
  });

  group('memory', () {
    testWidgets('each camera keeps its own view across an app restart',
        (t) async {
      await pump(t, ids: ['nursery', 'big-kid']);
      await t.tap(find.descendant(
          of: picture('nursery'), matching: find.byTooltip('Zoom in')));
      await t.pumpAndSettle();
      await t.timedDragFrom(middle(t, 'nursery'), const Offset(40, 0),
          const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      final left = view('nursery');
      expect(left.scale, 1.5);
      expect(left.centerX, lessThan(0.45));

      await t.pumpWidget(const SizedBox());
      await pump(t, ids: ['nursery', 'big-kid']); // new container, same storage
      expect(view('nursery'), left);
      expect(shownScale('nursery'), 1.5);
      expect(view('big-kid'), VideoView.whole);
      expect(shownScale('big-kid'), 1);
    });

    testWidgets('hiding and showing the picture keeps the view', (t) async {
      await pump(t);
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      final shown = shownScale();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 600, // another size, as after a rotation
                child: CameraPicture(
                  cameraId: 'cam',
                  child: ColoredBox(key: Key('pic-cam'), color: Colors.teal),
                ),
              ),
            ),
          ),
        ),
      ));
      expect(shownScale(), shown);
    });

    test('a zoom made before the stored ones load does not erase them',
        () async {
      await storage.write(
        VideoViewsNotifier.storageKey,
        jsonEncode({
          'a': const VideoView(scale: 2).toJson(),
          'b': const VideoView(scale: 3).toJson(),
        }),
      );
      final c = ProviderContainer(
        overrides: [storageProvider.overrideWithValue(storage)],
      );
      addTearDown(c.dispose);
      c.read(videoViewsProvider.notifier).setView('a', const VideoView(scale: 4));
      await pumpEventQueue();
      expect(c.read(videoViewsProvider)['a']!.scale, 4);
      expect(c.read(videoViewsProvider)['b']!.scale, 3);
      final saved = jsonDecode(
          (await storage.read(VideoViewsNotifier.storageKey))!) as Map;
      expect(saved.keys, containsAll(['a', 'b']));
      expect((saved['a'] as Map)['scale'], 4);
    });

    test('damaged storage shows whole pictures', () async {
      await storage.write(VideoViewsNotifier.storageKey, '{"a": nonsense');
      final c = ProviderContainer(
        overrides: [storageProvider.overrideWithValue(storage)],
      );
      addTearDown(c.dispose);
      expect(c.read(videoViewsProvider), isEmpty);
      await pumpEventQueue();
      expect(c.read(videoViewsProvider), isEmpty);
    });
  });

  testWidgets('fits a narrow card at large text without overflowing', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(t);
    await t.tap(find.byTooltip('Zoom in'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}

/// The transform that wraps the picture of [id].
Transform transformOf(String id) => find
    .ancestor(of: find.byKey(Key('pic-$id')), matching: find.byType(Transform))
    .evaluate()
    .first
    .widget as Transform;
