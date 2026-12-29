import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/oklch.dart';
import 'package:rtsp_mixer/core/theme/status_colors.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_palette.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';

Map<String, ThemeData> _toy(ThemeColors c) => {
      'day': ToyTheme.dayFor(c),
      'night': ToyTheme.darkFor(oled: false, colors: c),
      'oled': ToyTheme.darkFor(oled: true, colors: c),
    };

Map<String, ThemeData> _plain(ThemeColors c) => {
      'light': AppTheme.lightFor(c),
      'dark': AppTheme.darkFor(oled: false, colors: c),
      'black': AppTheme.darkFor(oled: true, colors: c),
    };

void _reads(Color ink, Color ground, double least, String what) =>
    expect(contrastOf(ink, ground), greaterThanOrEqualTo(least), reason: what);

/// What must hold whatever anybody picks.
void _check(ThemeColors colors, String what) {
  for (final MapEntry(key: mode, value: theme) in _toy(colors).entries) {
    final at = 'playful $mode, $what';
    final toy = theme.extension<ToyColors>()!, s = theme.colorScheme;
    final status = theme.extension<StatusColors>()!;
    for (final ground in [toy.ground, toy.panel]) {
      _reads(toy.ink, ground, 7, '$at: text');
      _reads(s.primary, ground, 4.5, '$at: links');
      _reads(s.error, ground, 4.5, '$at: errors');
      _reads(s.onSurfaceVariant, ground, 4.5, '$at: quiet text');
    }
    _reads(toy.soft, toy.ground, 4.5, '$at: quiet text on the table');
    for (final c in [status.live, status.connecting, status.warning]) {
      _reads(c, toy.panel, 4.5, '$at: status');
      _reads(c, toy.ground, 3, '$at: status on the table');
    }
    final toyMode = switch (mode) {
      'day' => ToyMode.day,
      'oled' => ToyMode.oled,
      _ => ToyMode.night,
    };
    for (final plastic in ToyPlastic.values) {
      final off = ChannelPalette.off(plastic, toyMode, toy);
      _reads(off.ink, off.base, 4.4, '$at: ${plastic.name} switched off');
    }
    _reads(toy.keyInk, toy.key, 4.5, '$at: keys');
    _reads(toy.onAccent, toy.accent, 4.5, '$at: main key');
    _reads(toy.displayInk, toy.display, 4.5, '$at: display');
    _reads(toy.accent, toy.display, 3, '$at: fader in its slot');
    _reads(s.onPrimary, s.primary, 4.5, '$at: on primary');
    expect(theme.scaffoldBackgroundColor == const Color(0xFF000000),
        mode == 'oled',
        reason: '$at: pure black is how rooms know the OLED mode');
    if (mode != 'oled') {
      final lost = mode == 'day'
          ? const Color(0xFFC5C9C6)
          : const Color(0xFF545B5C);
      expect(colorDistance(toy.ground, lost), greaterThan(0.044),
          reason: '$at: a lost room stands out');
      expect(colorDistance(toy.ground, ToyColors.yellow), greaterThan(0.075),
          reason: '$at: the warning display stands out');
    }
  }
  for (final MapEntry(key: mode, value: theme) in _plain(colors).entries) {
    final at = 'plain $mode, $what';
    final s = theme.colorScheme, status = theme.extension<StatusColors>()!;
    for (final ground in [s.surface, theme.scaffoldBackgroundColor]) {
      _reads(s.onSurface, ground, 7, '$at: text');
      _reads(s.onSurfaceVariant, ground, 4.5, '$at: quiet text');
      // As the original has it on its grey ground.
      _reads(s.primary, ground, 3.79, '$at: main colour');
      _reads(status.offline, ground, 4, '$at: trouble');
    }
    for (final (ink, ground) in [
      (s.onPrimary, s.primary),
      (s.onPrimaryContainer, s.primaryContainer),
      (s.onSecondaryContainer, s.secondaryContainer),
      (s.onInverseSurface, s.inverseSurface),
    ]) {
      _reads(ink, ground, 4.4, '$at: containers');
    }
    for (final trouble in [status.reconnecting, status.offline]) {
      expect(colorDistance(s.primary, trouble), greaterThan(0.079),
          reason: '$at: loud does not look like trouble');
    }
    expect(theme.scaffoldBackgroundColor == const Color(0xFF000000),
        mode == 'black', reason: at);
  }
}

