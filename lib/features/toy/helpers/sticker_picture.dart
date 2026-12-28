import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../../core/logging/app_logger.dart';

/// Pixels of a sticker's side: sharp at its largest, and still small enough to
/// travel in a few QR codes with the other settings.
const kStickerPixels = 112;

/// Where the bytes of a picture come from; null when none was chosen.
/// Replaceable, because a test has no gallery.
final stickerSourceProvider = Provider<Future<Uint8List?> Function()>((ref) {
  return () async {
    final file = await FilePicker.pickFile(
        dialogTitle: 'Choose a picture', type: FileType.image);
    if (file == null) return null;
    final size = await file.length();
    if (size != null && size > 60 * 1024 * 1024) return null;
    return file.readAsBytes();
  };
});

/// The picture a person chose, turned the right way up and no larger than it
/// needs to be. Null when the system cannot read it.
Future<ui.Image?> openPicture(Uint8List bytes) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final shrink = math.min(1.0, 1600 / math.max(1, math.max(width, height)));
        return ui.TargetImageSize(
          width: math.max(1, (width * shrink).round()),
          height: math.max(1, (height * shrink).round()),
        );
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } catch (e) {
    appLog('LOOK', 'Could not read the picture: $e');
    return null;
  }
}

/// The part [from] of [picture] as text a dress can keep.
Future<String?> cutSticker(ui.Image picture, ui.Rect from) async {
  ui.Image? small;
  try {
    const side = kStickerPixels;
    final recorder = ui.PictureRecorder();
    final all = ui.Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
    ui.Canvas(recorder)
      // Behind a picture that is see-through in places.
      ..drawRect(all, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
      ..drawImageRect(picture, from, all,
          ui.Paint()..filterQuality = ui.FilterQuality.medium);
    final drawn = recorder.endRecording();
    small = await drawn.toImage(side, side);
    drawn.dispose();
    final pixels = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (pixels == null) return null;
    final jpeg = img.encodeJpg(
      img.Image.fromBytes(
        width: side,
        height: side,
        bytes: pixels.buffer,
        numChannels: 4,
      ),
      quality: 72,
    );
    return stickerPictureIn(base64.encode(jpeg));
  } catch (e) {
    appLog('LOOK', 'Could not cut the sticker: $e');
    return null;
  } finally {
    small?.dispose();
  }
}

/// [raw] when it can be the picture of a sticker, from storage or from another
/// phone, otherwise null.
String? stickerPictureIn(Object? raw) {
  if (raw is! String || raw.isEmpty || raw.length > 24000) return null;
  try {
    final bytes = base64.decode(raw);
    final isJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    return isJpeg ? raw : null;
  } catch (_) {
    return null;
  }
}

final _opened = <String, Future<ui.Image?>>{};

/// The picture of a sticker, ready to draw. Kept for the next channel that
/// asks. Null when it cannot be drawn.
Future<ui.Image?> openSticker(String data) {
  if (_opened.length > 24) _opened.remove(_opened.keys.first);
  return _opened[data] ??= _openSticker(data);
}

Future<ui.Image?> _openSticker(String data) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(base64.decode(data));
    final about = await ui.ImageDescriptor.encoded(buffer);
    // A few bytes can claim to be a huge picture.
    if (about.width > 512 || about.height > 512) return null;
    final codec = await about.instantiateCodec();
    return (await codec.getNextFrame()).image;
  } catch (e) {
    appLog('LOOK', 'Could not open a sticker: $e');
    return null;
  }
}

/// Which square of a picture is taken: how far in, and around where, as
/// fractions of the picture. It never leaves the picture.
class StickerCrop {
  const StickerCrop._(this.zoom, this.x, this.y);

  static const start = StickerCrop._(1, 0.5, 0.5);
  static const maxZoom = 8.0;

  final double zoom;
  final double x;
  final double y;

  /// The square, in pixels of a picture of [width] by [height].
  ui.Rect of(double width, double height) {
    final side = math.min(width, height) / zoom;
    double fit(double centre, double length) =>
        (centre * length).clamp(side / 2, length - side / 2);
    return ui.Rect.fromCenter(
      center: ui.Offset(fit(x, width), fit(y, height)),
      width: side,
      height: side,
    );
  }

  /// Zoomed to [to] and moved by [dx], [dy], both as shares of the side of the
  /// square on screen.
  StickerCrop changed(
    double width,
    double height, {
    double? to,
    double dx = 0,
    double dy = 0,
  }) {
    final next = to == null || !to.isFinite ? zoom : to.clamp(1.0, maxZoom);
    final side = math.min(width, height) / next;
    final now = of(width, height).center;
    final moved = StickerCrop._(
      next,
      (now.dx - (dx.isFinite ? dx : 0) * side) / width,
      (now.dy - (dy.isFinite ? dy : 0) * side) / height,
    ).of(width, height).center;
    return StickerCrop._(next, moved.dx / width, moved.dy / height);
  }
}
