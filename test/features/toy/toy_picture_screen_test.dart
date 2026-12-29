import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/video_views_provider.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_mood.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/toy_picture_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/room_tag.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel.dart';

import '../../support/logging.dart';

class _FakeAudio extends AudioPlayerNotifier {
  _FakeAudio(this._cameras);
  final List<CameraAudioState> _cameras;
  final List<(int, double)> volumes = [];
  final List<int> mutes = [];

  @override
  Future<MonitoringState> build() async => MonitoringState(cameras: _cameras);

  List<CameraAudioState> get cameras => state.value!.cameras;

  void show(List<CameraAudioState> cameras) =>
      state = AsyncData(MonitoringState(cameras: cameras));

  @override
  void setVolume(int cameraIndex, double volume) {
    volumes.add((cameraIndex, volume));
    state = AsyncData(state.value!.copyWithCamera(
        cameraIndex, cameras[cameraIndex].copyWith(volume: volume)));
  }

  @override
  void toggleMute(int cameraIndex) => mutes.add(cameraIndex);

  final List<String> removed = [];

  @override
  Future<void> removeCamera(String cameraId) async {
    removed.add(cameraId);
    show([
      for (final c in cameras)
        if (c.cameraId != cameraId) c,
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // As the real one does while it winds down.
    show([...cameras]);
  }
}

CameraAudioState _cam(
  String id, {
  String? name,
  double level = 0,
  bool muted = false,
  double silence = 0,
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  CameraSource source = CameraSource.unifi,
}) =>
    CameraAudioState(
      cameraId: id,
      source: source,
      cameraName: name ?? id,
      volume: 60,
      audioLevel: level,
      isMuted: muted,
      silenceDuration: silence,
      connectionStatus: status,
    );

void main() {
  installAppLoggerTestIsolation();

  late _FakeAudio audio;
  late StorageService storage;
  late ProviderContainer container;
  late NavigatorObserver observer;
  late int pops;
  late List<String> visited;

  final nursery = _cam('nursery', name: 'Nursery');
  final bigKid = _cam('bigkid', name: 'Big kid room');
  final phone = _cam('phone', name: 'Grandma’s phone');

  setUp(() => storage = StorageService.inMemory());

  /// Opens the picture on top of a page, as the desk does.
  Future<void> open(
    WidgetTester t, {
    Size size = const Size(844, 390),
    List<CameraAudioState>? cameras,
    Widget? Function(String)? picture,
    bool reader = false,
    double textScale = 1,
    AppSettings settings = const AppSettings(),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    audio = _FakeAudio(cameras ?? [nursery, bigKid, phone]);
    container = ProviderContainer(overrides: [
      audioPlayerProvider.overrideWith(() => audio),
      storageProvider.overrideWithValue(storage),
    ]);
    addTearDown(container.dispose);
    await container.read(audioPlayerProvider.future);
    pops = 0;
    visited = [];
    observer = _Pops(() => pops++);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ToyTheme.night,
          navigatorObservers: [observer],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              accessibleNavigation: reader,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const Scaffold(body: Text('the desk')),
        ),
      ),
    );
    t.state<NavigatorState>(find.byType(Navigator)).push(
          ToyPictureScreen.route(
            cameraId: 'nursery',
            picture: picture ??
                (_) => const ColoredBox(key: Key('pic'), color: Colors.teal),
            onGoTo: visited.add,
          ),
        );
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 400));
  }

  /// Takes the screen down so its fading timer is not left running.
  Future<void> leave(WidgetTester t) async => t.pumpWidget(const SizedBox());

  Finder tag(String id) => find.byKey(ValueKey('tag-$id'));

  double opacityOver(WidgetTester t, Finder f) => t
      .widgetList<FadeTransition>(
          find.ancestor(of: f, matching: find.byType(FadeTransition)))
      .fold(1.0, (o, w) => o * w.opacity.value);

  /// With everything around it and inside it that could fade it.
  double tagOpacity(WidgetTester t, String id) => t
      .widgetList<FadeTransition>(
          find.descendant(of: tag(id), matching: find.byType(FadeTransition)))
      .fold(opacityOver(t, tag(id)), (o, w) => o * w.opacity.value);

  double keysOpacity(WidgetTester t) =>
      opacityOver(t, find.byTooltip('Zoom in'));

  Color tagColor(WidgetTester t, String id) {
    final box = t.widget<AnimatedContainer>(
        find.descendant(of: tag(id), matching: find.byType(AnimatedContainer)));
    return (box.decoration! as BoxDecoration).color!;
  }

  Color frameColor(WidgetTester t) {
    final box = t.widget<AnimatedContainer>(
        find.byKey(const ValueKey('picture-frame')));
    return (box.decoration! as BoxDecoration).color!;
  }

  Future<void> change(WidgetTester t, List<CameraAudioState> cameras) async {
    audio.show(cameras);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> letKeysFade(WidgetTester t) async {
    await t.pump(const Duration(seconds: 4));
    await t.pump(const Duration(milliseconds: 400));
  }

  VideoView view() =>
      container.read(videoViewsProvider)['nursery'] ?? VideoView.whole;

  ToyChannel channel(WidgetTester t) => t.widget(find.byType(ToyChannel));

  group('layout', () {
    testWidgets('lying: a large 16:9 picture left of a standing channel',
        (t) async {
      await open(t);
      final pic = t.getSize(find.byKey(const Key('pic')));
      expect(pic.aspectRatio, closeTo(16 / 9, 0.001));
      expect(pic.height, greaterThan(355));
      final frame = t.getRect(find.byKey(const ValueKey('picture-frame')));
      final fader = t.getRect(find.byType(ToyChannel));
      expect(frame.right, lessThan(fader.left));
      expect(fader.width, closeTo(152, 4));
      expect(channel(t).form, ChannelForm.strip);
      expect(channel(t).pictureOn, isTrue);
      await leave(t);
    });

    testWidgets('upright: a slim channel under the picture', (t) async {
      await open(t, size: const Size(390, 844));
      final frame = t.getRect(find.byKey(const ValueKey('picture-frame')));
      final fader = t.getRect(find.byType(ToyChannel));
      expect(frame.width, 374);
      expect(frame.bottom, lessThan(fader.top));
      expect(fader.height, kSlimChannelHeight);
      expect(channel(t).form, ChannelForm.slim);
      await leave(t);
    });

    for (final size in const [
      Size(480, 320),
      Size(320, 480),
      Size(568, 320),
      Size(667, 375),
      Size(740, 360),
      Size(844, 390),
      Size(932, 430),
      Size(360, 640),
      Size(390, 844),
      Size(600, 600),
      Size(800, 1280),
      Size(1024, 768),
      Size(1280, 800),
      Size(1920, 1080),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits $size at text x$scale', (t) async {
          await open(
            t,
            size: size,
            textScale: scale,
            cameras: [
              nursery,
              _cam('a',
                  name: 'The twins’ very long bedroom name upstairs',
                  status: CameraConnectionStatus.reconnecting),
              _cam('b', name: '', status: CameraConnectionStatus.error),
              _cam('c', name: 'Большая детская комната', level: 0.9),
              _cam('d', name: 'Guest room', muted: true, level: 0.4),
              _cam('e', name: 'Hall', silence: 42),
              _cam('f', name: 'Kitchen', level: double.nan),
            ],
          );
          container
              .read(videoViewsProvider.notifier)
              .setView('nursery', const VideoView(scale: 2.2));
          await t.pump();
          expect(t.takeException(), isNull);
          final screen = Offset.zero & size;
          final frame = t.getRect(find.byKey(const Key('pic')));
          for (final key in [
            'Zoom in',
            'Zoom out',
            'Show all',
            'Back to all rooms',
          ]) {
            final box = t.getRect(find.byTooltip(key));
            expect(box.shortestSide, greaterThanOrEqualTo(44), reason: key);
            expect(screen.contains(box.topLeft), isTrue, reason: key);
            expect(screen.contains(box.bottomRight), isTrue, reason: key);
          }
          expect(frame.width, greaterThan(200));
          final keys = t
              .getRect(find.byTooltip('Show all'))
              .expandToInclude(t.getRect(find.byTooltip('Zoom in')));
          for (final id in ['a', 'b', 'c', 'e']) {
            final box = t.getRect(tag(id));
            expect(screen.contains(box.topLeft), isTrue, reason: 'tag $id');
            expect(screen.contains(box.bottomRight), isTrue, reason: 'tag $id');
            expect(box.overlaps(keys), isFalse, reason: 'tag $id');
            expect(box.shortestSide, greaterThanOrEqualTo(44),
                reason: 'tag $id');
            expect(box.overlaps(t.getRect(find.byType(ToyChannel))), isFalse,
                reason: 'tag $id');
          }
          await leave(t);
        });
      }
    }
  });

  group('frame', () {
    testWidgets('plastic, white while loud, grey and dark when gone',
        (t) async {
      await open(t);
      final plastic = frameColor(t);
      expect(plastic, isNot(ToyColors.cream));
      await change(t, [nursery.copyWith(audioLevel: 0.95), bigKid]);
      expect(frameColor(t), ToyColors.cream);
      await change(t, [
        nursery.copyWith(connectionStatus: CameraConnectionStatus.error),
        bigKid,
      ]);
      final grey = HSLColor.fromColor(frameColor(t));
      expect(grey.saturation, lessThan(0.1));
      expect(find.byKey(const Key('pic')), findsNothing,
          reason: 'a frozen frame must not pass for a live one');
      expect(find.text('Camera unreachable'), findsWidgets);
      await change(t, [nursery, bigKid]);
      expect(find.byKey(const Key('pic')), findsOneWidget);
      await leave(t);
    });

    for (final status in [
      CameraConnectionStatus.connecting,
      CameraConnectionStatus.reconnecting,
      CameraConnectionStatus.error,
    ]) {
      testWidgets('stays dark while ${status.name}', (t) async {
        await open(t, cameras: [nursery.copyWith(connectionStatus: status)]);
        expect(find.byKey(const Key('pic')), findsNothing);
        await leave(t);
      });
    }

    for (final size in const [Size(844, 390), Size(320, 480)]) {
      testWidgets('a silent room keeps its picture and says so at $size',
          (t) async {
        await open(t, size: size, cameras: [nursery, bigKid]);
        container
            .read(videoViewsProvider.notifier)
            .setView('nursery', const VideoView(scale: 2));
        await letKeysFade(t);
        expect(find.byKey(const ValueKey('picture-note')), findsNothing);
        await change(t, [nursery.copyWith(silenceDuration: 42), bigKid]);
        final note = find.byKey(const ValueKey('picture-note'));
        expect(find.byKey(const Key('pic')), findsOneWidget);
        expect(
            find.descendant(
                of: note, matching: find.text('No sound for 42s')),
            findsOneWidget);
        final box = t.getRect(note);
        for (final other in [
          find.byKey(const ValueKey('picture-map')),
          find.byTooltip('Back to all rooms'),
          find.byTooltip('Zoom in'),
          tag('bigkid'),
        ]) {
          expect(box.overlaps(t.getRect(other)), isFalse, reason: '$other');
        }
        // The keys came back, stay, and work.
        await letKeysFade(t);
        expect(keysOpacity(t), 1);
        await t.tap(find.byTooltip('Zoom in'));
        await t.pumpAndSettle();
        expect(view().scale, 3);
        await leave(t);
      });
    }

    testWidgets('falling silent does not interrupt a held key', (t) async {
      await open(t);
      final g = await t.startGesture(t.getCenter(find.byTooltip('Zoom in')));
      await t.pump(const Duration(milliseconds: 700));
      await change(t, [nursery.copyWith(silenceDuration: 12), bigKid]);
      await t.pump(const Duration(milliseconds: 200));
      await g.up();
      await t.pump();
      final scale = view().scale;
      expect(scale, greaterThan(1.2));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('${scale.toStringAsFixed(1)}×'), findsOneWidget,
          reason: 'it stopped when released');
      await leave(t);
    });

    testWidgets('a silent room without a picture still says it is silent',
        (t) async {
      await open(t,
          picture: (_) => null,
          cameras: [nursery.copyWith(silenceDuration: 42)]);
      expect(find.byKey(const ValueKey('picture-note')), findsNothing);
      expect(find.text('No sound for 42s'), findsWidgets);
      expect(find.text('Waiting for the picture…'), findsNothing);
      await leave(t);
    });

    testWidgets('a muted room does not turn white', (t) async {
      await open(t, cameras: [
        nursery.copyWith(isMuted: true, audioLevel: 0.95),
      ]);
      expect(frameColor(t), isNot(ToyColors.cream));
      await leave(t);
    });

    testWidgets('no picture yet: says so and has nothing to zoom', (t) async {
      await open(t, picture: (_) => null);
      expect(find.text('Waiting for the picture…'), findsOneWidget);
      expect(find.byTooltip('Zoom in'), findsNothing);
      expect(find.byTooltip('Back to all rooms'), findsOneWidget);
      await leave(t);
    });
  });

  group('keys', () {
    testWidgets('zoom the remembered view and show all of it', (t) async {
      await open(t);
      expect(find.byTooltip('Show all'), findsNothing);
      expect(find.byKey(const ValueKey('picture-map')), findsNothing);
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      expect(view().scale, 1.5);
      expect(find.text('1.5×'), findsOneWidget);
      expect(find.byKey(const ValueKey('picture-map')), findsOneWidget);
      await t.tap(find.byTooltip('Show all'));
      await t.pumpAndSettle();
      expect(view(), VideoView.whole);
      await leave(t);
    });

    testWidgets('open on the remembered view', (t) async {
      storage.write(VideoViewsNotifier.storageKey,
          '{"nursery":{"scale":2.2,"x":0.4,"y":0.5}}');
      await open(t);
      expect(find.text('2.2×'), findsOneWidget);
      await leave(t);
    });

    testWidgets('holding + zooms on, without fading under the finger',
        (t) async {
      await open(t);
      final g = await t.startGesture(t.getCenter(find.byTooltip('Zoom in')));
      await t.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 130; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(keysOpacity(t), 1);
      await g.up();
      await t.pump();
      expect(view().scale, kMaxVideoZoom);
      await leave(t);
    });

    testWidgets('fade after four seconds and wake on a touch', (t) async {
      await open(t);
      expect(keysOpacity(t), 1);
      await letKeysFade(t);
      expect(keysOpacity(t), 0);
      expect(tagOpacity(t, 'bigkid'), 1, reason: 'the other rooms stay');
      await t.tapAt(t.getCenter(find.byKey(const Key('pic'))));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(keysOpacity(t), 1);
      expect(tagOpacity(t, 'bigkid'), 1);
      // Each touch counts anew.
      await t.pump(const Duration(seconds: 3));
      await t.tapAt(t.getCenter(find.byKey(const Key('pic'))));
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(milliseconds: 400));
      expect(keysOpacity(t), 1);
      await letKeysFade(t);
      expect(keysOpacity(t), 0);
      await leave(t);
    });

    testWidgets('a waking touch, even a double one, presses nothing hidden',
        (t) async {
      await open(t);
      for (final key in ['Back to all rooms', 'Zoom out', 'Zoom in']) {
        await letKeysFade(t);
        final at = t.getCenter(find.byTooltip(key));
        await t.tapAt(at);
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
        expect(keysOpacity(t), greaterThan(0.5), reason: 'already in sight');
        expect(pops, 0, reason: key);
        expect(view(), VideoView.whole, reason: key);
        // The second tap still belongs to the picture under the key.
        await t.tapAt(at);
        await t.pumpAndSettle();
        expect(pops, 0, reason: key);
        expect(view().scale, 2.5, reason: key);
        container
            .read(videoViewsProvider.notifier)
            .setView('nursery', VideoView.whole);
        await t.pump();
      }
      // Once they are back they work.
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byTooltip('Back to all rooms'));
      await t.pumpAndSettle();
      expect(find.text('the desk'), findsOneWidget);
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(pops, 1);
    });

    testWidgets('wake on a mouse move and on a key press', (t) async {
      await open(t);
      await letKeysFade(t);
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(100, 100));
      await mouse.moveTo(const Offset(140, 100));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(keysOpacity(t), 1);
      await mouse.removePointer();
      await letKeysFade(t);
      expect(keysOpacity(t), 0);
      // Enter would press a key that had the focus.
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(keysOpacity(t), 1);
      expect(pops, 0);
      expect(view(), VideoView.whole);
      await leave(t);
    });

    testWidgets('a hidden key keeps no focus', (t) async {
      await open(t);
      Focus.of(t.element(find.byIcon(Icons.add_rounded))).requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(view().scale, 1.5, reason: 'the keyboard can press it');
      await letKeysFade(t);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(view().scale, 1.5);
      await leave(t);
    });

    testWidgets('stay for a screen reader', (t) async {
      await open(t, reader: true);
      await letKeysFade(t);
      expect(keysOpacity(t), 1);
      expect(tagOpacity(t, 'bigkid'), 1);
      await leave(t);
    });

    testWidgets('stay while any room needs attention', (t) async {
      await open(t);
      await letKeysFade(t);
      expect(keysOpacity(t), 0);
      await change(t, [
        nursery,
        bigKid.copyWith(connectionStatus: CameraConnectionStatus.reconnecting),
      ]);
      expect(keysOpacity(t), 1);
      await letKeysFade(t);
      expect(keysOpacity(t), 1);
      await change(t, [nursery, bigKid]);
      expect(keysOpacity(t), 0);
      await leave(t);
    });

    testWidgets('have labels for a screen reader', (t) async {
      final semantics = t.ensureSemantics();
      await open(t, reader: true);
      container
          .read(videoViewsProvider.notifier)
          .setView('nursery', const VideoView(scale: 2.2));
      await t.pump();
      for (final key in [
        'Back to all rooms',
        'Zoom in',
        'Zoom out',
        'Show all',
        'Zoom 2.2 times',
        'Live picture of Nursery',
        'Big kid room: quiet',
      ]) {
        expect(find.bySemanticsLabel(key), findsOneWidget, reason: key);
      }
      await leave(t);
      semantics.dispose();
    });
  });

  group('tags', () {
    test('words', () {
      String words(CameraAudioState c, {bool saver = false}) =>
          roomTagWords(ChannelMood.of(c, batterySaver: saver));
      expect(words(_cam('a')), 'quiet');
      expect(words(_cam('a', level: 0.9)), 'loud');
      expect(words(_cam('a', level: 0.9, muted: true)), 'muted, loud');
      expect(words(_cam('a', silence: 30)), 'no sound');
      expect(
        words(_cam('a', muted: true, status: CameraConnectionStatus.error)),
        'gone',
      );
      expect(words(_cam('a'), saver: true), 'live');
      expect(words(_cam('a', muted: true), saver: true), 'muted');
    });

    testWidgets('name every other room, but not this one', (t) async {
      await open(t);
      expect(tag('nursery'), findsNothing);
      expect(tag('bigkid'), findsOneWidget);
      expect(tag('phone'), findsOneWidget);
      await leave(t);
    });

    testWidgets('loud lights up, muted does not, and both stay', (t) async {
      await open(t);
      await change(t, [
        nursery,
        bigKid.copyWith(audioLevel: 0.9),
        phone.copyWith(audioLevel: 0.9, isMuted: true),
      ]);
      expect(tagColor(t, 'bigkid'), ToyColors.cream);
      expect(tagColor(t, 'phone'), ToyColors.black);
      await letKeysFade(t);
      expect(keysOpacity(t), 0);
      expect(tagOpacity(t, 'bigkid'), 1);
      expect(tagOpacity(t, 'phone'), 1);
      await leave(t);
    });

    testWidgets('lost, reconnecting and silent rooms turn yellow and stay',
        (t) async {
      await open(t);
      for (final room in [
        bigKid.copyWith(connectionStatus: CameraConnectionStatus.error),
        bigKid.copyWith(connectionStatus: CameraConnectionStatus.reconnecting),
        bigKid.copyWith(silenceDuration: 42),
        bigKid.copyWith(
            connectionStatus: CameraConnectionStatus.error, isMuted: true),
      ]) {
        await change(t, [nursery, room]);
        expect(tagColor(t, 'bigkid'), ToyColors.yellow);
        await letKeysFade(t);
        expect(tagOpacity(t, 'bigkid'), 1);
      }
      await leave(t);
    });
  });

  group('tapping a tag', () {
    Widget? picture(String id) =>
        ColoredBox(key: ValueKey('pic-$id'), color: Colors.teal);

    testWidgets('shows that room instead, on the same screen', (t) async {
      storage.write(VideoViewsNotifier.storageKey,
          '{"bigkid":{"scale":2.2,"x":0.4,"y":0.5}}');
      await open(t, picture: picture);
      expect(find.byKey(const ValueKey('pic-nursery')), findsOneWidget);
      // Also after the keys are gone, with the first tap.
      await letKeysFade(t);
      await t.tap(tag('bigkid'));
      await t.pumpAndSettle();
      expect(visited, ['bigkid']);
      expect(find.byKey(const ValueKey('pic-bigkid')), findsOneWidget);
      expect(find.byKey(const ValueKey('pic-nursery')), findsNothing);
      expect(channel(t).camera.cameraId, 'bigkid');
      expect(channel(t).dress, ChannelDress.defaultFor(1));
      expect(tag('bigkid'), findsNothing);
      expect(tag('nursery'), findsOneWidget);
      expect(find.text('2.2×'), findsOneWidget, reason: 'its own zoom');

      // Everything is about the new room now.
      channel(t).actions
        ..onVolume(35)
        ..onToggleMute();
      expect(audio.volumes, [(1, 35)]);
      expect(audio.mutes, [1]);
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byTooltip('Show all'));
      await t.pumpAndSettle();
      expect(container.read(videoViewsProvider)['bigkid'], isNull,
          reason: 'whole again');
      expect(view(), VideoView.whole);
      expect(pops, 0);

      // One way back, however many rooms were looked at.
      await t.tap(find.byTooltip('Back to all rooms'));
      await t.pumpAndSettle();
      expect(find.text('the desk'), findsOneWidget);
      expect(pops, 1);
    });

    testWidgets('twice goes there once, and later back again', (t) async {
      await open(t, picture: picture, cameras: [nursery, bigKid]);
      // The first room gets its tag where the other one was.
      final at = t.getCenter(tag('bigkid'));
      await t.tapAt(at);
      await t.pump(const Duration(milliseconds: 80));
      expect(t.getRect(tag('nursery')).contains(at), isTrue);
      await t.tapAt(at);
      await t.pumpAndSettle();
      expect(channel(t).camera.cameraId, 'bigkid');
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(tag('nursery'));
      await t.pumpAndSettle();
      expect(channel(t).camera.cameraId, 'nursery');
      expect(visited, ['bigkid', 'nursery']);
      await leave(t);
    });

    testWidgets('a little above it counts, between the tags does not',
        (t) async {
      await open(t);
      final box = t.getRect(tag('bigkid'));
      await t.tapAt(box.topRight + const Offset(3, 20));
      await t.pumpAndSettle();
      expect(visited, isEmpty);
      await t.tapAt(box.topCenter + const Offset(0, 2));
      await t.pumpAndSettle();
      expect(visited, ['bigkid']);
      await leave(t);
    });

    testWidgets('a lost room can be looked at, a paired phone cannot',
        (t) async {
      final semantics = t.ensureSemantics();
      await open(t, cameras: [
        nursery,
        bigKid.copyWith(connectionStatus: CameraConnectionStatus.error),
        _cam('phone', name: 'Phone', source: CameraSource.peer),
      ]);
      expect(t.getSemantics(find.bySemanticsLabel('Phone: quiet')),
          isNot(isSemantics(isButton: true)));
      expect(t.getSemantics(find.bySemanticsLabel('Big kid room: gone')),
          isSemantics(isButton: true, hasTapAction: true));
      await t.tapAt(t.getCenter(tag('phone')));
      await t.pumpAndSettle();
      expect(visited, isEmpty);
      expect(channel(t).camera.cameraId, 'nursery');
      await t.tap(tag('bigkid'));
      await t.pumpAndSettle();
      expect(visited, ['bigkid']);
      expect(find.text('Camera unreachable'), findsWidgets);
      expect(find.byKey(const Key('pic')), findsNothing);
      await leave(t);
      semantics.dispose();
    });

    testWidgets('closes with the room that is shown, not with the first',
        (t) async {
      await open(t);
      await t.tap(tag('bigkid'));
      await t.pumpAndSettle();
      await change(t, [bigKid, phone]);
      expect(find.byType(ToyPictureScreen), findsOneWidget);
      audio.show([phone]);
      await t.pumpAndSettle();
      expect(find.text('the desk'), findsOneWidget);
      expect(pops, 1);
    });

    testWidgets('works with the keyboard, and Escape still leaves',
        (t) async {
      await open(t);
      Focus.of(t.element(find.descendant(
              of: tag('bigkid'), matching: find.byType(GestureDetector)).last))
          .requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(visited, ['bigkid']);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(pops, 1);
    });

    testWidgets('a player that refuses still shows the room', (t) async {
      await open(t);
      final screen = t.widget<ToyPictureScreen>(find.byType(ToyPictureScreen));
      expect(screen.onGoTo, isNotNull);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      t.state<NavigatorState>(find.byType(Navigator)).push(
            ToyPictureScreen.route(
              cameraId: 'nursery',
              picture: (_) => null,
              onGoTo: (_) => throw StateError('no such track'),
            ),
          );
      await t.pumpAndSettle();
      await t.tap(tag('bigkid'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(channel(t).camera.cameraId, 'bigkid');
      await leave(t);
    });
  });

  group('actions', () {
    testWidgets('find the room anew each time', (t) async {
      await open(t);
      final actions = channel(t).actions;
      actions.onVolume(35);
      actions.onToggleMute();
      expect(audio.volumes, [(0, 35)]);
      expect(audio.mutes, [0]);
      // The room before it was removed meanwhile, and nothing rebuilt yet.
      audio.show([bigKid, phone, nursery]);
      actions.onVolume(20);
      actions.onToggleMute();
      expect(audio.volumes.last, (2, 20));
      expect(audio.mutes.last, 2);
      audio.show([bigKid, phone]);
      actions.onVolume(99);
      actions.onToggleMute();
      expect(audio.volumes.length, 2);
      expect(audio.mutes.length, 2);
      await t.pumpAndSettle();
      expect(actions.onQuality, isNull);
    });

    for (final upright in [false, true]) {
      testWidgets('dragging the ${upright ? 'lying' : 'standing'} fader '
          'changes this room’s volume', (t) async {
        await open(t,
            size: upright ? const Size(390, 844) : const Size(844, 390),
            cameras: [bigKid, nursery]);
        await t.drag(find.text('60%'),
            upright ? const Offset(-30, 0) : const Offset(0, 30));
        await t.pumpAndSettle();
        expect(audio.volumes, isNotEmpty);
        expect(audio.volumes.map((v) => v.$1).toSet(), {1});
        expect(audio.volumes.last.$2, lessThan(55));
        expect(audio.cameras[1].volume, audio.volumes.last.$2);
        await leave(t);
      });
    }

    Future<void> choose(WidgetTester t, String entry) async {
      await t.tap(find.bySemanticsLabel('More options for Nursery'));
      await t.pumpAndSettle();
      await t.tap(find.text(entry));
      await t.pumpAndSettle();
    }

    testWidgets('offers no "Hide video" that would only close the screen',
        (t) async {
      await open(t);
      await t.tap(find.bySemanticsLabel('More options for Nursery'));
      await t.pumpAndSettle();
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Hide video'), findsNothing);
    });

    group('"Remove"', () {
      Finder answer(String text) => find.descendant(
          of: find.byType(AlertDialog), matching: find.text(text));

      testWidgets('asks first, and cancelling changes nothing', (t) async {
        await open(t);
        await choose(t, 'Remove');
        expect(find.text('Remove Nursery?'), findsOneWidget);
        expect(audio.removed, isEmpty);
        await t.tap(answer('Cancel'));
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(ToyPictureScreen), findsOneWidget);
        expect(audio.removed, isEmpty);
        expect(audio.cameras.length, 3);
        expect(pops, 0);
        await leave(t);
      });

      testWidgets('removes the room once and closes once', (t) async {
        await open(t);
        await choose(t, 'Remove');
        await t.tap(answer('Remove'));
        await t.pumpAndSettle();
        expect(audio.removed, ['nursery']);
        expect(find.byType(ToyPictureScreen), findsNothing);
        expect(find.text('the desk'), findsOneWidget);
        expect(pops, 1);
        expect(t.takeException(), isNull);
      });

      testWidgets('removes the room it went to', (t) async {
        await open(t);
        await t.tap(tag('bigkid'));
        await t.pumpAndSettle();
        await t.tap(find.bySemanticsLabel('More options for Big kid room'));
        await t.pumpAndSettle();
        await t.tap(find.text('Remove'));
        await t.pumpAndSettle();
        expect(find.text('Remove Big kid room?'), findsOneWidget);
        await t.tap(answer('Remove'));
        await t.pumpAndSettle();
        expect(audio.removed, ['bigkid']);
        expect(find.byType(ToyPictureScreen), findsNothing);
      });

      testWidgets('is dropped when the room leaves during the question',
          (t) async {
        await open(t);
        await choose(t, 'Remove');
        audio.show([bigKid]);
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(ToyPictureScreen), findsNothing);
        expect(find.text('the desk'), findsOneWidget);
        expect(audio.removed, isEmpty);
        expect(pops, 1);
      });
    });

    testWidgets('"Details" opens over the picture, and goes with the room',
        (t) async {
      await open(t);
      channel(t).actions.onDetails();
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      audio.show([bigKid]);
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(find.text('the desk'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('dressing up opens its screen and comes back', (t) async {
      await open(t);
      channel(t).actions.onDressUp();
      await t.pumpAndSettle();
      expect(find.byType(DressUpScreen), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(find.byType(ToyPictureScreen), findsOneWidget);
      await leave(t);
    });

    testWidgets('the channel wears the camera’s dress', (t) async {
      await open(t);
      expect(channel(t).dress, ChannelDress.defaultFor(0));
      await leave(t);
    });
  });

  group('closing', () {
    testWidgets('by itself, once, when the camera leaves', (t) async {
      await open(t);
      audio.show([bigKid, phone]);
      await t.pump();
      audio.show([phone]);
      await t.pump(const Duration(milliseconds: 50));
      audio.show([]);
      await t.pumpAndSettle();
      expect(find.text('the desk'), findsOneWidget);
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(pops, 1);
      expect(t.takeException(), isNull);
    });

    testWidgets('by itself when the session ends', (t) async {
      await open(t);
      audio.show([]);
      await t.pumpAndSettle();
      expect(find.text('the desk'), findsOneWidget);
      expect(pops, 1);
    });

    testWidgets('leaves a dialog above it alone', (t) async {
      await open(t);
      showDialog<void>(
        context: t.element(find.byType(ToyChannel)),
        builder: (_) => const AlertDialog(content: Text('details')),
      );
      await t.pumpAndSettle();
      audio.show([bigKid]);
      await t.pumpAndSettle();
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(find.text('details'), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(find.text('the desk'), findsOneWidget);
    });

    testWidgets('with Escape, also after the keys faded', (t) async {
      await open(t);
      Focus.of(t.element(find.byIcon(Icons.add_rounded))).requestFocus();
      await t.pump();
      await letKeysFade(t);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(pops, 1);
    });
  });

  group('the phone itself', () {
    late List<MethodCall> calls;

    void record(WidgetTester t, {bool broken = false}) {
      calls = [];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations' ||
              call.method == 'SystemChrome.setEnabledSystemUIMode') {
            calls.add(call);
            if (broken) throw PlatformException(code: 'no');
          }
          return null;
        },
      );
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
    }

    Object? last(String method) =>
        calls.lastWhere((c) => c.method == 'SystemChrome.$method').arguments;

    const landscape = [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ];

    for (final (how, act) in <(String, Future<void> Function(WidgetTester))>[
      ('its key', (t) => t.tap(find.byTooltip('Back to all rooms'))),
      ('the system back gesture', (t) => t.binding.handlePopRoute()),
      ('losing the camera', (t) async => audio.show([bigKid])),
      ('the whole app going away', (t) => t.pumpWidget(const SizedBox())),
    ]) {
      testWidgets(
        'turns sideways without bars, and back after $how',
        (t) async {
          record(t);
          await open(t, size: const Size(390, 844));
          expect(last('setPreferredOrientations'), landscape);
          expect(
              last('setEnabledSystemUIMode'), 'SystemUiMode.immersiveSticky');
          expect(calls.length, 2);
          await act(t);
          await t.pumpAndSettle();
          expect(find.byType(ToyPictureScreen), findsNothing);
          expect(last('setPreferredOrientations'), isEmpty);
          expect(last('setEnabledSystemUIMode'), 'SystemUiMode.edgeToEdge');
          expect(calls.length, 4, reason: 'given back once');
        },
        variant: const TargetPlatformVariant(
            {TargetPlatform.android, TargetPlatform.iOS}),
      );
    }

    testWidgets('gives the screen back while dressing up', (t) async {
      record(t);
      await open(t);
      channel(t).actions.onDressUp();
      await t.pumpAndSettle();
      expect(last('setPreferredOrientations'), isEmpty);
      // The phone turns upright under it, which must not turn it back.
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      expect(last('setPreferredOrientations'), isEmpty);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(last('setPreferredOrientations'), landscape);
      await leave(t);
      expect(last('setPreferredOrientations'), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a tablet keeps its orientation', (t) async {
      record(t);
      await open(t, size: const Size(800, 1280));
      expect(calls.map((c) => c.method),
          ['SystemChrome.setEnabledSystemUIMode']);
      await leave(t);
      expect(calls.map((c) => c.method).toSet(),
          {'SystemChrome.setEnabledSystemUIMode'});
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a desktop window is left alone', (t) async {
      record(t);
      await open(t);
      await leave(t);
      expect(calls, isEmpty);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('a phone that refuses still shows the picture', (t) async {
      record(t, broken: true);
      await open(t);
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('pic')), findsOneWidget);
      await leave(t);
      expect(t.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}

class _Pops extends NavigatorObserver {
  _Pops(this.onGone);
  final VoidCallback onGone;

  void _count(Route<dynamic> route) {
    if (route is MaterialPageRoute && route.fullscreenDialog) onGone();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _count(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _count(route);
}
