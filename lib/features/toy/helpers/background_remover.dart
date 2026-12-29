import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import 'cover_picture.dart';

/// Finds the background of a picture. Everything happens on this device.
///
/// Android has a model for it (`CutOut.kt`). Everywhere else, and where that
/// finds nothing, only a background in one or two plain colours is recognised.
class BackgroundRemover {
  const BackgroundRemover({
    this.channel = const MethodChannel('tech.voska.rtsp_mixer/cutout'),
    this.isAndroid,
  });

  final MethodChannel channel;

  /// Null: as it is.
  final bool? isAndroid;

  /// What to keep of [picture] as the alpha of an image in the same
  /// proportions, or null when no background was found. Never throws.
  Future<ui.Image?> find(ui.Image picture) async {
    if (isAndroid ?? (!kIsWeb && Platform.isAndroid)) {
      try {
        final (rgba, width, height) = await _pixels(picture, 768);
        final mask = await channel.invokeMethod<Uint8List>('mask', {
          'rgba': rgba,
          'width': width,
          'height': height,
        }).timeout(const Duration(seconds: 90));
        if (mask != null && mask.length == width * height && _tells(mask)) {
          return await _image(mask, width, height);
        }
        appLog('LOOK', 'Nothing stands out in the picture');
      } catch (e) {
        appLog('LOOK', 'Could not look for the background: $e');
      }
    }
    try {
      final (rgba, width, height) = await _pixels(picture, 384);
      final mask =
          await compute(_plain, (rgba: rgba, width: width, height: height));
      return mask == null ? null : await _image(mask, width, height);
    } catch (e) {
      appLog('LOOK', 'Could not look for a plain background: $e');
      return null;
    }
  }

  static Future<(Uint8List, int, int)> _pixels(
      ui.Image picture, int longest) async {
    final scale =
        math.min(1.0, longest / math.max(picture.width, picture.height));
    final width = math.max(1, (picture.width * scale).round());
    final height = math.max(1, (picture.height * scale).round());
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      picture,
      ui.Rect.fromLTWH(
          0, 0, picture.width.toDouble(), picture.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final drawing = recorder.endRecording();
    final small = await drawing.toImage(width, height);
    drawing.dispose();
    try {
      return ((await small.toByteData())!.buffer.asUint8List(), width, height);
    } finally {
      small.dispose();
    }
  }

  static Future<ui.Image> _image(Uint8List mask, int width, int height) {
    final rgba = Uint8List(mask.length * 4);
    for (var i = 0; i < mask.length; i++) {
      rgba.fillRange(i * 4, i * 4 + 4, mask[i]);
    }
    return imageOf(rgba, width, height);
  }
}

/// Neither everything nor next to nothing.
bool _tells(Uint8List mask) {
  var kept = 0;
  for (final a in mask) {
    if (a > 127) kept++;
  }
  return kept > mask.length * 0.02 && kept < mask.length * 0.98;
}

Uint8List? _plain(({Uint8List rgba, int width, int height}) p) =>
    plainBackground(p.rgba, p.width, p.height);

/// The background when it is plain: what can be reached from the edge without
/// leaving the few colours the edge is made of. Null when there is none.
@visibleForTesting
Uint8List? plainBackground(Uint8List rgba, int width, int height) {
  if (width < 8 || height < 8 || rgba.length != width * height * 4) return null;
  double apart(int i, int r, int g, int b) {
    final dr = rgba[i * 4] - r, dg = rgba[i * 4 + 1] - g;
    final db = rgba[i * 4 + 2] - b;
    return math.sqrt(dr * dr + dg * dg + db * db);
  }

  bool isHole(int i) => rgba[i * 4 + 3] < 40;
  final edge = [
    for (var x = 0; x < width; x++) ...[x, (height - 1) * width + x],
    for (var y = 1; y < height - 1; y++) ...[y * width, y * width + width - 1],
  ];
  final found = <({int r, int g, int b, List<int> of})>[];
  for (final i in edge) {
    if (isHole(i)) continue;
    final (r, g, b) = (rgba[i * 4], rgba[i * 4 + 1], rgba[i * 4 + 2]);
    final near = found.where((c) => apart(i, c.r, c.g, c.b) < 26).firstOrNull;
    near == null ? found.add((r: r, g: g, b: b, of: [i])) : near.of.add(i);
  }
  final colours =
      found.where((c) => c.of.length > edge.length * 0.05).take(8).toList();
  final covered = colours.fold(0, (sum, c) => sum + c.of.length) +
      edge.where(isHole).length;
  if (covered < edge.length * 0.65) return null;

  final mask = Uint8List(width * height)..fillRange(0, width * height, 255);
  final next = <int>[];
  void visit(int i, int? from) {
    if (mask[i] == 0) return;
    if (!isHole(i)) {
      if (!colours.any((c) => apart(i, c.r, c.g, c.b) < 34)) return;
      if (from != null &&
          !isHole(from) &&
          apart(i, rgba[from * 4], rgba[from * 4 + 1], rgba[from * 4 + 2]) >
              20) {
        return;
      }
    }
    mask[i] = 0;
    next.add(i);
  }

  for (final i in edge) {
    visit(i, null);
  }
  while (next.isNotEmpty) {
    final i = next.removeLast(), x = i % width;
    if (x > 0) visit(i - 1, i);
    if (x < width - 1) visit(i + 1, i);
    if (i >= width) visit(i - width, i);
    if (i < width * (height - 1)) visit(i + width, i);
  }
  if (!_tells(mask)) return null;
  // The outermost pixels are half background: away with them, and a soft edge.
  int around(Uint8List of, int i) {
    final x = i % width;
    var kept = of[i], count = 1;
    for (final (there, next) in [
      (x > 0, i - 1),
      (x < width - 1, i + 1),
      (i >= width, i - width),
      (i < width * (height - 1), i + width),
    ]) {
      if (!there) continue;
      kept += of[next];
      count++;
    }
    return kept ~/ count;
  }

  final inner = Uint8List.fromList([
    for (var i = 0; i < mask.length; i++) around(mask, i) < 255 ? 0 : 255,
  ]);
  final soft = Uint8List.fromList([
    for (var i = 0; i < inner.length; i++) around(inner, i),
  ]);
  return soft;
}

/// Replaceable, because a test has no phone.
final backgroundRemoverProvider =
    Provider<BackgroundRemover>((ref) => const BackgroundRemover());
