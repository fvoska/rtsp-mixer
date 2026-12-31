// The pictures for Google Play and for the website. Run it through android.sh.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';

import '../../../test/features/onboarding/setup_harness.dart';
import '../poster.dart';
import '../stage.dart';
import 'scenes.dart';

/// The shapes Google Play asks for: pixels of the poster, points of the app.
const _shapes = {
  'phone': (Size(1080, 1920), Size(360, 640)),
  'tablet-7': (Size(1080, 1920), Size(600, 1000)),
  'tablet-10': (Size(2560, 1440), Size(1180, 640)),
  'foldable': (Size(2076, 2152), Size(720, 640)),
};

void main() {
  final gallery = Gallery('android');
  setUpAll(loadStageFonts);

  Future<SetupHarness> open(WidgetTester tester, Scene scene, Size size,
      {AppLook look = AppLook.toy, bool light = false}) async {
    final app = await openStage(tester,
        size: size,
        look: look,
        light: light,
        rooms: scene.rooms,
        phone: scene.phone,
        today: madeUpToday);
    if (scene.id == 'monitor' && size.width > 1000) dressForTablet(app);
    await settle(tester);
    await scene.act?.call(tester, app);
    await settle(tester);
    expect(tester.takeException(), isNull);
    return app;
  }

  for (final MapEntry(key: shape, value: (size, appSize)) in _shapes.entries) {
    final shown = [
      for (final scene in scenes)
        if (scene.headline != null && (shape == 'phone' || scene.wide)) scene,
    ];
    for (final (i, scene) in shown.indexed) {
      testWidgets('$shape ${scene.id}', (tester) async {
        final app = await open(tester, scene, appSize);
        final plan = PosterPlan(size, appSize);
        await tester.runAsync(() async {
          final screen = await captureStage(tester, appSize, scale: plan.scale);
          final image = await drawImage(
              size,
              (canvas) => paintPoster(canvas, plan, screen,
                  headline: scene.headline!, backdrop: scene.backdrop));
          await gallery.picture('play/$shape/${i + 1}-${scene.id}', image,
              scene: scene.id,
              features: scene.features,
              headline: scene.headline);
        });
        await app.close(tester);
      });
    }
  }

  testWidgets('feature graphic', (tester) async {
    const size = Size(1024, 500), appSize = Size(520, 500);
    final monitor = scenes.first;
    final app = await open(tester, monitor, appSize);
    await tester.runAsync(() async {
      final mark = await loadMark();
      final screen = await captureStage(tester, appSize, scale: 1.15);
      final image = await drawImage(size, (canvas) {
        canvas.drawRect(
            Offset.zero & size, Paint()..color = Backdrop.cream.ground);
        paintTitle(canvas, const Rect.fromLTWH(56, 40, 400, 420), mark,
            line: tagline, ink: Backdrop.cream.ink, beside: true);
        canvas
          ..translate(500, 42)
          ..rotate(-0.05);
        final to = Offset.zero & appSize * 1.15;
        final round = RRect.fromRectAndRadius(to, const Radius.circular(28));
        canvas
          ..drawRRect(round.inflate(7), Paint()..color = Backdrop.cream.ink)
          ..clipRRect(round);
        paintApp(canvas, screen, to, 1.15);
      });
      await gallery.picture('play/feature-graphic', image,
          scene: 'feature-graphic',
          features: monitor.features,
          headline: tagline);
    });
    await app.close(tester);
  });

  for (final (shape, size, scale, only) in const [
    ('phone', phoneSize, 3.0, null),
    ('tablet', tabletSize, 2.0, 'monitor'),
  ]) {
    for (final scene in scenes) {
      if (only != null && scene.id != only) continue;
      for (final look in scene.looks) {
        for (final light in const [false, true]) {
          final name = [
            shape, scene.id, look == AppLook.toy ? 'playful' : 'plain', //
            light ? 'light' : 'dark',
          ].join('-');
          testWidgets('website $name', (tester) async {
            final app =
                await open(tester, scene, size, look: look, light: light);
            await tester.runAsync(() async {
              await gallery.picture('website/$name',
                  await captureStage(tester, size, scale: scale),
                  scene: scene.id, features: scene.features, web: true);
            });
            await app.close(tester);
          });
        }
      }
    }
  }
}
