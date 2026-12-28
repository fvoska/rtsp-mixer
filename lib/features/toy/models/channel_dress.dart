import 'package:flutter/foundation.dart';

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

/// How one camera's channel looks. Remembered per camera.
@immutable
class ChannelDress {
  final ToyPlastic plastic;
  final ToySpeaker speaker;
  final ToyKnob knob;
  final ToySticker sticker;
  final ToyMuffler muffler;

  const ChannelDress({
    this.plastic = ToyPlastic.tomato,
    this.speaker = ToySpeaker.dots,
    this.knob = ToyKnob.block,
    this.sticker = ToySticker.none,
    this.muffler = ToyMuffler.sock,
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
  }) =>
      ChannelDress(
        plastic: plastic ?? this.plastic,
        speaker: speaker ?? this.speaker,
        knob: knob ?? this.knob,
        sticker: sticker ?? this.sticker,
        muffler: muffler ?? this.muffler,
      );

  Map<String, dynamic> toJson() => {
        'plastic': plastic.name,
        'speaker': speaker.name,
        'knob': knob.name,
        'sticker': sticker.name,
        'muffler': muffler.name,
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
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelDress &&
      plastic == other.plastic &&
      speaker == other.speaker &&
      knob == other.knob &&
      sticker == other.sticker &&
      muffler == other.muffler;

  @override
  int get hashCode => Object.hash(plastic, speaker, knob, sticker, muffler);
}
