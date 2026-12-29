import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/monitoring/widgets/camera_video.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_picture_tile.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_mood.dart';
import 'package:rtsp_mixer/features/toy/models/monitor_layout.dart';
import 'package:rtsp_mixer/features/toy/widgets/picture_tile.dart';

const _big = Size(366, 206);
const _small = Size(180, 101);
const _picture = ColoredBox(key: ValueKey('picture'), color: Colors.blueGrey);

class _FakeController extends Fake implements VideoController {
  @override
  final notifier = ValueNotifier<PlatformVideoController?>(null);
  @override
  final rect = ValueNotifier<Rect?>(null);
}

/// Without the player that a real one needs.
class _NoPlayer extends CameraPicture {
  const _NoPlayer(super.controller);

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

CameraAudioState _camera({
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  double level = 0,
  bool muted = false,
  double silence = 0,
  String name = 'Nursery',
}) =>
    CameraAudioState(
      cameraId: 'c0',
      cameraName: name,
      connectionStatus: status,
      audioLevel: level,
      isMuted: muted,
      silenceDuration: silence,
    );

Future<List<String>> _pump(
  WidgetTester tester, {
  CameraAudioState? camera,
  Size size = _big,
  TileKind kind = TileKind.picture,
  Widget? picture = _picture,
  VideoView view = VideoView.whole,
  bool named = true,
  bool still = false,
  String? more,
  bool reducedMotion = false,
  double textScale = 1,
}) async {
  final asked = <String>[];
  final c = camera ?? _camera();
  await tester.pumpWidget(
    MaterialApp(
      theme: ToyTheme.night,
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reducedMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Center(
          child: SizedBox.fromSize(
            size: size,
            child: PictureTile(
              camera: c,
              kind: kind,
              dress: const ChannelDress(),
              mood: ChannelMood.of(c),
              picture: picture,
              view: view,
              named: named,
              still: still,
              moreLabel: more,
              onMore: () => asked.add('more'),
              onOpen: () => asked.add('open'),
              onHide: () => asked.add('hide'),
              onShow: () => asked.add('show'),
              onView: (v) => asked.add('zoom ${v.scale.toStringAsFixed(1)}'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return asked;
}

Color? _frame(WidgetTester tester) {
  final box = tester.widget<AnimatedContainer>(find
      .descendant(
          of: find.byType(PictureTile),
          matching: find.byType(AnimatedContainer))
      .first);
  return (box.decoration! as BoxDecoration).color;
}

/// How often the static repaints in the next second.
Future<int> _jumpsInASecond(WidgetTester tester) async {
  CustomPainter painter() => tester
      .widget<CustomPaint>(find.descendant(
          of: find.byType(TvStatic), matching: find.byType(CustomPaint)))
      .painter!;
  var jumps = 0;
  var last = painter();
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 10));
    final now = painter();
    if (now.shouldRepaint(last)) jumps++;
    last = now;
  }
  return jumps;
}

void main() {
  group('frame', () {
    testWidgets('wears the plastic of the channel, white while loud',
        (tester) async {
      await _pump(tester);
      expect(_frame(tester), const Color(0xFFBC3928));
      await _pump(tester, camera: _camera(level: 0.9));
      expect(_frame(tester), ToyColors.cream);
    });

    testWidgets('is dark and taped while muted, even when loud',
        (tester) async {
      await _pump(tester, camera: _camera(level: 0.9, muted: true));
      expect(_frame(tester), const Color(0xFF8F2618));
      expect(find.text('Muted'), findsOneWidget);
    });

    testWidgets('grey beats muted when the camera is gone', (tester) async {
      await _pump(tester,
          camera: _camera(
              status: CameraConnectionStatus.reconnecting, muted: true));
      expect(_frame(tester), const Color(0xFF6A7273));
      expect(find.text('Muted'), findsNothing);
    });
  });

  group('screen', () {
    testWidgets('shows static and says why the camera is gone',
        (tester) async {
      await _pump(tester,
          camera: _camera(status: CameraConnectionStatus.reconnecting));
      expect(find.byType(TvStatic), findsOneWidget);
      expect(find.text('Reconnecting…'), findsOneWidget);
      expect(find.byKey(const ValueKey('picture')), findsNothing);

      await _pump(tester, camera: _camera(status: CameraConnectionStatus.error));
      expect(find.text('Camera unreachable'), findsOneWidget);
    });

    testWidgets('is dark with "Connecting…" while there is no picture',
        (tester) async {
      await _pump(tester, picture: null);
      expect(find.text('Connecting…'), findsOneWidget);
      expect(find.byType(TvStatic), findsNothing);

      // A picture left over from before does not count while connecting.
      await _pump(tester,
          camera: _camera(status: CameraConnectionStatus.connecting));
      expect(find.byKey(const ValueKey('picture')), findsNothing);
      expect(_frame(tester), const Color(0xFF6A7273));
    });

    testWidgets('says "Connecting…" only until the first frame, in both looks',
        (tester) async {
      for (final plain in [false, true]) {
        final controller = _FakeController();
        Widget tile() => plain
            ? PlainPictureTile(
                camera: _camera(),
                kind: TileKind.picture,
                mood: ChannelMood.of(_camera(), threshold: 0.35),
                picture: _NoPlayer(controller),
                view: VideoView.whole,
                named: true,
                onOpen: () {},
                onHide: () {},
                onShow: () {},
                onView: (_) {},
              )
            : PictureTile(
                camera: _camera(),
                kind: TileKind.picture,
                dress: const ChannelDress(),
                mood: ChannelMood.of(_camera(), threshold: 0.35),
                picture: _NoPlayer(controller),
                view: VideoView.whole,
                named: true,
                still: true,
                onOpen: () {},
                onHide: () {},
                onShow: () {},
                onView: (_) {},
              );
        await tester.pumpWidget(MaterialApp(
          theme: plain ? AppTheme.dark : ToyTheme.night,
          home: Center(child: SizedBox.fromSize(size: _big, child: tile())),
        ));
        expect(find.text('Connecting…'), findsOneWidget);
        controller.rect.value = const Rect.fromLTWH(0, 0, 1, 1);
        await tester.pump();
        expect(find.text('Connecting…'), findsOneWidget);
        // An upright picture leaves room at its sides.
        controller.rect.value = const Rect.fromLTWH(0, 0, 720, 1280);
        await tester.pump();
        expect(find.text('Connecting…'), findsNothing, reason: 'plain: $plain');
        controller.rect.value = null;
        await tester.pump();
        expect(find.text('Connecting…'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('keeps the picture of a camera that only lost its sound',
        (tester) async {
      for (final muted in [false, true]) {
        await _pump(tester, camera: _camera(silence: 42, muted: muted));
        expect(find.byKey(const ValueKey('picture')), findsOneWidget);
        expect(find.byType(TvStatic), findsNothing);
        // In its own colour: grey and dark mean there is no picture or sound.
        expect(_frame(tester), const Color(0xFFBC3928));
        final label = find.ancestor(
            of: find.text('No sound for 42s'), matching: find.byType(Container));
        final box = tester.widget<Container>(label.first).decoration!;
        expect((box as BoxDecoration).color, ToyColors.yellow);
      }
    });

    testWidgets('shows the remembered crop', (tester) async {
      const view = VideoView(scale: 2, centerX: 0.25, centerY: 0.25);
      await _pump(tester, view: view);
      final screen = tester.getRect(find.byType(ClipRect).last);
      final picture = tester.getRect(find.byKey(const ValueKey('picture')));
      // Twice the size, and the top left quarter in view.
      expect(picture.width, closeTo(screen.width * 2, 8));
      expect(picture.width / picture.height, closeTo(16 / 9, 0.01));
      expect(picture.left, closeTo(screen.left, 4));
      expect(picture.top, closeTo(screen.top, 6));
    });
  });

  group('controls', () {
    testWidgets('tapping the picture opens it', (tester) async {
      final asked = await _pump(tester);
      await tester.tap(find.bySemanticsLabel('Nursery, full screen'));
      // It could still become a double tap.
      await tester.pump(kDoubleTapTimeout);
      expect(asked, ['open']);
    });

    for (final size in [_big, _small]) {
      testWidgets('two fingers zoom a tile of $size without opening it',
          (tester) async {
        final asked = await _pump(tester, size: size);
        final at = tester.getCenter(find.byType(PictureTile));
        final a = await tester.startGesture(at - const Offset(20, 0));
        final b = await tester.startGesture(at + const Offset(20, 0));
        for (var i = 1; i <= 4; i++) {
          await a.moveBy(const Offset(-5, 0));
          await b.moveBy(const Offset(5, 0));
          await tester.pump();
        }
        await a.up();
        await b.up();
        await tester.pump(kDoubleTapTimeout);
        expect(asked, ['zoom 2.0']);
      });
    }

    testWidgets('one finger moves a zoomed picture, a double tap resets it',
        (tester) async {
      final asked =
          await _pump(tester, view: const VideoView(scale: 2));
      final tile = find.byType(PictureTile);
      await tester.drag(tile, const Offset(40, 0));
      await tester.pump(kDoubleTapTimeout);
      expect(asked, ['zoom 2.0']);
      asked.clear();
      await tester.tap(tile);
      await tester.pump(kDoubleTapMinTime);
      await tester.tap(tile);
      await tester.pump(const Duration(milliseconds: 500));
      expect(asked, ['zoom 1.0']);
    });

    testWidgets('only a large tile has a hide button', (tester) async {
      final asked = await _pump(tester);
      final hide = find.bySemanticsLabel('Hide picture of Nursery');
      expect(tester.getSize(hide).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(hide);
      expect(asked, ['hide']);

      await _pump(tester, size: _small);
      expect(hide, findsNothing);
    });

    testWidgets('the only picture can bring the others', (tester) async {
      final asked = await _pump(tester, more: 'Show both');
      await tester.tap(find.text('Show both'));
      expect(asked, ['more']);
    });

    testWidgets('an offer shows its picture from anywhere on the tile',
        (tester) async {
      final asked =
          await _pump(tester, kind: TileKind.offer, size: _small, picture: null);
      expect(find.text('Show picture'), findsOneWidget);
      await tester.tapAt(tester.getTopLeft(find.byType(PictureTile)) +
          const Offset(20, 20));
      expect(asked, ['show']);
    });

    testWidgets('a room without a camera says so and does nothing',
        (tester) async {
      final asked = await _pump(tester,
          kind: TileKind.soundOnly, size: _small, picture: null);
      expect(find.text('Sound only'), findsOneWidget);
      await tester.tap(find.byType(PictureTile), warnIfMissed: false);
      expect(asked, isEmpty);
    });

    testWidgets('the name is left out above the own channel', (tester) async {
      await _pump(tester);
      expect(find.text('Nursery'), findsOneWidget);
      await _pump(tester, named: false);
      expect(find.text('Nursery'), findsNothing);
    });

    testWidgets('screen readers get one button per control', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      final data = tester
          .getSemantics(find.bySemanticsLabel('Nursery, full screen'))
          .getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isEnabled, isNot(Tristate.isFalse));
      handle.dispose();
    });
  });

  group('static', () {
    final gone = _camera(status: CameraConnectionStatus.error);

    testWidgets('moves at most ten times a second', (tester) async {
      await _pump(tester, camera: gone);
      expect(await _jumpsInASecond(tester), inInclusiveRange(1, 10));
    });

    testWidgets('holds still with reduced motion and battery saver',
        (tester) async {
      await _pump(tester, camera: gone, reducedMotion: true);
      expect(await _jumpsInASecond(tester), 0);
      await _pump(tester, camera: gone, still: true);
      expect(await _jumpsInASecond(tester), 0);
    });

    testWidgets('holds still while the app is in the background',
        (tester) async {
      await _pump(tester, camera: gone);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(await _jumpsInASecond(tester), 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await _jumpsInASecond(tester), greaterThan(0));
    });
  });

  testWidgets('no size, name, state or text size breaks a tile',
      (tester) async {
    final cameras = [
      for (final name in [
        'Nursery',
        'The very long name of the room at the end of the corridor',
        '',
        '寝室 και το δωμάτιο',
      ])
        for (final status in CameraConnectionStatus.values)
          _camera(name: name, status: status, level: double.nan, muted: true),
      _camera(silence: double.infinity),
    ];
    for (final size in const [
      Size(1000, 562),
      _big,
      Size(261, 147),
      _small,
      Size(145, 82),
      Size(94, 53),
      Size(64, 36),
      Size(8, 5),
      Size.zero,
    ]) {
      for (final kind in TileKind.values) {
        for (final camera in cameras) {
          await _pump(tester,
              size: size,
              kind: kind,
              camera: camera,
              more: 'Show all',
              textScale: 2,
              reducedMotion: true);
          expect(tester.takeException(), isNull,
              reason: '$size $kind ${camera.connectionStatus} '
                  '"${camera.cameraName}"');
        }
      }
    }
  });

  test('locking the phone never pauses the player behind a picture', () {
    // The player of the picture is the sound of the room.
    expect(cameraVideo(_FakeController()).pauseUponEnteringBackgroundMode,
        isFalse);
  });
}
