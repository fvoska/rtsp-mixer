import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';
import '../helpers/background_remover.dart';
import '../helpers/cover_picture.dart';
import '../helpers/placement.dart';
import '../helpers/sticker_picture.dart' show kStickerPixels;
import '../models/channel_dress.dart';
import '../models/channel_palette.dart';
import '../widgets/toy_channel_art.dart';

enum _Tool { move, erase, restore }

/// How much of the picture is left.
enum _Shape { whole, round, cut }

/// What a picture is made into.
enum PictureUse {
  /// What gets stuffed into a muted speaker.
  cover,

  /// A sticker, with a white rim.
  sticker,
}

/// Makes a picture into something for a channel: as it is, round, or without
/// its background, moved, turned and touched up by hand. Pops with what a
/// dress can keep, or null.
class PictureEditorScreen extends ConsumerStatefulWidget {
  const PictureEditorScreen({
    super.key,
    required this.picture,
    required this.dress,
    required this.use,
  });

  /// Disposed of by whoever opened this.
  final ui.Image picture;

  /// Of the channel it is for.
  final ChannelDress dress;
  final PictureUse use;

  static Route<String> route(
          ui.Image picture, ChannelDress dress, PictureUse use) =>
      MaterialPageRoute(
          builder: (_) =>
              PictureEditorScreen(picture: picture, dress: dress, use: use));

  @override
  ConsumerState<PictureEditorScreen> createState() => _PictureEditorScreenState();
}

class _PictureEditorScreenState extends ConsumerState<PictureEditorScreen> {
  _Shape _shape = _Shape.whole;
  ui.Image? _mask;
  bool _searching = false, _slow = false, _busy = false;
  Timer? _slowly;

  _Tool _tool = _Tool.move;

  /// What was rubbed out and brought back, apart for each shape.
  final _strokes = {for (final s in _Shape.values) s: <BrushStroke>[]};
  double _brush = 0.22;

  /// Where the picture lies. The middle of the speaker is the origin and its
  /// radius the unit.
  Placement _lies = const Placement();
  double _fitted = 1;
  bool _moved = false;

  double _startScale = 1, _startTurn = 0;
  bool _drawing = false;
  Offset? _finger;

  double get _w => widget.picture.width.toDouble();
  double get _h => widget.picture.height.toDouble();
  double get _scale => _lies.scale;
  bool get _isSticker => widget.use == PictureUse.sticker;
  ui.Image? get _shownMask => _shape == _Shape.cut ? _mask : null;
  List<BrushStroke> get _here => _strokes[_shape]!;

  @override
  void initState() {
    super.initState();
    _fitted = 1.96 / math.max(_w, _h);
    _lies = Placement(scale: _fitted);
    unawaited(_fit());
  }

  @override
  void dispose() {
    _slowly?.cancel();
    _mask?.dispose();
    super.dispose();
  }

  /// Lays what there is to see into the middle, unless it was moved by hand.
  Future<void> _fit() async {
    if (_moved) return;
    if (_shape == _Shape.round) {
      // Without gaps at the sides.
      setState(() {
        _fitted = 2.02 / math.min(_w, _h);
        _lies = Placement(scale: _fitted);
      });
      return;
    }
    final shape = _shape;
    try {
      final mask = _shownMask;
      final part = await visiblePart(
          (canvas) => paintCut(canvas, widget.picture, mask: mask), _w, _h);
      if (!mounted || _moved || part == null || shape != _shape) return;
      setState(() {
        _fitted = 1.96 / math.max(part.width, part.height);
        _lies = Placement(
            at: (Offset(_w / 2, _h / 2) - part.center) * _fitted,
            scale: _fitted);
      });
    } catch (e) {
      appLog('LOOK', 'Could not measure the picture: $e');
    }
  }

