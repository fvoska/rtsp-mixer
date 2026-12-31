import 'dart:math' as math;

import 'package:flutter/painting.dart' show HSVColor;
import 'package:flutter/widgets.dart' show Color, StringCharacters, immutable;

import '../helpers/cover_picture.dart' show coverIn;
import '../helpers/sticker_picture.dart';

/// The plastic a channel is moulded from: one of [values], or a colour of
/// one's own. Never grey: a grey channel always means the room is lost.
@immutable
class ToyPlastic {
  const ToyPlastic._(this.name, [this.color]);

  /// Any colour, moved just far enough away from grey and from black.
  factory ToyPlastic.own(Color wish) {
    var color = wish.withValues(alpha: 1);
    if (!_isColourful(color)) {
      final hsv = HSVColor.fromColor(color);
      final value = hsv.value.clamp(minValue, 1.0);
      color = HSVColor.fromAHSV(
        1,
        // Without a hue of its own it becomes cream, not pink.
        hsv.saturation < 0.01 ? 42 : hsv.hue,
        math.max(hsv.saturation, minSaturation(value)),
        value,
      ).toColor();
    }
    final rgb = (color.toARGB32() & 0xFFFFFF).toRadixString(16);
    final name = '#${rgb.padLeft(6, '0')}';
    return ToyPlastic._(name, Color(color.toARGB32()));
  }

  static const tomato = ToyPlastic._('tomato');
  static const sunflower = ToyPlastic._('sunflower');
  static const tangerine = ToyPlastic._('tangerine');
  static const pink = ToyPlastic._('pink');
  static const grape = ToyPlastic._('grape');
  static const sky = ToyPlastic._('sky');
  static const leaf = ToyPlastic._('leaf');

  static const values = [tomato, sunflower, tangerine, pink, grape, sky, leaf];

  /// The darkest and the palest an own colour may be. The darker it is, the
  /// more saturated it has to be to be told from grey.
  static const minValue = 0.42;
  static double minSaturation(double value) =>
      0.17 + (0.92 - value).clamp(0.0, 0.5) * 0.66;

  static bool _isColourful(Color c) {
    final hsv = HSVColor.fromColor(c);
    // A little less than what is given, for rounding.
    return hsv.value >= minValue - 0.01 &&
        hsv.saturation >= minSaturation(hsv.value) - 0.015;
  }

  /// From storage or from another phone.
  static ToyPlastic parse(Object? raw) {
    // Cream was one of the seven until colours could be picked.
    if (raw == 'cream') return ToyPlastic.own(const Color(0xFFE9DCBE));
    for (final v in values) {
      if (v.name == raw) return v;
    }
    final color = raw is String ? colorIn(raw) : null;
    return color == null ? values.first : ToyPlastic.own(color);
  }

  /// "#1a2b3c", with or without the hash, or null.
  static Color? colorIn(String text) {
    final hex = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(text.trim());
    return hex == null ? null : Color(0xFF000000 | int.parse(hex[1]!, radix: 16));
  }

  /// What it is stored as.
  final String name;

  /// Only of an own colour.
  final Color? color;

  @override
  bool operator ==(Object other) => other is ToyPlastic && name == other.name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'ToyPlastic.$name';
}

/// The pattern of holes over the speaker.
enum ToySpeaker { dots, slots, sun, grid, rings, swirl, honeycomb, waves }

/// The cap on the fader.
enum ToyKnob { block, ball, car, brick, sun, flower, star, cloud }

/// What gets stuffed into the speaker while the channel is muted.
enum ToyMuffler { sock, mitten, pillow, hat, pacifier, teddy, duck }

final _pictures = RegExp(
    // The lint does not know the Unicode properties; Dart does.
    // ignore: valid_regexps
    r'\p{Extended_Pictographic}|\p{Regional_Indicator}|[0-9#*]\uFE0F?\u20E3',
    unicode: true);

/// The last emoji in [text], whole with skin tone and everything else that
/// belongs to it, or null when there is none. It comes from a keyboard, from
/// storage or from another phone, so it can be anything.
String? emojiIn(Object? text) {
  if (text is! String || text.length > 200) return null;
  for (final one in text.characters.toList().reversed) {
    if (one.length <= 40 && _pictures.hasMatch(one)) return one;
  }
  return null;
}

/// The drawn stickers there used to be, by the name they were stored under. A
/// room that wears one gets the emoji of the same thing.
const _formerStickers = {
  'moon': '🌙',
  'star': '⭐',
  'paw': '🐾',
  'leaf': '🍃',
  'wrench': '🔧',
  'heart': '❤️',
};

/// Where the sticker is on the channel: from the middle of the speaker, with
/// the radius of the speaker as the unit, so that it is at the same place on a
/// channel of any size and shape. The rest of a channel is words and keys.
@immutable
class StickerSpot {
  const StickerSpot({
    this.x = 0.74,
    this.y = 0.74,
    this.scale = 1,
    this.turn = -10 * math.pi / 180,
  });

  /// Low on the right, a little crooked.
  static const usual = StickerSpot();

  /// How far to any side.
  static const reach = 1.3;
  static const minScale = 0.5, maxScale = 3.0;

  final double x, y, scale, turn;

