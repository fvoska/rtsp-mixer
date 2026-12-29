import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import 'channel_dress.dart';

enum ToyMode {
  night,
  day,

  /// Pure black ground: the plastic is almost black too.
  oled;

  static ToyMode of(BuildContext context) {
    if (ToyColors.of(context).ground == const Color(0xFF000000)) return oled;
    return Theme.of(context).brightness == Brightness.dark ? night : day;
  }
}

/// The colours one channel is moulded in right now.
@immutable
class ChannelPalette {
  const ChannelPalette({
    required this.base,
    required this.dark,
    required this.light,
    required this.ink,
    required this.keyInk,
    required this.lit,
    required this.unlit,
    required this.cap,
    required this.fill,
  });

  /// Face, the edge it stands on (also keys and speaker), and its top light.
  final Color base;
  final Color dark;
  final Color light;

  /// Words on [base], and bars above the trigger.
  final Color ink;

  /// Icons on [dark].
  final Color keyInk;

  /// Speaker holes.
  final Color lit;
  final Color unlit;

  /// The fader: its cap, and the slot below the cap.
  final Color cap;
  final Color fill;

  Color get capInk => ToyColors.black;

  static final _plastics = <ToyPlastic, (Color, Color, Color, Color)>{
    ToyPlastic.tomato: (
      Color(0xFFBC3928),
      Color(0xFF8F2618),
      Color(0xFFD75A47),
      ToyColors.cream
    ),
    ToyPlastic.sunflower: (
      Color(0xFFE0A21B),
      Color(0xFF9C6C08),
      Color(0xFFF3C04C),
      ToyColors.black
    ),
    ToyPlastic.sky: (
      Color(0xFF25709F),
      Color(0xFF17506F),
      Color(0xFF4A95C4),
      ToyColors.cream
    ),
    ToyPlastic.leaf: (
      Color(0xFF2B7856),
      Color(0xFF1A5239),
      Color(0xFF4FA37E),
      ToyColors.cream
    ),
    ToyPlastic.grape: (
      Color(0xFF6B4590),
      Color(0xFF4A2D68),
      Color(0xFF8B66B2),
      ToyColors.cream
    ),
    ToyPlastic.tangerine: (
      Color(0xFFDB7124),
      Color(0xFF98450B),
      Color(0xFFF29A57),
      ToyColors.black
    ),
    ToyPlastic.pink: (
      Color(0xFFDB7A9F),
      Color(0xFF9A4163),
      Color(0xFFF0A5C0),
      ToyColors.black
    ),
  };

