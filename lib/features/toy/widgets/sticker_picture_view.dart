import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../helpers/sticker_picture.dart';

/// The picture on a sticker, round, [size] across.
class StickerPictureView extends StatefulWidget {
  const StickerPictureView(this.data, {super.key, required this.size});

  final String data;
  final double size;

  @override
  State<StickerPictureView> createState() => _StickerPictureViewState();
}

class _StickerPictureViewState extends State<StickerPictureView> {
  late Future<ui.Image?> _picture = openSticker(widget.data);

  @override
  void didUpdateWidget(StickerPictureView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _picture = openSticker(widget.data);
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder(
          future: _picture,
          builder: (context, opened) => ClipOval(
            child: RawImage(image: opened.data, fit: BoxFit.cover),
          ),
        ),
      );
}
