// The parts of the store video and the loops for the website.
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/toy/widgets/dress_option.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel_key.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_fader.dart';

import '../../../test/features/onboarding/setup_harness.dart';
import '../film.dart';
import '../poster.dart';
import '../stage.dart';
import 'scenes.dart';

Spot _key(String label) =>
    on((w) => w is ToyChannelKey && w.label == label);
/// The knob of a fader, by the volume written on it.
Spot _knob(String room) => (tester) => tester.getCenter(find.descendant(
    of: find.byWidgetPredicate(
        (w) => w is ToyFader && w.label == '$room volume'),
    matching: find.textContaining('%')));
Spot _option(String label) =>
    on((w) => w is DressOption && w.label.startsWith(label));

/// The channel of a room, [down] points below the middle of its name.
Spot _room(String room, [double down = 0]) => (tester) =>
    tester.getCenter(find.text(room).first) + Offset(0, down);

/// The room drops, or is back.
Change _connection(double at, String id, CameraConnectionStatus status) =>
    Change(at, (tester, app) {
      app.player.show([
        for (final c in app.player.state.value!.cameras)
          c.cameraId == id ? c.copyWith(connectionStatus: status) : c,
      ]);
    });

final _audible = [
  for (final room in eveningRooms) room.copyWith(isMuted: false),
];

/// One stretch of film. With a [headline] it is part of the store video, in
/// this order; with [loops] it is on the website, without words.
class Take {
  const Take(this.id, this.seconds,
      {required this.features,
      this.headline,
      this.backdrop = Backdrop.cream,
      this.rooms,
      this.act,
      this.cues = const [],
      this.looks = const [],
      this.loops = false});

  final String id;
  final double seconds;
  final List<String> features;
  final String? headline;
  final Backdrop backdrop;
  final List<CameraAudioState>? rooms;
  final Act? act;
  final List<Cue> cues;

  /// Where the camera goes in the store video. It is back in time for the next
  /// take. The loops stay still: they go round beside a text to read.
  final List<Look> looks;

  /// Ends as it began, so that it can go round and round.
  final bool loops;
}

final takes = [
  Take('sound', 6,
      headline: 'Hear every room at once',
      features: const ['listen-together', 'level-meter', 'last-minute'],
      rooms: _audible,
      looks: [
        Look(0.6, _room('Nursery', -20), 2.2, seconds: 1.2),
        Look(2.7, _room('Guest room', -20), 2.2, seconds: 1.6),
        const Look.away(4.7, seconds: 1.1),
      ],
      loops: true),
  Take('mix', 6,
      headline: 'Turn one down, mute another',
      features: const ['room-volume', 'mufflers'],
      backdrop: Backdrop.mint,
      rooms: _audible,
      cues: [
        Drag(0.8, _knob('Nursery'), const Offset(0, 52)),
        Tap(2.4, _key('Mute Guest room')),
        Tap(4.3, _key('Unmute Guest room')),
        Drag(4.7, _knob('Nursery'), const Offset(0, -52), seconds: 0.7),
      ],
      looks: [
        Look(0, _knob('Nursery'), 2.1, seconds: 0.9),
        // From the key that is tapped up to the sock in the speaker.
        Look(1.6, _room('Guest room', 100), 1.5, seconds: 0.9),
        const Look.away(4.5, seconds: 1.1),
      ],
      loops: true),
  Take('drop', 6,
      headline: 'If a room drops, it comes back',
      features: const ['honest-status', 'auto-reconnect'],
      backdrop: Backdrop.tomato,
      rooms: _audible,
      cues: [
        _connection(1, 'b', CameraConnectionStatus.reconnecting),
        _connection(4, 'b', CameraConnectionStatus.playing),
      ],
      looks: [
        Look(0, _room('Big kid room', -40), 2.4, seconds: 1.1),
        Look(1.8, (_) => const Offset(112, 40), 1.6, seconds: 0.9),
        Look(3, _room('Big kid room', -40), 2.4, seconds: 0.9),
        const Look.away(4.8, seconds: 1.1),
      ],
      loops: true),
  Take('picture', 4.5,
      headline: 'Have a look without getting up',
      features: const ['picture-preview'],
      backdrop: Backdrop.blue,
      rooms: _audible,
      act: showPictures({}),
      cues: [
        Tap(0.9, _key('Picture of Nursery')),
      ],
      looks: [
        Look(0, _key('Picture of Nursery'), 2, seconds: 0.9),
        // The cot in the picture that has opened by then.
        Look(1.2, (_) => const Offset(165, 160), 1.8, seconds: 1),
        const Look.away(3.1, seconds: 1.1),
      ]),
  Take('dress-up', 6,
      headline: 'Give every room its own look',
      features: const ['dress-up'],
      rooms: eveningRooms,
      act: scenes.firstWhere((s) => s.id == 'dress-up').act,
      cues: [
        Tap(1, _option('Grape plastic')),
        Tap(2.2, _option('Leaf plastic')),
        Tap(3.4, _option('Sky plastic')),
        Tap(4.8, _option('Tomato plastic')),
      ],
      looks: [
        Look(0, _option('Sky plastic'), 1.9, seconds: 0.9),
        // The finger picks on out of sight: the colour is what counts.
        Look(1.25, _room('Nursery', -50), 2, seconds: 1),
        const Look.away(4, seconds: 1.1),
      ],
      loops: true),
];

const _end = 'The end';
const _endSeconds = 3.5, _blend = 0.35;

