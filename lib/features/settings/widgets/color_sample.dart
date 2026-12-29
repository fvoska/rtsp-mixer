import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';

/// The three grounds the app can stand on.
enum ColorMode {
  light('Light'),
  dark('Dark'),
  oled('OLED');

  const ColorMode(this.label);
  final String label;

  /// The one on screen.
  static ColorMode of(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.brightness == Brightness.light) return light;
    return theme.scaffoldBackgroundColor == const Color(0xFF000000)
        ? oled
        : dark;
  }
}

/// The few colours that show what a theme is like.
typedef ColorSample = ({
  Color ground,
  Color card,
  Color ink,
  Color main,
  Color second,
});

/// [colors] as [look] wears them in [mode], without building the whole theme.
ColorSample colorSample(AppLook look, ColorMode mode, ThemeColors colors) {
  if (look == AppLook.toy) {
    final toy = switch (mode) {
      ColorMode.light => ToyColors.day,
      ColorMode.dark => ToyColors.night,
      ColorMode.oled => ToyColors.oled,
    }
        .dressed(colors);
    return (
      ground: toy.ground,
      card: toy.panel,
      ink: toy.ink,
      main: toy.accent,
      second: toy.key,
    );
  }
  final scheme = AppTheme.schemeFor(
    mode == ColorMode.light ? Brightness.light : Brightness.dark,
    oled: mode == ColorMode.oled,
    colors: colors,
  );
  return (
    ground: scheme.surfaceContainerLowest,
    card: scheme.surface,
    ink: scheme.onSurface,
    main: scheme.primary,
    second: scheme.secondary,
  );
}

/// The app in the three modes, very small: also the ones not on screen now.
class ColorPreview extends StatelessWidget {
  const ColorPreview({super.key, required this.look, required this.colors});

  final AppLook look;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Row(
          spacing: 10,
          children: [
            for (final mode in ColorMode.values)
              Expanded(child: _Tile(mode, colorSample(look, mode, colors))),
          ],
        ),
      );
}

class _Tile extends StatelessWidget {
  const _Tile(this.mode, this.sample);

  final ColorMode mode;
  final ColorSample sample;

  @override
  Widget build(BuildContext context) {
    final toy = context.isToy;
    Widget pill(Color color, double width) => Container(
          width: width,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(toy ? 7 : 3),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: sample.ground,
        borderRadius: BorderRadius.circular(toy ? 16 : 10),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              mode.label,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: sample.ink),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: sample.card,
              borderRadius: BorderRadius.circular(toy ? 10 : 5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                pill(sample.main, double.infinity),
                pill(sample.second, 26),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
