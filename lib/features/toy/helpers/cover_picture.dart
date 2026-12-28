import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import '../../../core/helpers/inflate.dart';
import '../../../core/logging/app_logger.dart';

/// A cover is a square around the speaker, this many radii to either side.
const kCoverReach = 1.12;

/// Pixels of its side: enough for a phone, and small enough to keep.
const kCoverPixels = 224;

/// The same in a QR code, where every byte counts.
const _coverPixelsInCode = 104;

/// One stroke of the finger, in pixels of the picture.
class BrushStroke {
  BrushStroke({required this.erases, required this.width, required Offset from})
      : points = [from];

  final bool erases;
  final double width;
  final List<Offset> points;
}

typedef Offset = ui.Offset;

/// Draws [picture] at the origin in its own pixels: through [mask], where its
/// background was removed, and with what was rubbed out and brought back.
void paintCut(
  ui.Canvas canvas,
  ui.Image picture, {
  ui.Image? mask,
  List<BrushStroke> strokes = const [],
}) {
  final all = Offset.zero &
      ui.Size(picture.width.toDouble(), picture.height.toDouble());
  final smooth = ui.Paint()..filterQuality = ui.FilterQuality.medium;
  if (mask == null && strokes.isEmpty) {
    canvas.drawImageRect(picture, all, all, smooth);
    return;
  }
  canvas
    ..saveLayer(all, ui.Paint())
    ..drawImageRect(picture, all, all, smooth)
    ..saveLayer(all, ui.Paint()..blendMode = ui.BlendMode.dstIn);
  if (mask == null) {
    canvas.drawRect(all, ui.Paint());
  } else {
    canvas.drawImageRect(
        mask,
        Offset.zero & ui.Size(mask.width.toDouble(), mask.height.toDouble()),
        all,
        smooth);
  }
  for (final stroke in strokes) {
    final paint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = stroke.width
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..blendMode = stroke.erases ? ui.BlendMode.dstOut : ui.BlendMode.srcOver;
    if (stroke.points.length == 1) {
      canvas.drawPoints(ui.PointMode.points, stroke.points, paint);
    } else {
      final path = ui.Path()
        ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
      for (final p in stroke.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }
  canvas
    ..restore()
    ..restore();
}

/// Grows what is there by its width and makes it white.
final _rim = ui.ImageFilter.compose(
  outer: const ui.ColorFilter.matrix([
    0, 0, 0, 0, 255, //
    0, 0, 0, 0, 255, //
    0, 0, 0, 0, 255, //
    0, 0, 0, 14, -200, //
  ]),
  inner: ui.ImageFilter.blur(
      sigmaX: 0.04, sigmaY: 0.04, tileMode: ui.TileMode.decal),
);

/// [draw] with the white rim of a sticker around whatever shape it has. On a
/// canvas where the picture is about 2 across.
void paintWithRim(ui.Canvas canvas, void Function() draw) {
  canvas.saveLayer(const ui.Rect.fromLTRB(-2, -2, 2, 2),
      ui.Paint()..imageFilter = _rim);
  draw();
  canvas.restore();
  draw();
}

/// What there is to see of a drawing [width] by [height], or null when that is
/// nothing.
Future<ui.Rect?> visiblePart(
  void Function(ui.Canvas canvas) draw,
  double width,
  double height,
) async {
  const side = 128;
  final scale = side / math.max(width, height);
  final small = await _drawn(side, (canvas) {
    canvas.scale(scale);
    draw(canvas);
  });
  try {
    final data = (await small.toByteData())!;
    var left = side, top = side, right = -1, bottom = -1;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        if (data.getUint8((y * side + x) * 4 + 3) < 40) continue;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
      }
    }
    if (right < 0) return null;
    return ui.Rect.fromLTRB(
        left / scale,
        top / scale,
        math.min(width, (right + 1) / scale),
        math.min(height, (bottom + 1) / scale));
  } finally {
    small.dispose();
  }
}

