import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/spacing.dart';
import '../../../core/theme/toy_theme.dart';
import '../models/channel_dress.dart';
import '../models/channel_palette.dart';
import 'dress_icons.dart';

/// Pick any colour as plastic. Null when nothing was chosen.
Future<ToyPlastic?> showColorSheet(
  BuildContext context, {
  required ToyPlastic worn,
}) =>
    showModalBottomSheet<ToyPlastic>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _ColorSheet(worn: worn),
    );

/// All hues in a circle: what stands for "any colour".
class ColorWheel extends StatelessWidget {
  const ColorWheel({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(width: 2, color: ToyColors.black),
          gradient: SweepGradient(colors: _hues),
        ),
      );
}

final _hues = [
  for (var hue = 0; hue <= 360; hue += 30)
    HSVColor.fromAHSV(1, hue % 360, 0.85, 0.95).toColor(),
];

class _ColorSheet extends StatefulWidget {
  const _ColorSheet({required this.worn});

  final ToyPlastic worn;

  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  // Kept apart from the colour, which forgets its hue as it gets pale.
  late double _hue, _strength, _value;
  late final TextEditingController _code;
  bool _wasGrey = false, _isWrong = false;

  @override
  void initState() {
    super.initState();
    _read(widget.worn.color ?? plasticSwatch(widget.worn));
    _code = TextEditingController(text: _plastic.name);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _read(Color color) {
    final hsv = HSVColor.fromColor(color);
    _hue = hsv.hue;
    _value = hsv.value.clamp(ToyPlastic.minValue, 1.0);
    final least = ToyPlastic.minSaturation(_value);
    _strength = ((hsv.saturation - least) / (1 - least)).clamp(0.0, 1.0);
  }

  ToyPlastic get _plastic =>
      ToyPlastic.own(_colorAt(_hue, _strength, _value));

  void _set({double? hue, double? strength, double? value}) {
    setState(() {
      _hue = hue ?? _hue;
      _strength = strength ?? _strength;
      _value = value ?? _value;
      _wasGrey = _isWrong = false;
    });
    _code.text = _plastic.name;
  }

  void _typed(String text) {
    final wish = ToyPlastic.colorIn(text);
    setState(() {
      _isWrong = wish == null && text.trim().length >= 7;
      _wasGrey = false;
      if (wish == null) return;
      final given = ToyPlastic.own(wish);
      _wasGrey = given.color != wish;
      _read(given.color!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final plastic = _plastic;
    final field = _Field(
      hue: _hue,
      strength: _strength,
      value: _value,
      onChanged: (strength, value) => _set(strength: strength, value: value),
    );
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 22,
            trackShape: const _HueTrack(),
            thumbColor: HSVColor.fromAHSV(1, _hue % 360, 1, 1).toColor(),
            thumbShape: const _Thumb(),
            overlayColor: Colors.transparent,
          ),
          child: Slider(
            value: _hue.clamp(0, 360),
            max: 360,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            semanticFormatterCallback: (v) => 'Hue ${v.round()} degrees',
            onChanged: (v) => _set(hue: v),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Sample(plastic),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: TextField(
                controller: _code,
                onChanged: _typed,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Colour code',
                  errorText: _isWrong ? 'A code looks like #3a7bd5.' : null,
                  helperText: _wasGrey
                      ? 'Grey is for lost rooms, so this is the nearest '
                          'colour.'
                      : null,
                  helperMaxLines: 4,
                  errorMaxLines: 4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(plastic),
          child: const Text('Use this colour'),
        ),
      ],
    );
    return Padding(
      // Stays above the keyboard.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, Spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your own colour', style: theme.textTheme.titleLarge),
            const SizedBox(height: Spacing.md),
            if (media.size.width > media.size.height && media.size.height < 560)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: SizedBox(height: 180, child: field)),
                  const SizedBox(width: Spacing.md),
                  Expanded(child: controls),
                ],
              )
            else ...[
              SizedBox(height: 200, child: field),
              const SizedBox(height: Spacing.sm),
              controls,
            ],
          ],
        ),
      ),
    );
  }
}

