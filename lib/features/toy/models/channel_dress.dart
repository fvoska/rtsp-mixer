import 'package:flutter/widgets.dart' show StringCharacters, immutable;

import '../helpers/sticker_picture.dart';

/// The plastic a channel is moulded from. Grey is missing on purpose: a grey
/// channel always means the room is lost.
enum ToyPlastic { tomato, sunflower, tangerine, pink, grape, sky, leaf, cream }

/// The pattern of holes over the speaker.
enum ToySpeaker { dots, slots, sun, grid }

/// The cap on the fader.
enum ToyKnob { block, ball, car, brick }

enum ToySticker { none, moon, star, paw, leaf, wrench, heart }

/// What gets stuffed into the speaker while the channel is muted.
enum ToyMuffler { sock, cork, mitten }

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

/// How one camera's channel looks. Remembered per camera.
@immutable
class ChannelDress {
  final ToyPlastic plastic;
  final ToySpeaker speaker;
  final ToyKnob knob;
  final ToySticker sticker;
  final ToyMuffler muffler;

  /// Any emoji this phone can draw, stuck on in place of [sticker].
  final String? emoji;

  /// Or a picture of one's own; see [cutSticker].
  final String? picture;

  const ChannelDress({
    this.plastic = ToyPlastic.tomato,
    this.speaker = ToySpeaker.dots,
    this.knob = ToyKnob.block,
    this.sticker = ToySticker.none,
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
    ToySticker? sticker,
    ToyMuffler? muffler,
    String? emoji,
    String? picture,
  }) =>
      ChannelDress(
        plastic: plastic ?? this.plastic,
        speaker: speaker ?? this.speaker,
        knob: knob ?? this.knob,
        // There is one place for a sticker: a new one replaces the other kind.
        sticker: sticker ??
            (emoji == null && picture == null
                ? this.sticker
                : ToySticker.none),
        emoji: emoji ??
            (sticker == null && picture == null ? this.emoji : null),
        picture: picture ??
            (sticker == null && emoji == null ? this.picture : null),
        muffler: muffler ?? this.muffler,
      );

  Map<String, dynamic> toJson() => {
        'plastic': plastic.name,
        'speaker': speaker.name,
        'knob': knob.name,
        'sticker': sticker.name,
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

    return ChannelDress(
      plastic: pick(ToyPlastic.values, 'plastic'),
      speaker: pick(ToySpeaker.values, 'speaker'),
      knob: pick(ToyKnob.values, 'knob'),
      sticker: pick(ToySticker.values, 'sticker'),
      muffler: pick(ToyMuffler.values, 'muffler'),
      emoji: emojiIn(raw['emoji']),
      picture: stickerPictureIn(raw['picture']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelDress &&
      plastic == other.plastic &&
      speaker == other.speaker &&
      knob == other.knob &&
      sticker == other.sticker &&
      muffler == other.muffler &&
      emoji == other.emoji &&
      picture == other.picture;

  @override
  int get hashCode => 
      Object.hash(plastic, speaker, knob, sticker, muffler, emoji, picture);
}
