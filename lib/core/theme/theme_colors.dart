import 'dart:ui' show Color, lerpDouble;

import 'package:flutter/foundation.dart';

import '../look/app_look.dart';
import 'oklch.dart';

/// The themes people start from. Each dresses both looks; the app's own is
/// [roomtone].
enum ColorTheme {
  roomtone('Roomtone'),
  blueberry('Blueberry', hue: 272, strength: 0.62,
      toy: (Color(0xFFFFC2A1), Color(0xFF4F5FA8)),
      plain: (Color(0xFF9DB4F7), Color(0xFFD59AD0))),
  plum('Plum', hue: 335, strength: 0.55,
      toy: (Color(0xFFF9B9D0), Color(0xFF85457A)),
      plain: (Color(0xFFEE9FD0), Color(0xFFA99BEA))),
  moss('Moss', hue: 142, strength: 0.53,
      toy: (Color(0xFFE8E08A), Color(0xFF3F7550)),
      plain: (Color(0xFF9FCB76), Color(0xFF6FBFC4))),
  cocoa('Cocoa', hue: 58, strength: 0.6,
      toy: (Color(0xFFF6D3A5), Color(0xFF7D5844)),
      plain: (Color(0xFFA9C48F), Color(0xFFC9A58E))),
  ember('Ember', hue: 24, strength: 0.58,
      toy: (Color(0xFFFFC9B0), Color(0xFF8A4438)),
      plain: (Color(0xFFF2A3BC), Color(0xFFC79AA8)));

  const ColorTheme(this.label,
      {this.hue, this.strength = 0.5, this.toy, this.plain});

  final String label;

  /// Of the background, in degrees. Null for the app's own.
  final double? hue;
  final double strength;

  /// Main and second colour in each look. The looks differ: in Plain the main
  /// colour writes words, next to words in the colours of trouble.
  final (Color, Color)? toy;
  final (Color, Color)? plain;
}

/// What people changed about the colours of the app: a [theme], and on top of
/// it whatever they picked themselves. Null means "as the theme has it".
///
/// Nothing in here is a finished colour. The themes make one of it for every
/// mode, so that text stays readable and what has a meaning (grey for a lost
/// room, the yellow display, the colours of trouble) stays unmistakable.
@immutable
class ThemeColors {
  const ThemeColors({
    this.theme = ColorTheme.roomtone,
    this.ownHue,
    this.ownStrength,
    this.ownMain,
    this.ownSecond,
  });

  final ColorTheme theme;
  final double? ownHue;
  final double? ownStrength;
  final Color? ownMain;
  final Color? ownSecond;

  double? get hue => ownHue ?? theme.hue;

  /// How colourful the background is, 0 to 1; 0.5 is the original.
  double get strength => ownStrength ?? theme.strength;

  Color? main(AppLook look) => ownMain ?? _pair(look)?.$1;
  Color? second(AppLook look) => ownSecond ?? _pair(look)?.$2;

  (Color, Color)? _pair(AppLook look) =>
      look == AppLook.toy ? theme.toy : theme.plain;

  /// Something was picked on top of the theme.
  bool get isOwn =>
      ownHue != null ||
      ownStrength != null ||
      ownMain != null ||
      ownSecond != null;

  /// The app as it comes.
  bool get isOriginal => theme == ColorTheme.roomtone && !isOwn;

  ThemeColors withBackground({double? hue, double? strength}) => ThemeColors(
        theme: theme,
        ownHue: hue ?? ownHue,
        ownStrength: strength ?? ownStrength,
        ownMain: ownMain,
        ownSecond: ownSecond,
      );

  /// Null goes back to the colour of the theme, as in [withSecond].
  ThemeColors withMain(Color? color) => ThemeColors(
        theme: theme,
        ownHue: ownHue,
        ownStrength: ownStrength,
        ownMain: color,
        ownSecond: ownSecond,
      );

  ThemeColors withSecond(Color? color) => ThemeColors(
        theme: theme,
        ownHue: ownHue,
        ownStrength: ownStrength,
        ownMain: ownMain,
        ownSecond: color,
      );

  /// A colour of the background family: [ground] is the original background it
  /// belongs to. Only hue and colourfulness change, never the lightness.
  /// [weakest] and [strongest] are times the original.
  Color tint(
    Color color, {
    required Color ground,
    required double weakest,
    required double strongest,
  }) {
    if (hue == null && strength == 0.5) return color;
    final c = Oklch.of(color), g = Oklch.of(ground);
    final s = strength.clamp(0.0, 1.0);
    final times = s < 0.5
        ? lerpDouble(weakest, 1, s * 2)!
        : lerpDouble(1, strongest, s * 2 - 1)!;
    return Oklch(c.l, c.c * times, hue == null ? c.h : c.h + hue! - g.h)
        .toColor();
  }

  Map<String, dynamic> toJson() => {
        'theme': theme.name,
        'hue': ?ownHue,
        'strength': ?ownStrength,
        if (ownMain case final c?) 'main': _hex(c),
        if (ownSecond case final c?) 'second': _hex(c),
      };

  /// Tolerant: whatever makes no sense is left out.
  factory ThemeColors.fromJson(Object? raw) {
    if (raw is! Map) return const ThemeColors();
    double? number(Object? v, double max) =>
        v is num && v.isFinite ? v.toDouble().clamp(0.0, max) : null;
    return ThemeColors(
      theme: ColorTheme.values.asNameMap()[raw['theme']] ?? ColorTheme.roomtone,
      ownHue: number(raw['hue'], 360),
      ownStrength: number(raw['strength'], 1),
      ownMain: _color(raw['main']),
      ownSecond: _color(raw['second']),
    );
  }

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static Color? _color(Object? raw) {
    if (raw is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(raw)) {
      return null;
    }
    return Color(0xFF000000 | int.parse(raw.substring(1), radix: 16));
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeColors &&
      theme == other.theme &&
      ownHue == other.ownHue &&
      ownStrength == other.ownStrength &&
      ownMain == other.ownMain &&
      ownSecond == other.ownSecond;

  @override
  int get hashCode =>
      Object.hash(theme, ownHue, ownStrength, ownMain, ownSecond);
}