final _gallery = Gallery('android');

Future<SetupHarness> _open(WidgetTester tester, Take take, Size size) async {
  final app = await openStage(tester,
      size: size, rooms: take.rooms, still: false, today: madeUpToday);
  await settle(tester);
  await take.act?.call(tester, app);
  await settle(tester);
  return app;
}

/// The video for the store page, 1080 by 1920.
void storeVideo() {
  const size = Size(1080, 1920), appSize = Size(360, 640);
  final parts = <(String, double)>[];
  final digests = <String>[];
  String part(String id) => '${_gallery.folder}/.parts/$id.mp4';
  final told = [for (final t in takes) if (t.headline != null) t];
  setUpAll(loadStageFonts);

  for (final take in told) {
    testWidgets('store video ${take.id}', (tester) async {
      final app = await _open(tester, take, appSize);
      final plan = PosterPlan(size, appSize);
      digests.add(await film(tester, app,
          out: part(take.id),
          size: size,
          appSize: appSize,
          appScale: plan.scale,
          seconds: take.seconds,
          cues: take.cues,
          looks: take.looks,
          frame: (canvas, shown, finger, part) => paintPoster(
              canvas, plan, shown,
              headline: take.headline!,
              backdrop: take.backdrop,
              finger: finger,
              part: part)));
      parts.add((part(take.id), take.seconds));
      await app.close(tester);
    });
  }

  testWidgets(_end, (tester) async {
    await tester.runAsync(() async {
      final mark = await loadMark();
      final card = await drawImage(size, (canvas) {
        canvas.drawRect(
            Offset.zero & size, Paint()..color = Backdrop.mint.ground);
        paintTitle(canvas, (Offset.zero & size).deflate(90), mark,
            line: tagline, ink: Backdrop.mint.ink);
      });
      final pixels = await rawPixels(card);
      digests.add(sha256.convert(pixels).toString());
      final raw = File('${_gallery.folder}/.parts/end.rgba')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(pixels);
      await ffmpeg([
        '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '1080x1920', //
        '-i', raw.path,
        '-vf', 'loop=${(_endSeconds * framesPerSecond).round() - 1}:1:0,'
            'fps=$framesPerSecond,setpts=N/$framesPerSecond/TB',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '14', //
        '-pix_fmt', 'yuv420p', part('end'),
      ]);
      parts.add((part('end'), _endSeconds));
      expect(parts, hasLength(told.length + 1), reason: 'a part is missing');

      // One after the other, each blending into the next.
      final blends = StringBuffer();
      var last = '0:v', at = 0.0;
      for (var i = 1; i < parts.length; i++) {
        at += parts[i - 1].$2 - _blend;
        blends.write('[$last][$i:v]xfade=transition=fade:duration=$_blend:'
            'offset=${at.toStringAsFixed(3)}[v$i];');
        last = 'v$i';
      }
      final out = File('${_gallery.folder}/play/video.mp4')
        ..parent.createSync(recursive: true);
      await ffmpeg([
        for (final (file, _) in parts) ...['-i', file],
        '-filter_complex', '$blends[$last]format=yuv420p[out]', //
        '-map', '[out]', '-r', '$framesPerSecond',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '16',
        '-movflags', '+faststart', out.path,
      ]);
      _gallery.note('play/video.mp4',
          scene: 'video',
          features: {for (final t in told) ...t.features}.toList(),
          headline: [for (final t in told) t.headline!, tagline].join(' / '),
          digest: sha256.convert(digests.join().codeUnits).toString());
    });
  });
}

/// The loops for the website: only the app, no words and no sound.
void websiteLoops() {
  const appSize = Size(390, 720), scale = 2.0;
  setUpAll(loadStageFonts);
  for (final take in takes) {
    if (!take.loops) continue;
    testWidgets('loop ${take.id}', (tester) async {
      final app = await _open(tester, take, appSize);
      final name = '${_gallery.folder}/website/loop-${take.id}';
      final whole = '${_gallery.folder}/.parts/loop-${take.id}.mp4';
      final digest = await film(tester, app,
          out: whole,
          size: appSize * scale,
          appSize: appSize,
          appScale: scale,
          seconds: take.seconds + 0.5,
          cues: take.cues,
          frame: (canvas, shown, finger, _) =>
              paintApp(canvas, shown, Offset.zero & appSize * scale, scale,
                  finger: finger));
      await tester.runAsync(() async {
        // The last half second blends into the first, so nothing jumps.
        final cut = '[0:v]split[a][b];'
            '[a]trim=0:0.5,setpts=PTS-STARTPTS[head];'
            '[b]trim=start=0.5,setpts=PTS-STARTPTS[body];'
            '[body][head]xfade=transition=fade:duration=0.5:'
            'offset=${take.seconds - 0.5},format=yuv420p[out]';
        Directory('${_gallery.folder}/website').createSync(recursive: true);
        await ffmpeg([
          '-i', whole, '-filter_complex', cut, '-map', '[out]', //
          '-r', '$framesPerSecond', '-c:v', 'libx264', '-preset', 'veryfast',
          '-crf', '18', '-movflags', '+faststart', '$name.mp4',
        ]);
        await ffmpeg(['-i', '$name.mp4', '-frames:v', '1', '$name.webp']);
      });
      _gallery.note('website/loop-${take.id}.mp4',
          scene: 'loop-${take.id}', features: take.features, digest: digest);
      await app.close(tester);
    });
  }
}
