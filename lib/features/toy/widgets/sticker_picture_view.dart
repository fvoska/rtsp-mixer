import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../helpers/cover_picture.dart';
import '../helpers/sticker_picture.dart';

/// A picture of one's own, [size] across: as on a sticker, or as it lies on
/// a muted speaker.
class StickerPictureView extends StatefulWidget {
  const StickerPictureView(this.data, {super.key, required this.size})
      : isCover = false;

  const StickerPictureView.cover(this.data, {super.key, required this.size})
      : isCover = true;

  final String data;
  final double size;
  final bool isCover;

  @override
  State<StickerPictureView> createState() => _StickerPictureViewState();
}

class _StickerPictureViewState extends State<StickerPictureView> {
  late Future<ui.Image?> _picture = _open();

  Future<ui.Image?> _open() =>
      widget.isCover ? openCover(widget.data) : openSticker(widget.data);

  @override
  void didUpdateWidget(StickerPictureView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _picture = _open();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder(
          future: _picture,
          builder: (context, opened) {
            final picture = RawImage(image: opened.data, fit: BoxFit.cover);
            return widget.isCover || isCutSticker(widget.data)
                ? picture
                : ClipOval(child: picture);
          },
        ),
      );
}