  static const _dullFill = Color(0xFF6B5D54);

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
    return x > y ? x / y : y / x;
  }

  /// Face, edge, top light and words of [plastic], and whether its edge is so
  /// pale that icons on it are black.
  static (Color, Color, Color, Color, bool) _mould(ToyPlastic plastic) {
    if (_plastics[plastic] case (final a, final b, final c, final d)?) {
      return (a, b, c, d, false);
    }
    const white = Color(0xFFFFFFFF);
    var base = plastic.color ?? const Color(0xFFBC3928);
    final onCream = _contrast(ToyColors.cream, base) >= 4.6;
    if (!onCream) {
      // Between the two inks: a shade lighter, so that black reads.
      for (var i = 0; i < 12 && _contrast(ToyColors.black, base) < 4.6; i++) {
        base = Color.lerp(base, white, 0.04)!;
      }
    }
    final pale = base.computeLuminance() > 0.6;
    final hsv = HSVColor.fromColor(base);
    final deep = hsv.withSaturation(math.min(1, hsv.saturation + 0.1));
    var value = hsv.value * (pale ? 0.78 : 0.7);
    var dark = deep.withValue(value).toColor();
    for (var i = 0;
        i < 24 && !pale && _contrast(ToyColors.cream, dark) < 4.6;
        i++) {
      dark = deep.withValue(value *= 0.93).toColor();
    }
    return (
      base,
      dark,
      Color.lerp(base, white, pale ? 0.5 : 0.24)!,
      onCream ? ToyColors.cream : ToyColors.black,
      pale,
    );
  }

  /// [gone] is the grey of a lost room and wins over everything else.
  /// [accent] fills the fader, see [ToyColors.accent].
  factory ChannelPalette.of(
    ToyPlastic plastic,
    ToyMode mode, {
    bool hushed = false,
    bool gone = false,
    Color accent = ToyColors.yellow,
  }) {
    if (gone) return _gone(mode);
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    final oled = mode == ToyMode.oled;
    var (base, dark, light, ink, isPale) = _mould(plastic);
    if (oled) {
      const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
      ink = mix(light, white, 0.7);
      light = mix(light, black, 0.45);
      dark = mix(dark, black, 0.8);
      base = mix(base, black, 0.8);
    }
    if (hushed) {
      const night = Color(0xFF0B1416);
      base = mix(base, night, oled ? 0.5 : 0.62);
      dark = mix(dark, night, 0.72);
      light = mix(light, night, 0.55);
      ink = ToyColors.cream;
    }
    final pale = isPale && !hushed && !oled;
    return ChannelPalette(
      base: base,
      dark: dark,
      light: light,
      ink: ink,
      keyInk: pale ? ToyColors.black : ToyColors.cream,
      lit: pale ? ToyColors.black : ToyColors.cream,
      unlit: pale
          ? mix(dark, ToyColors.black, 0.2)
          : (oled ? light : base),
      cap: hushed ? const Color(0xFFCDBE9E) : ToyColors.cream,
      fill: hushed ? _dullFill : accent,
    );
  }

  /// A room that is switched off: its plastic with nearly all colour drained
  /// into the ground, so that only the rooms that are on stand out. Not the
  /// grey of [gone], which means that something is wrong. [toy] is the table
  /// it lies on.
  factory ChannelPalette.off(ToyPlastic plastic, ToyMode mode, ToyColors toy) {
    final trace = switch (mode) {
      ToyMode.night => 0.16,
      ToyMode.day => 0.2,
      ToyMode.oled => 0.1,
    };
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    final color = _mould(plastic).$1;
    final grey = HSLColor.fromColor(color).withSaturation(0).toColor();
    final base = mix(toy.ground, mix(grey, color, 0.35), trace);
    final dark = mix(toy.ground, const Color(0xFF000000), 0.22);
    return ChannelPalette(
      base: base,
      dark: dark,
      light: mix(base, const Color(0xFFFFFFFF), 0.15),
      ink: toy.soft,
      keyInk: toy.soft,
      lit: toy.soft,
      unlit: base,
      cap: const Color(0xFFCDBE9E),
      fill: _dullFill,
    );
  }

  static ChannelPalette _gone(ToyMode mode) {
    final (base, dark, light, ink) = switch (mode) {
      ToyMode.oled => (
          const Color(0xFF161919),
          const Color(0xFF0C0E0E),
          const Color(0xFF454B4C),
          const Color(0xFFF1E9DA),
        ),
      ToyMode.night => (
          const Color(0xFF545B5C),
          const Color(0xFF383E3F),
          const Color(0xFF707879),
          ToyColors.cream,
        ),
      ToyMode.day => (
          const Color(0xFFC5C9C6),
          const Color(0xFF8C9390),
          const Color(0xFFDDE0DD),
          ToyColors.black,
        ),
    };
    final ink2 = mode == ToyMode.day ? ToyColors.black : ToyColors.cream;
    return ChannelPalette(
      base: base,
      dark: dark,
      light: light,
      ink: ink,
      keyInk: ink2,
      lit: ink2,
      unlit: mode == ToyMode.oled ? light : base,
      cap: const Color(0xFFD9D2C2),
      fill: _dullFill,
    );
  }

  static ChannelPalette lerp(ChannelPalette a, ChannelPalette b, double t) {
    if (t <= 0 || a == b) return a;
    if (t >= 1) return b;
    Color mix(Color x, Color y) => Color.lerp(x, y, t) ?? y;
    return ChannelPalette(
      base: mix(a.base, b.base),
      dark: mix(a.dark, b.dark),
      light: mix(a.light, b.light),
      ink: mix(a.ink, b.ink),
      keyInk: mix(a.keyInk, b.keyInk),
      lit: mix(a.lit, b.lit),
      unlit: mix(a.unlit, b.unlit),
      cap: mix(a.cap, b.cap),
      fill: mix(a.fill, b.fill),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelPalette &&
      base == other.base &&
      dark == other.dark &&
      light == other.light &&
      ink == other.ink &&
      keyInk == other.keyInk &&
      lit == other.lit &&
      unlit == other.unlit &&
      cap == other.cap &&
      fill == other.fill;

  @override
  int get hashCode =>
      Object.hash(base, dark, light, ink, keyInk, lit, unlit, cap, fill);
}

/// Fades a channel from one state's plastic to the next.
class ChannelPaletteTween extends Tween<ChannelPalette> {
  ChannelPaletteTween({super.begin, super.end});

  @override
  ChannelPalette lerp(double t) => ChannelPalette.lerp(begin!, end!, t);
}