Future<ui.Image> _drawn(int side, void Function(ui.Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final drawing = recorder.endRecording();
  try {
    return await drawing.toImage(side, side);
  } finally {
    drawing.dispose();
  }
}

/// Turns a drawing on a square with sides of 1 into text a dress can keep: the
/// colours as a JPEG, what is see-through packed beside it. A PNG would be five
/// times as long. Null when it cannot be done.
Future<String?> packCover(
  void Function(ui.Canvas canvas) draw, {
  int side = kCoverPixels,
}) async {
  ui.Image? sharp, full;
  try {
    final top = sharp = await _drawn(side, (canvas) {
      canvas.scale(side.toDouble());
      draw(canvas);
    });
    // JPEG knows no holes. The colours run out into them, or the edge of the
    // picture would get a rim of black.
    full = await _drawn(side, (canvas) {
      final all = ui.Rect.fromLTWH(0, 0, side * 1.0, side * 1.0);
      canvas.drawRect(all, ui.Paint()..color = const ui.Color(0xFF8A8078));
      for (final blur in const [24.0, 8.0, 3.0]) {
        canvas.drawImage(
            top,
            Offset.zero,
            ui.Paint()
              ..imageFilter = ui.ImageFilter.blur(
                  sigmaX: blur, sigmaY: blur, tileMode: ui.TileMode.decal));
      }
      canvas.drawImage(top, Offset.zero, ui.Paint());
    });
    final colours = await full.toByteData();
    final holes = await top.toByteData();
    if (colours == null || holes == null) return null;
    return coverIn(_packed(
      img.Image.fromBytes(
          width: side, height: side, bytes: colours.buffer, numChannels: 4),
      [for (var i = 3; i < side * side * 4; i += 4) holes.getUint8(i)],
      quality: 70,
    ));
  } catch (e) {
    appLog('LOOK', 'Could not keep the cover: $e');
    return null;
  } finally {
    sharp?.dispose();
    full?.dispose();
  }
}

/// Sixteen steps from hole to picture are plenty: two pixels to a byte.
String _packed(img.Image colours, List<int> alpha, {required int quality}) {
  final steps = Uint8List((alpha.length + 1) ~/ 2);
  for (var i = 0; i < alpha.length; i++) {
    steps[i ~/ 2] |= (alpha[i] / 17).round() << (i.isEven ? 4 : 0);
  }
  return '${base64.encode(img.encodeJpg(colours, quality: quality))}.'
      '${base64.encode(ZLibEncoder(level: 9).convert(steps))}';
}

/// Null for anything that is not a cover. From storage or another phone, so it
/// can be anything.
({Uint8List jpeg, Uint8List alpha, int side})? _parts(String data) {
  final parts = data.split('.');
  if (parts.length != 2) return null;
  final jpeg = base64.decode(parts[0]);
  if (jpeg.length < 4 || jpeg[0] != 0xFF || jpeg[1] != 0xD8) return null;
  const most = kCoverPixels * kCoverPixels;
  final steps = inflate(base64.decode(parts[1]), most: most ~/ 2);
  final side = math.sqrt(steps.length * 2).round();
  if (side < 16 || side.isOdd || side * side != steps.length * 2) return null;
  return (
    jpeg: jpeg,
    alpha: Uint8List.fromList([
      for (final two in steps) ...[(two >> 4) * 17, (two & 15) * 17],
    ]),
    side: side,
  );
}

/// [raw] when it can be a cover, otherwise null.
String? coverIn(Object? raw) {
  if (raw is! String || raw.isEmpty || raw.length > 90000) return null;
  try {
    return _parts(raw) == null ? null : raw;
  } catch (_) {
    return null;
  }
}

/// [data] in fewer bytes, for a QR code; null when that fails.
String? smallerCover(String data) {
  try {
    final cover = _parts(data);
    if (cover == null || cover.side <= _coverPixelsInCode) return data;
    final colours = img.decodeJpg(cover.jpeg);
    if (colours == null || colours.width != cover.side) return null;
    const side = _coverPixelsInCode;
    final holes = img.Image.fromBytes(
        width: cover.side,
        height: cover.side,
        bytes: cover.alpha.buffer,
        numChannels: 1);
    img.Image shrunk(img.Image image) => img.copyResize(image,
        width: side, height: side, interpolation: img.Interpolation.average);
    return _packed(
      shrunk(colours),
      [for (final p in shrunk(holes)) p.r.round().clamp(0, 255)],
      quality: 58,
    );
  } catch (e) {
    appLog('LOOK', 'Could not shrink a cover: $e');
    return null;
  }
}

final _opened = <String, Future<ui.Image?>>{};

/// The cover, ready to draw, kept for the next channel that asks. Null when it
/// cannot be drawn.
Future<ui.Image?> openCover(String data) {
  if (_opened.length > 16) _opened.remove(_opened.keys.first);
  return _opened[data] ??= _open(data);
}

Future<ui.Image?> _open(String data) async {
  ui.Image? colours;
  try {
    final cover = _parts(data);
    if (cover == null) return null;
    final buffer = await ui.ImmutableBuffer.fromUint8List(cover.jpeg);
    final about = await ui.ImageDescriptor.encoded(buffer);
    if (about.width != cover.side || about.height != cover.side) return null;
    colours = (await (await about.instantiateCodec()).getNextFrame()).image;
    final pixels = (await colours.toByteData())!.buffer.asUint8List();
    for (var i = 0; i < cover.alpha.length; i++) {
      final alpha = cover.alpha[i];
      for (var c = 0; c < 3; c++) {
        pixels[i * 4 + c] = pixels[i * 4 + c] * alpha ~/ 255;
      }
      pixels[i * 4 + 3] = alpha;
    }
    return await imageOf(pixels, cover.side, cover.side);
  } catch (e) {
    appLog('LOOK', 'Could not open a cover: $e');
    return null;
  } finally {
    colours?.dispose();
  }
}

/// From raw pixels, colours already multiplied by their alpha.
Future<ui.Image> imageOf(Uint8List rgba, int width, int height) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
      rgba, width, height, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}