void main() {
  test('nothing changes for whoever changes nothing', () {
    const colors = ThemeColors();
    expect(ToyTheme.dayFor(colors), same(ToyTheme.day));
    expect(ToyTheme.darkFor(oled: false, colors: colors), same(ToyTheme.night));
    expect(ToyTheme.darkFor(oled: true, colors: colors),
        same(ToyTheme.nightOled));
    expect(AppTheme.lightFor(colors), same(AppTheme.light));
    expect(AppTheme.darkFor(oled: false, colors: colors), same(AppTheme.dark));
    expect(
        AppTheme.darkFor(oled: true, colors: colors), same(AppTheme.darkOled));
  });

  test('the same colours give the same theme, not a new one', () {
    const plum = ThemeColors(theme: ColorTheme.plum);
    expect(ToyTheme.dayFor(plum),
        same(ToyTheme.dayFor(const ThemeColors(theme: ColorTheme.plum))));
    expect(ToyTheme.dayFor(plum), isNot(same(ToyTheme.day)));
  });

  for (final theme in ColorTheme.values) {
    test('${theme.label} can be read in every mode', () {
      _check(ThemeColors(theme: theme), theme.label);
    });
  }

  test('any background can be read in every mode', () {
    for (var hue = 0; hue < 360; hue += 15) {
      for (final strength in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        _check(
          ThemeColors(ownHue: hue.toDouble(), ownStrength: strength),
          'hue $hue, strength $strength',
        );
      }
    }
  });

  test('any main and second colour can be read in every mode', () {
    for (final value in [0.0, 0.42, 0.55, 0.7, 0.85, 1.0]) {
      for (final saturation in [0.0, 0.3, 0.7, 1.0]) {
        for (var hue = 0; hue < 360; hue += 30) {
          final color =
              HSVColor.fromAHSV(1, hue.toDouble(), saturation, value).toColor();
          _check(
            ThemeColors(ownHue: 60, ownMain: color, ownSecond: color),
            'colour $color',
          );
        }
      }
    }
  });

  test('a theme changes the background, the main and the second colour', () {
    const plum = ThemeColors(theme: ColorTheme.plum);
    final day = ToyTheme.dayFor(plum).extension<ToyColors>()!;
    expect(day.ground, isNot(ToyColors.day.ground));
    expect(day.accent, ColorTheme.plum.toy!.$1);
    expect(day.key, ColorTheme.plum.toy!.$2);
    expect(AppTheme.lightFor(plum).colorScheme.primary,
        isNot(AppTheme.light.colorScheme.primary));
  });

  test('what has a meaning keeps its colour', () {
    const colors = ThemeColors(
        theme: ColorTheme.ember, ownMain: Color(0xFF00FF00), ownHue: 90);
    for (final (mine, original) in [
      (_toy(colors), _toy(const ThemeColors())),
      (_plain(colors), _plain(const ThemeColors())),
    ]) {
      for (final mode in mine.keys) {
        expect(mine[mode]!.extension<StatusColors>(),
            original[mode]!.extension<StatusColors>());
        expect(mine[mode]!.colorScheme.error, original[mode]!.colorScheme.error);
      }
    }
  });

  group('what people picked', () {
    test('lies on top of the theme, and goes back to it', () {
      const plum = ThemeColors(theme: ColorTheme.plum);
      final own = plum.withMain(const Color(0xFF112233)).withBackground(hue: 9);
      expect(own.main(AppLook.plain), const Color(0xFF112233));
      expect(own.hue, 9);
      expect(own.strength, ColorTheme.plum.strength);
      expect(own.second(AppLook.toy), ColorTheme.plum.toy!.$2);
      expect(own.isOwn, isTrue);
      expect(own.withMain(null).main(AppLook.toy), ColorTheme.plum.toy!.$1);
    });

    test('is stored and travels with copied settings', () {
      const colors = ThemeColors(
        theme: ColorTheme.moss,
        ownHue: 200,
        ownStrength: 0.75,
        ownMain: Color(0xFFABCDEF),
        ownSecond: Color(0xFF010203),
      );
      const settings = AppSettings(colors: colors);
      expect(AppSettings.fromJson(settings.toJson()), settings);
      final copied = SettingsBundle.tryParse(
          const SettingsBundle(settings: settings).toFile());
      expect(copied!.settings.colors, colors);
    });

    test('from an older app or a damaged file is the original', () {
      expect(const AppSettings().colors, const ThemeColors());
      expect(AppSettings.fromJson(const {}).colors, const ThemeColors());
      for (final raw in [
        3,
        'plum',
        const [],
        const {
          'theme': 'disco',
          'hue': 'blue',
          'strength': null,
          'main': '#12',
          'second': 7,
        },
      ]) {
        expect(ThemeColors.fromJson(raw), const ThemeColors(), reason: '$raw');
      }
      final wild = ThemeColors.fromJson(const {'hue': 1e9, 'strength': -4});
      expect((wild.hue, wild.strength), (360, 0));
    });
  });
}
