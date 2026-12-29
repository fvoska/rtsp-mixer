import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import 'cover_picture.dart';

/// Pixels of a sticker's side: sharp enough, and still small enough to travel
/// with the other settings.
const kStickerPixels = 160;

/// Whether [data] is a picture cut to its shape, packed like a cover. The first
/// stickers were square JPEGs, shown round on a white ground.
bool isCutSticker(String data) => data.contains('.');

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

/// [raw] when it can be the picture of a sticker, from storage or from another
/// phone, otherwise null.
String? stickerPictureIn(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  if (isCutSticker(raw)) return coverIn(raw);
  if (raw.length > 24000) return null;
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
  if (isCutSticker(data)) return openCover(data);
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
