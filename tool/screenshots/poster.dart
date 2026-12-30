// Puts a picture of the app under a headline, for a store page or a video.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';

/// What is behind the app, and the words on it.
class Backdrop {
  const Backdrop(this.ground, this.ink);

  final Color ground, ink;

  static const cream = Backdrop(ToyColors.cream, ToyColors.black);
  static const tomato = Backdrop(ToyColors.tomato, ToyColors.cream);
  static const blue = Backdrop(Color(0xFF17506F), ToyColors.cream);
  static const mint = Backdrop(Color(0xFF9FDAD2), ToyColors.black);

  /// As dark as the app at night, but never its green: the app has to stand out.
  static const night = Backdrop(Color(0xFF3A1D4F), ToyColors.cream);
}

const _family = 'M PLUS Rounded 1c';

/// [text] no wider than [width], with lines about as long as each other: a
/// single word on the last one looks like a mistake.
TextPainter _words(String text, double size, Color color, double width,
    {TextAlign align = TextAlign.center}) {
  final words = TextPainter(
    text: TextSpan(
        text: text,
        style: TextStyle(
            fontFamily: _family,
            fontWeight: FontWeight.w900,
            fontSize: size,
            height: 1.12,
            color: color)),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width);
  final lines = words.computeLineMetrics().length;
  var narrow = width / 2, wide = width;
  while (lines > 1 && wide - narrow > 2) {
    final middle = (narrow + wide) / 2;
    words.layout(maxWidth: middle);
    if (words.computeLineMetrics().length > lines) {
      narrow = middle;
    } else {
      wide = middle;
    }
  }
  return words..layout(maxWidth: wide);
}

/// Where the headline and the app go on a poster of [size] pixels.
class PosterPlan {
  PosterPlan(this.size, Size app) {
    final short = size.shortestSide;
    margin = short * 0.055;
    headline = short * (size.width > size.height * 1.2 ? 0.07 : 0.082);
    // Two lines on anything upright, one on anything wide.
    words = Rect.fromLTWH(margin, margin, size.width - 2 * margin,
        headline * 1.12 * (size.width > size.height * 1.2 ? 1 : 2));
    final room = Rect.fromLTRB(margin, words.bottom + margin * 0.8,
        size.width - margin, size.height - margin);
    scale = math.min(room.width / app.width, room.height / app.height);
    final fitted = app * scale;
    screen = Rect.fromLTWH((size.width - fitted.width) / 2, room.top,
        fitted.width, fitted.height);
  }

  final Size size;
  late final double margin, headline;

  /// Pixels to a point of the app.
  late final double scale;
  late final Rect words, screen;

  Radius get radius => Radius.circular(size.shortestSide * 0.045);
}

/// A finger on the screen, in points of the app.
typedef Finger = ({Offset at, double strength});

/// Draws [app] on [backdrop] with [headline] above it.
void paintPoster(Canvas canvas, PosterPlan plan, ui.Image app,
    {required String headline,
    required Backdrop backdrop,
    Finger? finger,
    Rect? part}) {
  canvas.drawRect(Offset.zero & plan.size, Paint()..color = backdrop.ground);
  final words =
      _words(headline, plan.headline, backdrop.ink, plan.words.width);
  if (words.height > plan.words.height + 1) {
    throw StateError('"$headline" does not fit: make it shorter.');
  }
  words.paint(
      canvas,
      plan.words.center - Offset(words.width / 2, words.height / 2));
  final edge = plan.margin * 0.28;
  canvas.drawRRect(
      RRect.fromRectAndRadius(plan.screen, plan.radius).inflate(edge),
      Paint()..color = ToyColors.black);
  canvas
    ..save()
    ..clipRRect(RRect.fromRectAndRadius(plan.screen, plan.radius));
  paintApp(canvas, app, plan.screen, plan.scale, finger: finger, part: part);
  canvas.restore();
}

/// [part] is what of the app is in the picture, in its points; all of it when
/// null. It fills [to] either way.
void paintApp(Canvas canvas, ui.Image app, Rect to, double scale,
    {Finger? finger, Rect? part}) {
  canvas.drawImageRect(
      app,
      // A part seldom ends on a whole pixel: the picture is up to one larger
      // than asked for, and taking all of it would make a slow zoom tremble.
      Offset.zero &
          (part == null
              ? Size(app.width.toDouble(), app.height.toDouble())
              : to.size),
      to,
      Paint()..filterQuality = FilterQuality.medium);
  if (finger == null) return;
  final zoom = part == null ? 1.0 : to.width / scale / part.width;
  final at =
      to.topLeft + (finger.at - (part?.topLeft ?? Offset.zero)) * scale * zoom;
  final radius = 20 * scale * math.sqrt(zoom) * (1.25 - 0.25 * finger.strength);
  canvas
    ..drawCircle(at, radius,
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.45 * finger.strength))
    ..drawCircle(
        at,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * scale
          ..color = Color.fromRGBO(26, 18, 16, 0.55 * finger.strength));
}

