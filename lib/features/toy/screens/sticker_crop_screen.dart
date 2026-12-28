import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../helpers/sticker_picture.dart';

/// Move and zoom a picture under a round hole, like a profile picture. Pops
/// with what a dress can keep, or null.
class StickerCropScreen extends StatefulWidget {
  const StickerCropScreen({super.key, required this.picture});

  /// Disposed of by whoever opened this.
  final ui.Image picture;

  static Route<String> route(ui.Image picture) => MaterialPageRoute(
      builder: (_) => StickerCropScreen(picture: picture));

  @override
  State<StickerCropScreen> createState() => _StickerCropScreenState();
}

class _StickerCropScreenState extends State<StickerCropScreen> {
  StickerCrop _crop = StickerCrop.start;
  double _zoomBefore = 1;
  bool _busy = false;

  double get _w => widget.picture.width.toDouble();
  double get _h => widget.picture.height.toDouble();

  void _change({double? to, Offset moved = Offset.zero, double side = 1}) =>
      setState(() => _crop = _crop.changed(_w, _h,
          to: to, dx: moved.dx / side, dy: moved.dy / side));

  Future<void> _use() async {
    if (_busy) return;
    setState(() => _busy = true);
    final sticker = await cutSticker(widget.picture, _crop.of(_w, _h));
    if (!mounted) return;
    if (sticker != null) {
      Navigator.of(context).pop(sticker);
      return;
    }
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That picture could not be used.')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Move and zoom')),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth > box.maxHeight;
            final side = math.max(
              80.0,
              math.min(
                420.0,
                wide
                    ? math.min(box.maxHeight - 32, box.maxWidth / 2)
                    : math.min(box.maxWidth - 32, box.maxHeight - 190),
              ),
            );
            final controls = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.photo_size_select_small_rounded),
                    Expanded(
                      child: Slider(
                        value: _crop.zoom,
                        min: 1,
                        max: StickerCrop.maxZoom,
                        label: 'Zoom',
                        semanticFormatterCallback: (v) =>
                            'Zoom ${v.toStringAsFixed(1)} times',
                        onChanged: (v) => _change(to: v),
                      ),
                    ),
                    const Icon(Icons.photo_size_select_large_rounded),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _use,
                  child: const Text('Use as sticker'),
                ),
              ],
            );
            final picture = SizedBox.square(dimension: side, child: _hole(side));
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: wide
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          picture,
                          const SizedBox(width: 24),
                          Flexible(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 360),
                              child: controls,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        spacing: 16,
                        children: [picture, SizedBox(width: side, child: controls)],
                      ),
              ),
            );
          }),
        ),
      );

  Widget _hole(double side) => Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            _change(
                to: _crop.zoom * math.exp(-event.scrollDelta.dy / 200));
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _zoomBefore = _crop.zoom,
          onScaleUpdate: (d) => _change(
              to: _zoomBefore * d.scale,
              moved: d.focalPointDelta,
              side: side),
          child: Semantics(
            image: true,
            label: 'Your picture under a round frame',
            child: CustomPaint(
              painter: _HolePainter(
                widget.picture,
                _crop.of(_w, _h),
                context.toy.ground,
              ),
            ),
          ),
        ),
      );
}

class _HolePainter extends CustomPainter {
  const _HolePainter(this.picture, this.from, this.ground);

  final ui.Image picture;
  final Rect from;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final hole = Rect.fromCircle(
        center: all.center, radius: size.shortestSide / 2 - 4);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(all, const Radius.circular(20)))
      ..drawImageRect(
          picture, from, all, Paint()..filterQuality = FilterQuality.medium)
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(all)
          ..addOval(hole),
        Paint()..color = ground.withValues(alpha: 0.72),
      )
      ..restore()
      ..drawOval(
        hole,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
  }

  @override
  bool shouldRepaint(_HolePainter old) =>
      from != old.from || picture != old.picture || ground != old.ground;
}
