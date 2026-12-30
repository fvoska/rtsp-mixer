// Films the app frame by frame: time only moves when a frame is taken, so a
// slow computer makes the same video as a fast one.
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/audio_level_meter.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/toy/helpers/dress_preview.dart';

import '../../test/features/onboarding/setup_harness.dart';
import 'poster.dart';
import 'stage.dart';

const framesPerSecond = 30;

/// Something that happens [at] a moment, in seconds.
sealed class Cue {
  const Cue(this.at);
  final double at;
}

/// Where a finger goes down, looked up at that moment.
typedef Spot = Offset Function(WidgetTester tester);

/// The middle of the one widget that fits, moved by [off].
Spot on(bool Function(Widget widget) fits, {Offset off = Offset.zero}) =>
    (tester) => tester.getCenter(find.byWidgetPredicate(fits)) + off;

/// A finger that taps.
class Tap extends Cue {
  const Tap(super.at, this.target);
  final Spot target;
}

/// A finger that goes down on [target] and moves by [by] for [seconds].
class Drag extends Cue {
  const Drag(super.at, this.target, this.by, {this.seconds = 0.9});
  final Spot target;
  final Offset by;
  final double seconds;
}

/// Anything else, like a room that drops.
class Change extends Cue {
  const Change(super.at, this.change);
  final FutureOr<void> Function(WidgetTester tester, SetupHarness app) change;
}

/// How loud each made-up room is at its sample [n].
double _loudness(String id, int n) => switch (id) {
      'a' => sampleLevel(n),
      'b' => 0.05 + sampleLevel(n + 90) * 0.42,
      'd' => 0.04 + sampleLevel(n + 150) * 0.3,
      _ => 0.05 + sampleLevel(n * 7 % 16 + 40) * 0.3,
    };

/// The rooms at sample [n], with the volumes and mutes they have by then.
List<CameraAudioState> roomsAt(List<CameraAudioState> rooms, int n) => [
      for (final room in rooms)
        room.isLive
            ? room.copyWith(
                audioLevel: _loudness(room.cameraId, n),
                levelSource: LevelSource.pcm,
                levelSamples: n + 1,
                levelHistory: [
                  for (var i = n - kLevelHistoryCapacity + 1; i <= n; i++)
                    _loudness(room.cameraId, i),
                ],
              )
            : room.copyWith(audioLevel: 0),
    ];

/// How one frame gets its place in the video.
typedef Framing = void Function(
    Canvas canvas, ui.Image app, Finger? finger, double seconds);

/// Films [seconds] of the app into [out].mp4.
///
/// Returns the digest of all pixels, by which a later run knows whether the
/// video would look the same.
Future<String> film(
  WidgetTester tester,
  SetupHarness app, {
  required String out,
  required Size size,
  required Size appSize,
  required double appScale,
  required double seconds,
  required Framing frame,
  List<Cue> cues = const [],
  int from = kSampleStart,
}) async {
  final waiting = [...cues]..sort((a, b) => a.at.compareTo(b.at));
  final digest = File('$out.md5');
  late Process ffmpeg;
  late Future<String> errors;
  await tester.runAsync(() async {
    File(out).parent.createSync(recursive: true);
    ffmpeg = await Process.start('ffmpeg', [
      '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgba', //
      '-s', '${size.width.round()}x${size.height.round()}',
      '-r', '$framesPerSecond', '-i', '-',
      '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '10',
      '-pix_fmt', 'yuv420p', out,
      // Hashing here would take longer than drawing.
      '-map', '0:v', '-c:v', 'rawvideo', '-f', 'md5', digest.path,
    ]);
    errors = ffmpeg.stderr.transform(utf8.decoder).join();
  });

  TestGesture? touch;
  Offset start = Offset.zero, by = Offset.zero;
  double began = 0, ends = 0, seen = -9;
  var spot = Offset.zero;
  var sample = from - 1;
  final frames = (seconds * framesPerSecond).round();
  for (var i = 0; i < frames; i++) {
    final now = i / framesPerSecond;
    final due = from + (now * 1000 / kLevelPollInterval.inMilliseconds).floor();
    if (due != sample) {
      sample = due;
      final rooms = app.player.state.value?.cameras ?? const [];
      if (rooms.isNotEmpty) app.player.show(roomsAt(rooms, sample));
    }
    if (touch != null) {
      final share = ends == began ? 1.0 : (now - began) / (ends - began);
      spot = start + by * Curves.easeInOut.transform(share.clamp(0.0, 1.0));
      if (by != Offset.zero) await touch.moveTo(spot);
      if (now >= ends) {
        await touch.up();
        touch = null;
      }
      seen = now;
    }
    while (waiting.isNotEmpty && waiting.first.at <= now) {
      switch (waiting.removeAt(0)) {
        case Change(:final change):
          await change(tester, app);
        case Tap(:final target):
          start = spot = target(tester);
          by = Offset.zero;
          (began, ends, seen) = (now, now + 0.18, now);
          touch = await tester.startGesture(start);
        case Drag(:final target, by: final way, seconds: final length):
          start = spot = target(tester);
          by = way;
          (began, ends, seen) = (now, now + length, now);
          touch = await tester.startGesture(start);
      }
    }
    await tester.pump(
        const Duration(microseconds: Duration.microsecondsPerSecond ~/ 30));
    final fade = 1 - ((now - seen) / 0.25);
    final finger = fade > 0 ? (at: spot, strength: fade.clamp(0.0, 1.0)) : null;
    await tester.runAsync(() async {
      final shown = await captureStage(tester, appSize, scale: appScale);
      final image =
          await drawImage(size, (canvas) => frame(canvas, shown, finger, now));
      final pixels = await rawPixels(image);
      shown.dispose();
      image.dispose();
      ffmpeg.stdin.add(pixels);
      await ffmpeg.stdin.flush();
    });
    expect(tester.takeException(), isNull);
  }
  if (waiting.isNotEmpty || touch != null) {
    throw StateError('$out ends before its last cue.');
  }
  await tester.runAsync(() async {
    await ffmpeg.stdin.close();
    if (await ffmpeg.exitCode != 0) throw StateError(await errors);
  });
  return digestIn(digest);
}

/// Runs ffmpeg on finished files.
Future<void> ffmpeg(List<String> arguments) async {
  final done =
      await Process.run('ffmpeg', ['-y', '-loglevel', 'error', ...arguments]);
  if (done.exitCode != 0) throw StateError('${done.stderr}');
}