  static StickerSpot fromJson(Object? raw) {
    if (raw is! List || raw.length != 4) return usual;
    final [x, y, scale, turn] = [
      for (final v in raw) v is num && v.isFinite ? v.toDouble() : double.nan,
    ];
    if ((x + y + scale + turn).isNaN) return usual;
    return StickerSpot(
      x: x.clamp(-reach, reach),
      y: y.clamp(-reach, reach),
      scale: scale.clamp(minScale, maxScale),
      turn: turn.remainder(2 * math.pi),
    );
  }

  List<double> toJson() => [
        for (final v in [x, y, scale, turn]) (v * 1000).round() / 1000,
      ];

  @override
  bool operator ==(Object other) =>
      other is StickerSpot &&
      x == other.x &&
      y == other.y &&
      scale == other.scale &&
      turn == other.turn;

  @override
  int get hashCode => Object.hash(x, y, scale, turn);
}

/// How one camera's channel looks. Remembered per camera.
@immutable
class ChannelDress {
  final ToyPlastic plastic;
  final ToySpeaker speaker;
  final ToyKnob knob;
  final ToyMuffler muffler;

  /// The sticker: any emoji this phone can draw, a picture (see
  /// [stickerPictureIn]),
  /// or none. Never both.
  final String? emoji;
  final String? picture;

  /// The picture worn before the sticker of now, to come back to. Kept until
  /// another picture comes off; never the same as [picture].
  final String? lastPicture;
  final StickerSpot spot;

  /// A picture of one's own in place of [muffler]; see [packCover].
  final String? cover;

  const ChannelDress({
    this.plastic = ToyPlastic.tomato,
    this.speaker = ToySpeaker.dots,
    this.knob = ToyKnob.block,
    this.muffler = ToyMuffler.sock,
    this.emoji,
    this.picture,
    this.lastPicture,
    this.spot = StickerSpot.usual,
    this.cover,
  });

  /// Neighbours get plastics that are easy to tell apart, in the order rooms
  /// were added.
  static const _defaultOrder = [
    ToyPlastic.tomato,
    ToyPlastic.sunflower,
    ToyPlastic.sky,
    ToyPlastic.leaf,
    ToyPlastic.tangerine,
    ToyPlastic.grape,
    ToyPlastic.pink,
  ];

  /// What a camera wears until someone dresses it up.
  static ChannelDress defaultFor(int index) => ChannelDress(
        plastic: _defaultOrder[index.abs() % _defaultOrder.length],
      );

  ChannelDress copyWith({
    ToyPlastic? plastic,
    ToySpeaker? speaker,
    ToyKnob? knob,
    ToyMuffler? muffler,
    String? emoji,
    String? picture,
    StickerSpot? spot,
    String? cover,
    bool noSticker = false,
  }) {
    // There is one place for a sticker: a new one replaces the other.
    final worn =
        picture ?? (noSticker || emoji != null ? null : this.picture);
    return ChannelDress(
      plastic: plastic ?? this.plastic,
      speaker: speaker ?? this.speaker,
      knob: knob ?? this.knob,
      emoji: emoji ?? (noSticker || picture != null ? null : this.emoji),
      picture: worn,
      lastPicture: _notWorn(worn, this.picture) ?? _notWorn(worn, lastPicture),
      spot: spot ?? this.spot,
      muffler: muffler ?? this.muffler,
      cover: cover ?? (muffler == null ? this.cover : null),
    );
  }

  static String? _notWorn(String? worn, String? picture) =>
      picture == worn ? null : picture;

  Map<String, dynamic> toJson() => {
        'plastic': plastic.name,
        'speaker': speaker.name,
        'knob': knob.name,
        'muffler': muffler.name,
        'emoji': ?emoji,
        'picture': ?picture,
        'lastPicture': ?lastPicture,
        if (spot != StickerSpot.usual) 'spot': spot.toJson(),
        'cover': ?cover,
      };

  /// Tolerant: an unknown part keeps its default, the rest still applies.
  factory ChannelDress.fromJson(Object? raw) {
    if (raw is! Map) return const ChannelDress();
    T pick<T extends Enum>(List<T> values, String key) {
      final name = raw[key];
      for (final v in values) {
        if (v.name == name) return v;
      }
      return values.first;
    }

    final picture = stickerPictureIn(raw['picture']);
    return ChannelDress(
      plastic: ToyPlastic.parse(raw['plastic']),
      speaker: pick(ToySpeaker.values, 'speaker'),
      knob: pick(ToyKnob.values, 'knob'),
      muffler: pick(ToyMuffler.values, 'muffler'),
      emoji: picture != null
          ? null
          : emojiIn(raw['emoji']) ?? _formerStickers[raw['sticker']],
      picture: picture,
      lastPicture: _notWorn(picture, stickerPictureIn(raw['lastPicture'])),
      spot: StickerSpot.fromJson(raw['spot']),
      cover: coverIn(raw['cover']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelDress &&
      plastic == other.plastic &&
      speaker == other.speaker &&
      knob == other.knob &&
      muffler == other.muffler &&
      emoji == other.emoji &&
      picture == other.picture &&
      lastPicture == other.lastPicture &&
      spot == other.spot &&
      cover == other.cover;

  @override
  int get hashCode => Object.hash(plastic, speaker, knob, muffler, emoji,
      picture, lastPicture, spot, cover);
}
