import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';

/// All hues on a slider, 0 to 360.
class HueSlider extends StatelessWidget {
  const HueSlider({
    super.key,
    required this.hue,
    required this.colors,
    required this.thumb,
    required this.onChanged,
    this.onChangeEnd,
  });

  final double hue;

  /// The track, evenly spread. Which hue has which degrees is up to the caller.
  final List<Color> colors;
  final Color thumb;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) => SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 22,
          trackShape: _HueTrack(colors),
          thumbColor: thumb,
          thumbShape: const _Thumb(),
          overlayColor: Colors.transparent,
        ),
        child: Slider(
          value: hue.clamp(0, 360),
          max: 360,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          semanticFormatterCallback: (v) => 'Hue ${v.round()} degrees',
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      );
}

/// What a finger holds in a colour field: [color] in a black and cream ring.
void paintGrip(Canvas canvas, Offset at, double radius, Color color) => canvas
  ..drawCircle(at, radius, Paint()..color = ToyColors.black)
  ..drawCircle(at, radius - 2, Paint()..color = ToyColors.cream)
  ..drawCircle(at, radius - 5, Paint()..color = color);

class _HueTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _HueTrack(this.colors);

  final List<Color> colors;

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
        ..shader = LinearGradient(colors: colors).createShader(rect),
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
      paintGrip(context.canvas, center, 16,
          sliderTheme.thumbColor ?? ToyColors.cream);
}
