import 'package:flutter/widgets.dart' show StringCharacters, immutable;

import '../helpers/sticker_picture.dart';

/// The plastic a channel is moulded from. Grey is missing on purpose: a grey
/// channel always means the room is lost.
enum ToyPlastic { tomato, sunflower, tangerine, pink, grape, sky, leaf, cream }

/// The pattern of holes over the speaker.
enum ToySpeaker { dots, slots, sun, grid, rings, swirl, honeycomb, waves }

/// The cap on the fader.
enum ToyKnob { block, ball, car, brick, sun, flower, star, cloud }

/// What gets stuffed into the speaker while the channel is muted.
enum ToyMuffler { sock, cork, mitten, pillow, hat, pacifier, teddy, duck }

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

/// How one camera's channel looks. Remembered per camera.
@immutable
class ChannelDress {
  final ToyPlastic plastic;
  final ToySpeaker speaker;
  final ToyKnob knob;
  final ToyMuffler muffler;

  /// The sticker: any emoji this phone can draw, a picture (see [cutSticker]),
  /// or none. Never both.
  final String? emoji;
  final String? picture;

  const ChannelDress({
    this.plastic = ToyPlastic.tomato,
    this.speaker = ToySpeaker.dots,
    this.knob = ToyKnob.block,
    this.muffler = ToyMuffler.sock,
    this.emoji,
    this.picture,
  });

  /// Neighbours get plastics that are easy to tell apart, in the order rooms
  /// were added.
  static const _defaultOrder = [
    ToyPlastic.tomato,
    ToyPlastic.sunflower,
    ToyPlastic.sky,
    ToyPlastic.cream,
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
    bool noSticker = false,
  }) =>
      ChannelDress(
        plastic: plastic ?? this.plastic,
        speaker: speaker ?? this.speaker,
        knob: knob ?? this.knob,
        // There is one place for a sticker: a new one replaces the other.
        emoji: emoji ??
            (noSticker || picture != null ? null : this.emoji),
        picture: picture ??
            (noSticker || emoji != null ? null : this.picture),
        muffler: muffler ?? this.muffler,
      );

  Map<String, dynamic> toJson() => {
        'plastic': plastic.name,
        'speaker': speaker.name,
        'knob': knob.name,
        'muffler': muffler.name,
        'emoji': ?emoji,
        'picture': ?picture,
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
      plastic: pick(ToyPlastic.values, 'plastic'),
      speaker: pick(ToySpeaker.values, 'speaker'),
      knob: pick(ToyKnob.values, 'knob'),
      muffler: pick(ToyMuffler.values, 'muffler'),
      emoji: picture != null
          ? null
          : emojiIn(raw['emoji']) ?? _formerStickers[raw['sticker']],
      picture: picture,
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
      picture == other.picture;

  @override
  int get hashCode => 
      Object.hash(plastic, speaker, knob, muffler, emoji, picture);
}