/// The name of the app beside or above its mark.
void paintTitle(Canvas canvas, Rect box, ui.Image mark,
    {required String line, required Color ink, bool beside = false}) {
  final side = beside ? box.height * 0.42 : box.width * 0.34;
  final name = _words('Roomtone', side * (beside ? 0.42 : 0.4), ink, box.width,
      align: beside ? TextAlign.left : TextAlign.center);
  final below = _words(line, side * (beside ? 0.215 : 0.17), ink, box.width,
      align: beside ? TextAlign.left : TextAlign.center);
  final gap = side * 0.12;
  var y = box.center.dy - (side + gap + name.height + gap / 2 + below.height) / 2;
  final markAt = Rect.fromLTWH(
      beside ? box.left : box.center.dx - side / 2, y, side, side);
  canvas
    ..save()
    ..clipRRect(
        RRect.fromRectAndRadius(markAt, Radius.circular(side * 0.23)))
    ..drawImageRect(
        mark,
        Offset.zero & Size(mark.width.toDouble(), mark.height.toDouble()),
        markAt,
        Paint()..filterQuality = FilterQuality.high)
    ..restore();
  y += side + gap;
  double left(TextPainter words) =>
      beside ? box.left : box.center.dx - words.width / 2;
  name.paint(canvas, Offset(left(name), y));
  below.paint(canvas, Offset(left(below), y + name.height + gap / 2));
}

Future<ui.Image> drawImage(Size size, void Function(Canvas canvas) paint) {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  return recorder
      .endRecording()
      .toImage(size.width.round(), size.height.round());
}

Future<ui.Image> loadMark() async => decodeImageFromList(
    File('assets/branding/mark-playful-1024.png').readAsBytesSync());

Future<Uint8List> rawPixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();

/// The digest of all pixels that ffmpeg left in [file], which is gone then.
String digestIn(File file) {
  final digest = file.readAsStringSync().trim().split('=').last;
  file.deleteSync();
  return digest;
}

/// The files of one run, each with a note of what it shows, from which the
/// report says what is new.
class Gallery {
  Gallery(this.platform);

  final String platform;
  String get folder => 'build/pictures/$platform';

  /// Writes [image] as PNG without transparency, which the stores ask for, and
  /// with [web] as WebP too.
  Future<void> picture(String name, ui.Image image,
      {required String scene,
      required List<String> features,
      String? headline,
      bool web = false}) async {
    final pixels = await rawPixels(image);
    final size = '${image.width}x${image.height}';
    for (final file in ['$name.png', if (web) '$name.webp']) {
      final out = File('$folder/$file')..parent.createSync(recursive: true);
      final ffmpeg = await Process.start('ffmpeg', [
        '-y', '-loglevel', 'error', '-f', 'rawvideo', //
        '-pix_fmt', 'rgba', '-s', size, '-i', '-', '-frames:v', '1',
        ...file.endsWith('.png')
            ? const ['-pix_fmt', 'rgb24']
            : const ['-quality', '88'],
        out.path,
        if (file.endsWith('.png')) ...[
          '-map', '0:v', '-c:v', 'rawvideo', '-f', 'md5', '${out.path}.md5', //
        ],
      ]);
      ffmpeg.stdin.add(pixels);
      await ffmpeg.stdin.close();
      final error = await ffmpeg.stderr.transform(utf8.decoder).join();
      if (await ffmpeg.exitCode != 0) throw StateError(error);
    }
    note('$name.png',
        scene: scene,
        features: features,
        headline: headline,
        digest: digestIn(File('$folder/$name.png.md5')));
  }

  void note(String file,
      {required String scene,
      required List<String> features,
      required String digest,
      String? headline}) {
    File('$folder/.notes/${file.replaceAll('/', '_')}.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({
        'file': file,
        'scene': scene,
        'features': features,
        'headline': ?headline,
        'pixels': digest.substring(0, 16),
      }));
  }
}