/// [strength] 0 is the palest that is still no grey at this [value].
Color _colorAt(double hue, double strength, double value) {
  final least = ToyPlastic.minSaturation(value);
  return HSVColor.fromAHSV(
    1,
    hue % 360,
    (least + (1 - least) * strength).clamp(0.0, 1.0),
    value,
  ).toColor();
}

/// All shades of one hue: pale to strong, dark to bright. Every place in it is
/// a colour that can be used.
class _Field extends StatelessWidget {
  const _Field({
    required this.hue,
    required this.strength,
    required this.value,
    required this.onChanged,
  });

  final double hue, strength, value;
  final void Function(double strength, double value) onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          void at(Offset p) {
            if (size.isEmpty) return;
            onChanged(
              (p.dx / size.width).clamp(0.0, 1.0),
              ui.lerpDouble(1, ToyPlastic.minValue,
                  (p.dy / size.height).clamp(0.0, 1.0))!,
            );
          }

          // Takes the finger at once, before the sheet can scroll with it.
          return RawGestureDetector(
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                      EagerGestureRecognizer.new, (_) {}),
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => at(e.localPosition),
              onPointerMove: (e) => at(e.localPosition),
              child: Semantics(
                image: true,
                label: 'Shades. The colour code below does the same.',
                child: CustomPaint(
                  size: size,
                  painter: _FieldPainter(hue, strength, value),
                ),
              ),
            ),
          );
        },
      );
}

class _FieldPainter extends CustomPainter {
  const _FieldPainter(this.hue, this.strength, this.value);

  final double hue, strength, value;

  static const _columns = 16, _rows = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final shape =
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18));
    final points = <Offset>[], colors = <Color>[], corners = <int>[];
    for (var y = 0; y <= _rows; y++) {
      for (var x = 0; x <= _columns; x++) {
        points.add(
            Offset(size.width * x / _columns, size.height * y / _rows));
        colors.add(_colorAt(hue, x / _columns,
            ui.lerpDouble(1, ToyPlastic.minValue, y / _rows)!));
        if (x == _columns || y == _rows) continue;
        final i = y * (_columns + 1) + x, below = i + _columns + 1;
        corners.addAll([i, i + 1, below, i + 1, below + 1, below]);
      }
    }
    final mesh = ui.Vertices(ui.VertexMode.triangles, points,
        colors: colors, indices: corners);
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawVertices(mesh, BlendMode.dst, Paint())
      ..restore();
    mesh.dispose();
    final down = (1 - value) / (1 - ToyPlastic.minValue);
    const r = 14.0;
    final at = Offset(
      (strength * size.width).clamp(r, math.max(r, size.width - r)),
      (down * size.height).clamp(r, math.max(r, size.height - r)),
    );
    _paintGrip(canvas, at, r, _colorAt(hue, strength, value));
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      hue != old.hue || strength != old.strength || value != old.value;
}

void _paintGrip(Canvas canvas, Offset at, double radius, Color color) => canvas
  ..drawCircle(at, radius, Paint()..color = ToyColors.black)
  ..drawCircle(at, radius - 2, Paint()..color = ToyColors.cream)
  ..drawCircle(at, radius - 5, Paint()..color = color);

class _HueTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _HueTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(
          rect.inflate(6), Radius.circular(rect.height / 2 + 6)),
      Paint()
        ..shader = LinearGradient(colors: _hues).createShader(rect),
    );
  }
}

class _Thumb extends SliderComponentShape {
  const _Thumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(32);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) =>
      _paintGrip(context.canvas, center, 16,
          sliderTheme.thumbColor ?? ToyColors.cream);
}

/// A piece of the plastic, with its edge and a word on it.
class _Sample extends StatelessWidget {
  const _Sample(this.plastic);

  final ToyPlastic plastic;

  @override
  Widget build(BuildContext context) {
    final p = ChannelPalette.of(plastic, ToyMode.of(context));
    return ExcludeSemantics(
      child: Container(
        width: 88,
        height: 56,
        padding: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: p.dark,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: p.base,
            borderRadius: BorderRadius.circular(16),
          ),
          child: FittedBox(
            child: Text(
              'Quiet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
