@TestOn('linux')
@Timeout(Duration(minutes: 1))
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:rtsp_mixer/features/monitoring/services/picture_stream.dart';

import '../../../support/libmpv.dart';

/// A test card from mpv itself, as wide as asked for.
String _card(int width, {int? seconds}) =>
    'av://lavfi:testsrc=size=${width}x90:rate=10'
    '${seconds == null ? '' : ':duration=$seconds'}';

void main() {
  final libmpv = findLibmpv();
  const channel = MethodChannel('com.alexmercerind/media_kit_video');

  group('with mpv', skip: libmpv == null ? kNoLibmpv : null, () {
    late PictureStream picture;
    late String source;
    final said = <String>[];

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      MediaKit.ensureInitialized(libmpv: libmpv);
      // The part that draws, which only exists in the app.
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'VideoOutputManager.Create') return null;
        final handle = int.parse((call.arguments as Map)['handle'] as String);
        scheduleMicrotask(() => messenger.handlePlatformMessage(
              channel.name,
              channel.codec.encodeMethodCall(MethodCall('VideoOutput.Resize', {
                'handle': handle,
                'id': 1,
                'rect': {'left': 0, 'top': 0, 'width': 1, 'height': 1},
              })),
              (_) {},
            ));
        return null;
      });
    });

    setUp(() {
      said.clear();
      source = _card(160);
      picture = PictureStream(
        player: Player(),
        cameraName: 'Nursery',
        url: source,
        tune: (np, {required pictureOnly}) async {
          await np.setProperty('vo', 'null');
          await np.setProperty('load-unsafe-playlists', 'yes');
        },
        onLate: () => said.add('late'),
        onStill: () => said.add('still'),
      );
      // The controller of a picture waits for the next frame.
      TestWidgetsFlutterBinding.instance
        ..handleBeginFrame(Duration.zero)
        ..handleDrawFrame();
    });
    tearDown(() => picture.dispose());

    /// Looks once a second, as the monitor does, until the picture is [width]
    /// wide. False when it is not within [seconds].
    Future<bool> becomes(int width, {int seconds = 10}) async {
      for (var i = 0; i < seconds * 4; i++) {
        if (i % 4 == 0) unawaited(picture.look(() => source));
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (await picture.native.getProperty('video-params/w') == '$width') {
          return true;
        }
      }
      return false;
    }

    test('follows its source to another quality and back', () async {
      await picture.open();
      expect(await becomes(160), isTrue);
      source = _card(320);
      expect(await becomes(320), isTrue);
      source = _card(160);
      expect(await becomes(160), isTrue);
      expect(said, isEmpty);
    });

    test('says that it stands still, and opens what it is told then', () async {
      picture.url = source = _card(160, seconds: 1);
      await picture.open();
      expect(await becomes(160), isTrue);
      final clock = Stopwatch()..start();
      while (said.isEmpty && clock.elapsed < const Duration(seconds: 20)) {
        await picture.look(() => said.isEmpty ? source : _card(320));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      expect(said, ['still']);
      expect(picture.url, _card(320));
      source = _card(320);
      expect(await becomes(320), isTrue);
    });
  });
}
