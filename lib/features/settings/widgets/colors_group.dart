import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/oklch.dart';
import '../../../core/theme/theme_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/widgets/color_sheet.dart';
import '../../toy/widgets/hue_slider.dart';
import 'color_sample.dart';
import 'setting_rows.dart';

/// A theme to start from, and what can be changed about it.
class ColorsGroup extends StatefulWidget {
  const ColorsGroup({
    super.key,
    required this.look,
    required this.colors,
    required this.onChanged,
  });

  final AppLook look;
  final ThemeColors colors;
  final ValueChanged<ThemeColors> onChanged;

  @override
  State<ColorsGroup> createState() => _ColorsGroupState();
}

class _ColorsGroupState extends State<ColorsGroup> {
  /// While a finger is on a slider. The app follows when it lets go: a new
  /// theme for every step would redraw everything, the running monitor too.
  ThemeColors? _held;

  static const _mains = [
    ('Peach', Color(0xFFFFC2A1)),
    ('Pink', Color(0xFFF9B9D0)),
    ('Lilac', Color(0xFFCDB8F5)),
    ('Blue', Color(0xFF9CCDF0)),
    ('Mint', Color(0xFF8FE0BE)),
    ('Straw', Color(0xFFE8E08A)),
  ];
  static const _seconds = [
    ('Plum', Color(0xFF85457A)),
    ('Indigo', Color(0xFF4F5FA8)),
    ('Blue', Color(0xFF25709F)),
    ('Green', Color(0xFF3F7550)),
    ('Brown', Color(0xFF7D5844)),
    ('Brick', Color(0xFF8A4438)),
  ];

  static final _hues = [
    for (var hue = 0; hue <= 360; hue += 30)
      Oklch(0.72, 0.12, hue.toDouble()).toColor(),
  ];

  void _hold(ThemeColors colors) => setState(() => _held = colors);

  void _letGo() {
    final held = _held;
    setState(() => _held = null);
    if (held != null) widget.onChanged(held);
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look, colors = _held ?? widget.colors;
    final mode = ColorMode.of(context);
    // OLED has no colour of its own, its cards have that of the night.
    final hue = colors.hue ??
        Oklch.of(colorSample(
                look,
                mode == ColorMode.light ? ColorMode.light : ColorMode.dark,
                const ThemeColors())
            .ground)
            .h;
    ColorSample show(ThemeColors c) => colorSample(look, mode, c);
    return LookGroup(
      title: 'Colours',
      note: 'The colours that mean something stay as they are: grey for a '
          'lost room, and the warnings.',
      children: [
        SettingBlock(
          title: 'Theme',
          reading: colors.isOwn
              ? '${colors.theme.label}, changed'
              : colors.theme.label,
          control: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              ColorPreview(look: look, colors: colors),
              _Themes(
                look: look,
                worn: colors.theme,
                onPick: (theme) =>
                    widget.onChanged(ThemeColors(theme: theme)),
              ),
            ],
          ),
        ),
        ExpansionTile(
          // The group draws the lines.
          shape: const Border(),
          collapsedShape: const Border(),
          initiallyExpanded: widget.colors.isOwn,
          title: const Text('Make it your own'),
          // The tile would write it in the ink of the title.
          subtitle: Text('Background, main and second colour',
              style: ListTileTheme.of(context).subtitleTextStyle),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingBlock(
              title: 'Background',
              explanation: mode == ColorMode.oled
                  ? 'OLED stays black. The colour shows on the cards.'
                  : 'It stays as light or as dark as it is, so that everything '
                      'can be read.',
              control: HueSlider(
                key: const ValueKey('background-hue'),
                hue: hue,
                colors: _hues,
                thumb: Oklch(0.72, 0.12, hue).toColor(),
                onChanged: (v) => _hold(colors.withBackground(hue: v)),
                onChangeEnd: (_) => _letGo(),
              ),
            ),
            SettingAmount(
              title: 'Strength',
              reading: switch (colors.strength) {
                < 0.45 => 'Soft',
                < 0.7 => 'Normal',
                _ => 'Strong',
              },
              value: colors.strength,
              min: 0,
              max: 1,
              divisions: 20,
              onChanged: (v) => _hold(colors.withBackground(strength: v)),
              onChangeEnd: (_) => _letGo(),
            ),
            SettingBlock(
              title: 'Main colour',
              explanation: look == AppLook.toy
                  ? 'Faders, big buttons and whatever is chosen.'
                  : 'Loud bars, volume, buttons and whatever is chosen.',
              control: _Dots(
                what: 'Main colour',
                theme: show(colors.withMain(null)).main,
                own: colors.ownMain,
                choices: _mains,
                shown: (c) => show(colors.withMain(c)).main,
                onPick: (c) => widget.onChanged(widget.colors.withMain(c)),
              ),
            ),
            SettingBlock(
              title: 'Second colour',
              explanation: look == AppLook.toy
                  ? 'Smaller keys, like the one that adds a room.'
                  : 'Badges, and the bar of a running session.',
              control: _Dots(
                what: 'Second colour',
                theme: show(colors.withSecond(null)).second,
                own: colors.ownSecond,
                choices: _seconds,
                shown: (c) => show(colors.withSecond(c)).second,
                onPick: (c) => widget.onChanged(widget.colors.withSecond(c)),
              ),
            ),
          ],
        ),
        if (widget.colors.isOwn)
          LookLink(
            icon: Icons.undo_rounded,
            title: 'Undo my changes',
            subtitle: 'Back to ${colors.theme.label} as it comes.',
            trailing: null,
            onTap: () =>
                widget.onChanged(ThemeColors(theme: widget.colors.theme)),
          ),
      ],
    );
  }
}

