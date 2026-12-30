// Films the app frame by frame: time only moves when a frame is taken, so a
// slow computer makes the same video as a fast one.
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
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

/// The camera goes to a spot and as close as [zoom], or with [Look.away] back to
/// all of the app. It glides there in [seconds], and then goes on coming a
/// little closer until the next one: a camera that stands still looks stuck.
class Look {
  const Look(this.at, Spot this.target, this.zoom, {this.seconds = 0.9});
  const Look.away(this.at, {this.seconds = 0.9})
      : target = null,
        zoom = 1;

  final double at, zoom, seconds;
  final Spot? target;
}

/// Where the camera is: what is in the middle, and how close.
typedef _Shot = ({Offset centre, double zoom});

class _Camera {
  _Camera(this.app, List<Look> looks)
      : _next = [...looks]..sort((a, b) => a.at.compareTo(b.at)),
        _from = (centre: app.center(Offset.zero), zoom: 1),
        _to = (centre: app.center(Offset.zero), zoom: 1);

  final Size app;
  final List<Look> _next;
  _Shot _from, _to;
  double _began = 0, _seconds = 1;

  /// How much closer it gets in a second while it waits.
  static const _creep = 0.035;

  bool get done => _next.isEmpty;

  _Shot _at(double now) {
    final t = Curves.easeInOutCubic
        .transform(((now - _began) / _seconds).clamp(0.0, 1.0));
    final waited =
        _to.zoom > 1 ? math.max(0.0, now - _began - _seconds * 0.8) : 0.0;
    return (
      centre: Offset.lerp(_from.centre, _to.centre, t)!,
      // Even steps look faster the farther away the camera is.
      zoom: math.exp(
          ui.lerpDouble(math.log(_from.zoom), math.log(_to.zoom), t)! +
              waited * _creep),
    );
  }

  /// What is in the picture [now], never beyond the edge of the app.
  Rect? see(WidgetTester tester, double now) {
    while (_next.isNotEmpty && _next.first.at <= now) {
      final look = _next.removeAt(0);
      _from = _at(now);
      // Aims at a middle it can have, or it would stop short at the edge.
      final half = app / look.zoom / 2;
      final middle = look.target?.call(tester) ?? app.center(Offset.zero);
      _to = (
        centre: Offset(
            middle.dx.clamp(half.width, app.width - half.width),
            middle.dy.clamp(half.height, app.height - half.height)),
        zoom: look.zoom,
      );
      _began = now;
      _seconds = look.seconds;
    }
    final (:centre, :zoom) = _at(now);
    if (zoom < 1.0001) return null;
    final size = app / zoom;
    return Offset(
            (centre.dx - size.width / 2).clamp(0.0, app.width - size.width),
            (centre.dy - size.height / 2)
                .clamp(0.0, app.height - size.height)) &
        size;
  }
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

/// How one frame gets its place in the video. [part] is what the camera sees of
/// the app, null for all of it.
typedef Framing = void Function(
    Canvas canvas, ui.Image app, Finger? finger, Rect? part);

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
  List<Look> looks = const [],
  int from = kSampleStart,
}) async {
  final camera = _Camera(appSize, looks);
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
    final part = camera.see(tester, now);
    await tester.runAsync(() async {
      final shown = await captureStage(tester, appSize,
          scale: part == null ? appScale : appScale * appSize.width / part.width,
          part: part);
      final image =
          await drawImage(size, (canvas) => frame(canvas, shown, finger, part));
      final pixels = await rawPixels(image);
      shown.dispose();
      image.dispose();
      ffmpeg.stdin.add(pixels);
      await ffmpeg.stdin.flush();
    });
    expect(tester.takeException(), isNull);
  }
  if (waiting.isNotEmpty || touch != null || !camera.done) {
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