  Future<void> _setShape(_Shape shape) async {
    if (shape == _shape) return;
    setState(() {
      _shape = shape;
      _finger = null;
    });
    if (shape == _Shape.cut && _mask == null && !_searching) {
      setState(() => _searching = true);
      _slowly = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _slow = true);
      });
      final mask =
          await ref.read(backgroundRemoverProvider).find(widget.picture);
      _slowly?.cancel();
      if (!mounted) {
        mask?.dispose();
        return;
      }
      setState(() {
        _searching = _slow = false;
        _mask = mask;
        if (mask == null && _shape == _Shape.cut) _tool = _Tool.erase;
      });
      if (mask == null && _shape == _Shape.cut) {
        _say('No clear background found. Rub it out with your finger.');
      }
    }
    await _fit();
  }

  void _say(String words) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(words)));

  // Moving and drawing --------------------------------------------------------

  /// From the stage to a pixel of the picture.
  Offset _pixel(Offset p) => _lies.inside(p) + Offset(_w / 2, _h / 2);

  void _change({
    Offset around = Offset.zero,
    Offset by = Offset.zero,
    double? scale,
    double? turn,
  }) =>
      setState(() {
        _moved = true;
        _lies = _lies.changed(
          around: around,
          by: by,
          scale: scale,
          turn: turn,
          least: _fitted * 0.3,
          most: _fitted * 8,
          // Never so far that it cannot be reached any more.
          reach: (scale) => 1 + math.max(_w, _h) * scale / 2,
        );
      });

  void _stroke(Offset p) {
    _drawing = true;
    setState(() {
      _finger = p;
      _here.add(BrushStroke(
        erases: _tool == _Tool.erase,
        width: _brush / _scale,
        from: _pixel(p),
      ));
    });
  }

  void _onStart(ScaleStartDetails d, Offset Function(Offset) place) {
    _startScale = _scale;
    _startTurn = _lies.turn;
    if (_searching) return;
    if (d.pointerCount > 1) {
      // The first of two fingers left a dot before the second came.
      if (_drawing && _here.isNotEmpty && _here.last.points.length < 5) {
        _here.removeLast();
      }
      _drawing = false;
      setState(() => _finger = null);
    } else if (_tool != _Tool.move) {
      _stroke(place(d.localFocalPoint));
    }
  }

  void _onUpdate(
      ScaleUpdateDetails d, Offset Function(Offset) place, double unit) {
    if (_searching) return;
    final p = place(d.localFocalPoint);
    if (_drawing && d.pointerCount == 1) {
      setState(() {
        _finger = p;
        _here.last.points.add(_pixel(p));
      });
      return;
    }
    if (d.pointerCount == 1 && _tool != _Tool.move) return;
    _change(
      around: p,
      by: d.focalPointDelta / unit,
      scale: d.pointerCount > 1 ? _startScale * d.scale : null,
      turn: d.pointerCount > 1 ? _startTurn + steadyTurn(d.rotation) : null,
    );
  }

  Future<void> _use() async {
    if (_busy || _searching) return;
    setState(() => _busy = true);
    void draw(Canvas canvas) {
      // The square of the stage becomes a square of 1.
      canvas.scale(1 / (2 * kCoverReach));
      canvas.translate(kCoverReach, kCoverReach);
      _paintResult(canvas);
    }

    String? cover;
    String? wrong;
    try {
      if (await visiblePart(draw, 1, 1) == null) {
        wrong = 'Nothing is left of the picture.';
      } else {
        cover = await packCover(draw,
            side: _isSticker ? kStickerPixels : kCoverPixels);
      }
    } catch (e) {
      appLog('LOOK', 'Could not make the cover: $e');
    }
    if (!mounted) return;
    if (cover != null) {
      Navigator.of(context).pop(cover);
      return;
    }
    setState(() => _busy = false);
    _say(wrong ?? 'That picture could not be used.');
  }

  void _placed(Canvas canvas, VoidCallback draw) {
    canvas.save();
    _lies.apply(canvas);
    canvas.translate(-_w / 2, -_h / 2);
    draw();
    canvas.restore();
  }

  void _paintResult(Canvas canvas) {
    void picture() {
      canvas.save();
      if (_shape == _Shape.round) {
        canvas.clipPath(Path()
          ..addOval(Rect.fromCircle(center: Offset.zero, radius: 1)));
      }
      _placed(
          canvas,
          () => paintCut(canvas, widget.picture,
              mask: _shownMask, strokes: _here));
      canvas.restore();
    }

    _isSticker ? paintWithRim(canvas, picture) : picture();
  }

  // On screen -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(_isSticker ? 'Your own sticker' : 'When muted')),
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
            // The controls scroll on their own: a finger on the picture must
            // never move the page.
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
    final moves = _tool == _Tool.move;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        SegmentedButton<_Shape>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _Shape.whole, label: Text('As it is')),
            ButtonSegment(value: _Shape.round, label: Text('Round')),
            ButtonSegment(value: _Shape.cut, label: Text('Cut out')),
          ],
          selected: {_shape},
          onSelectionChanged: _busy ? null : (s) => _setShape(s.first),
        ),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: SegmentedButton<_Tool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: _Tool.move,
                    tooltip: 'Move',
                    icon: Icon(Icons.open_with_rounded),
                  ),
                  ButtonSegment(
                    value: _Tool.erase,
                    tooltip: 'Rub out',
                    icon: Icon(Icons.auto_fix_normal_rounded),
                  ),
                  ButtonSegment(
                    value: _Tool.restore,
                    tooltip: 'Bring back',
                    icon: Icon(Icons.brush_rounded),
                  ),
                ],
                selected: {_tool},
                onSelectionChanged: (s) => setState(() {
                  _tool = s.first;
                  _finger = null;
                }),
              ),
            ),
            IconButton(
              tooltip: 'Undo',
              onPressed: _here.isEmpty
                  ? null
                  : () => setState(() {
                        _here.removeLast();
                        _finger = null;
                      }),
              icon: const Icon(Icons.undo_rounded),
            ),
          ],
        ),
        Text(
          switch (_tool) {
            _Tool.move => 'Drag to move, two fingers to zoom and turn.',
            _Tool.erase => 'Rub out what should not be there.',
            _Tool.restore => 'Paint back what is missing.',
          },
          textAlign: TextAlign.center,
        ),
        Row(
          children: [
            Icon(moves
                ? Icons.photo_size_select_small_rounded
                : Icons.circle, size: moves ? 24 : 10),
            Expanded(
              child: moves
                  ? Slider(
                      // Even steps feel even: by how many times, not how much.
                      value: math
                          .log(_scale / _fitted)
                          .clamp(math.log(0.3), math.log(8)),
                      min: math.log(0.3),
                      max: math.log(8),
                      semanticFormatterCallback: (v) =>
                          'Size ${(math.exp(v) * 100).round()} percent',
                      onChanged: (v) => _change(scale: _fitted * math.exp(v)),
                    )
                  : Slider(
                      value: _brush,
                      min: 0.05,
                      max: 0.6,
                      semanticFormatterCallback: (v) =>
                          'Brush ${(v * 100).round()}',
                      onChanged: (v) => setState(() => _brush = v),
                    ),
            ),
            Icon(moves
                ? Icons.photo_size_select_large_rounded
                : Icons.circle, size: 24),
          ],
        ),
        FilledButton(
          onPressed: _busy || _searching ? null : _use,
          child: Text(_isSticker ? 'Use as sticker' : 'Use when muted'),
        ),
      ],
    );
  }

  Widget _stage(double side) {
    final unit = side / (2 * kCoverReach);
    Offset place(Offset p) => (p - Offset(side / 2, side / 2)) / unit;
    final palette = ChannelPalette.of(
        widget.dress.plastic, ToyMode.of(context),
        hushed: !_isSticker);
    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              _change(
                around: place(e.localPosition),
                scale: _scale * math.exp(-e.scrollDelta.dy / 300),
              );
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: _tool == _Tool.move
                ? null
                : (d) {
                    if (_searching) return;
                    _stroke(place(d.localPosition));
                    _drawing = false;
                  },
            onScaleStart: (d) => _onStart(d, place),
            onScaleUpdate: (d) => _onUpdate(d, place, unit),
            // The second finger ends the first one's gesture and starts a new
            // one, which looks at the stroke that was begun.
            onScaleEnd: (d) {
              if (d.pointerCount == 0) _drawing = false;
            },
            child: Semantics(
              image: true,
              label: _isSticker
                  ? 'Your picture as a sticker'
                  : 'Your picture on the speaker',
              child: CustomPaint(
                painter: _StagePainter(
                  editor: this,
                  palette: palette,
                  holes: _isSticker
                      ? null
                      : SpeakerHoles(widget.dress.speaker, unit),
                  unit: unit,
                ),
              ),
            ),
          ),
        ),
        if (_searching)
          ColoredBox(
            color: palette.dark.withValues(alpha: 0.8),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 14,
                  children: [
                    const LookSpinner(),
                    Text(
                      _slow
                          ? 'The first time takes longer: the phone loads what '
                              'it needs for this.'
                          : 'Looking for the background',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: ToyColors.cream, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What the picture is for, with the picture on it.
class _StagePainter extends CustomPainter {
  _StagePainter({
    required this.editor,
    required this.palette,
    required this.holes,
    required this.unit,
  });

  final _PictureEditorScreenState editor;
  final ChannelPalette palette;

  /// Of the speaker below; a sticker is made on plain plastic.
  final SpeakerHoles? holes;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas
      ..clipRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(24)))
      ..drawRect(Offset.zero & size, paint..color = palette.base)
      ..translate(size.width / 2, size.height / 2);
    if (holes case final holes?) {
      canvas.drawCircle(Offset.zero, unit, paint..color = palette.dark);
      for (final ring in holes.rings) {
        canvas.drawPath(ring, paint..color = palette.unlit);
      }
    }
    canvas.scale(unit);
    final picture = editor.widget.picture;
    if (editor._tool == _Tool.restore) {
      // Faintly, all that can be brought back.
      editor._placed(canvas, () {
        final all = Offset.zero &
            Size(picture.width.toDouble(), picture.height.toDouble());
        canvas.drawImageRect(picture, all, all,
            Paint()..color = const Color(0x55000000));
      });
    }
    editor._paintResult(canvas);
    if (editor._finger case final at? when editor._tool != _Tool.move) {
      canvas
        ..drawCircle(
            at,
            editor._brush / 2,
            Paint()
              ..color = ToyColors.black
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4 / unit)
        ..drawCircle(
            at,
            editor._brush / 2,
            Paint()
              ..color = ToyColors.cream
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2 / unit);
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) => true;
}