/// The ring around what is chosen.
BoxDecoration _ring(BuildContext context, bool on, BorderRadius radius) =>
    BoxDecoration(
      borderRadius: radius,
      border: Border.all(
        width: 3,
        color: on
            ? Theme.of(context).colorScheme.onSurface
            : Colors.transparent,
      ),
    );

class _Themes extends StatelessWidget {
  const _Themes(
      {required this.look, required this.worn, required this.onPick});

  final AppLook look;
  final ColorTheme worn;
  final ValueChanged<ColorTheme> onPick;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.5,
        child: LayoutBuilder(builder: (context, box) {
          const gap = 8.0;
          final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
          final columns =
              ((box.maxWidth + gap) / (96 * scale + gap)).floor().clamp(2, 6);
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final theme in ColorTheme.values)
                SizedBox(
                  width: math.max(0, width.floorToDouble()),
                  child: _theme(context, theme),
                ),
            ],
          );
        }),
      );

  Widget _theme(BuildContext context, ColorTheme theme) {
    final colors = ThemeColors(theme: theme);
    final light = colorSample(look, ColorMode.light, colors);
    final dark = colorSample(look, ColorMode.dark, colors);
    final toy = context.isToy;
    final radius = BorderRadius.circular(toy ? 16 : 10);
    return Semantics(
      button: true,
      selected: theme == worn,
      inMutuallyExclusiveGroup: true,
      label: '${theme.label} theme',
      onTap: () => onPick(theme),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: radius,
        onTap: () => onPick(theme),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: _ring(context, theme == worn, radius),
          child: Column(
            spacing: 4,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(toy ? 11 : 6),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      for (final sample in [light, dark])
                        Expanded(
                          child: ColoredBox(
                            color: sample.ground,
                            child: Center(
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: sample.main,
                                  shape: BoxShape.circle,
                                  // Like the fader in its slot: by day the
                                  // main colour can be that of the table.
                                  border: toy
                                      ? Border.all(
                                          width: 2, color: ToyColors.black)
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                theme.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontSize: 14, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The colour of the theme, a few to pick from, and any other.
class _Dots extends StatelessWidget {
  const _Dots({
    required this.what,
    required this.theme,
    required this.own,
    required this.choices,
    required this.shown,
    required this.onPick,
  });

  final String what;
  final Color theme;
  final Color? own;
  final List<(String, Color)> choices;

  /// A choice the way the mode on screen will wear it.
  final Color Function(Color) shown;
  final ValueChanged<Color?> onPick;

  @override
  Widget build(BuildContext context) {
    final other = own != null && !choices.any((c) => c.$2 == own);
    return Wrap(
      spacing: 2,
      runSpacing: 2,
      children: [
        _dot(context, 'as in the theme', theme, own == null,
            () => onPick(null)),
        for (final (name, color) in choices)
          _dot(context, name, shown(color), own == color, () => onPick(color)),
        _dot(context, 'your own', other ? shown(own!) : null, other,
            () => _any(context)),
      ],
    );
  }

  Future<void> _any(BuildContext context) async {
    final picked = await showColorSheet(context,
        worn: ToyPlastic.own(own ?? theme));
    if (picked?.color case final color?) onPick(color);
  }

  Widget _dot(BuildContext context, String name, Color? color, bool on,
          VoidCallback onTap) =>
      Semantics(
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        label: '$what, $name',
        onTap: onTap,
        excludeSemantics: true,
        child: InkResponse(
          radius: 26,
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(3),
            decoration: _ring(context, on, BorderRadius.circular(24)),
            child: color == null
                ? const ColorWheel(size: 36)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Theme.of(context).colorScheme.outline),
                    ),
                  ),
          ),
        ),
      );
}
