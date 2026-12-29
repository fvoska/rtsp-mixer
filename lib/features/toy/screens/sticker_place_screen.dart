import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../helpers/placement.dart';
import '../helpers/sticker_picture.dart';
import '../models/channel_dress.dart';
import '../models/channel_palette.dart';
import '../widgets/toy_channel_art.dart';

/// Puts the sticker anywhere on and around the speaker, in any size and turned
/// any way. Pops with the new place, or null.
class StickerPlaceScreen extends StatefulWidget {
  const StickerPlaceScreen({super.key, required this.dress});

  final ChannelDress dress;

  static Route<StickerSpot> route(ChannelDress dress) =>
      MaterialPageRoute(builder: (_) => StickerPlaceScreen(dress: dress));

  @override
  State<StickerPlaceScreen> createState() => _StickerPlaceScreenState();
}

class _StickerPlaceScreenState extends State<StickerPlaceScreen> {
  /// Half the stage, in radii of the speaker.
  static const _half = 1.5;

  late Placement _lies = _placed(widget.dress.spot);
  double _startScale = 1, _startTurn = 0;
  ui.Image? _picture;

  static Placement _placed(StickerSpot spot) => Placement(
      at: Offset(spot.x, spot.y), scale: spot.scale, turn: spot.turn);

  StickerSpot get _spot => StickerSpot(
        x: _lies.at.dx,
        y: _lies.at.dy,
        scale: _lies.scale,
        turn: _lies.turn.remainder(2 * math.pi),
      );

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final data = widget.dress.picture;
    final picture = data == null ? null : await openSticker(data);
    if (mounted && picture != null) setState(() => _picture = picture);
  }

  void _change({
    Offset around = Offset.zero,
    Offset by = Offset.zero,
    double? scale,
    double? turn,
  }) =>
      setState(() => _lies = _lies.changed(
            around: around,
            by: by,
            scale: scale,
            turn: turn,
            least: StickerSpot.minScale,
            most: StickerSpot.maxScale,
            reach: (_) => StickerSpot.reach,
          ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Place the sticker')),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth > box.maxHeight;
            final side = math.max(
              120.0,
              math.min(
                460.0,
                wide
                    ? math.min(box.maxHeight - 24, box.maxWidth * 0.5)
                    : math.min(box.maxWidth - 32, box.maxHeight * 0.52),
              ),
            );
            // Apart from the stage, so that a finger there never scrolls.
            final controls = SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: _controls(),
                ),
              ),
            );
            final stage = SizedBox.square(dimension: side, child: _stage(side));
            return wide
                ? Row(children: [
                    const SizedBox(width: 16),
                    stage,
                    Expanded(child: controls),
                  ])
                : Column(children: [stage, Expanded(child: controls)]);
          }),
        ),
      );

  Widget _controls() {
    // From one half turn to the other, level in the middle.
    final turn = math.atan2(math.sin(_lies.turn), math.cos(_lies.turn));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text('Drag to move, two fingers to zoom and turn.',
            textAlign: TextAlign.center),
        Row(
          children: [
            const Icon(Icons.photo_size_select_small_rounded),
            Expanded(
              child: Slider(
                value: math.log(_lies.scale),
                min: math.log(StickerSpot.minScale),
                max: math.log(StickerSpot.maxScale),
                semanticFormatterCallback: (v) =>
                    'Size ${(math.exp(v) * 100).round()} percent',
                // In place, not away from the middle of the speaker.
                onChanged: (v) =>
                    _change(around: _lies.at, scale: math.exp(v)),
              ),
            ),
            const Icon(Icons.photo_size_select_large_rounded),
          ],
        ),
        Row(
          children: [
            const Icon(Icons.rotate_left_rounded),
            Expanded(
              child: Slider(
                value: turn.clamp(-math.pi, math.pi),
                min: -math.pi,
                max: math.pi,
                semanticFormatterCallback: (v) =>
                    'Turned ${(v * 180 / math.pi).round()} degrees',
                onChanged: (v) => _change(around: _lies.at, turn: v),
              ),
            ),
            const Icon(Icons.rotate_right_rounded),
          ],
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_spot),
          child: const Text('Stick it here'),
        ),
        TextButton(
          onPressed: () =>
              setState(() => _lies = _placed(StickerSpot.usual)),
          child: const Text('Back to the usual place'),
        ),
      ],
    );
  }

  Widget _stage(double side) {
    final unit = side / (2 * _half);
    Offset place(Offset p) => (p - Offset(side / 2, side / 2)) / unit;
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) {
          _change(
              around: _lies.at,
              scale: _lies.scale * math.exp(-e.scrollDelta.dy / 300));
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onScaleStart: (_) {
          _startScale = _lies.scale;
          _startTurn = _lies.turn;
        },
        onScaleUpdate: (d) => _change(
          around: place(d.localFocalPoint),
          by: d.focalPointDelta / unit,
          scale: d.pointerCount > 1 ? _startScale * d.scale : null,
          turn: d.pointerCount > 1
              ? _startTurn + steadyTurn(d.rotation)
              : null,
        ),
        child: Semantics(
          image: true,
          label: 'The sticker on the speaker',
          child: CustomPaint(
            painter: _PlacePainter(
              dress: widget.dress,
              spot: _spot,
              picture: _picture,
              palette: ChannelPalette.of(
                  widget.dress.plastic, ToyMode.of(context)),
              unit: unit,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlacePainter extends CustomPainter {
  _PlacePainter({
    required this.dress,
    required this.spot,
    required this.picture,
    required this.palette,
    required this.unit,
  });

  final ChannelDress dress;
  final StickerSpot spot;
  final ui.Image? picture;
  final ChannelPalette palette;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas
      ..clipRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(24)))
      ..drawRect(Offset.zero & size, paint..color = palette.base)
      ..translate(size.width / 2, size.height / 2)
      ..drawCircle(Offset.zero, unit, paint..color = palette.dark);
    final holes = SpeakerHoles(dress.speaker, unit);
    for (final ring in holes.rings) {
      canvas.drawPath(ring, paint..color = palette.unlit);
    }
    canvas.drawPath(holes.centre, paint..color = palette.lit);
    paintSticker(canvas, unit, spot,
        emoji: dress.emoji,
        picture: picture,
        isCut: isCutSticker(dress.picture ?? ''));
  }

  @override
  bool shouldRepaint(_PlacePainter old) =>
      spot != old.spot ||
      picture != old.picture ||
      palette != old.palette ||
      unit != old.unit;
}
