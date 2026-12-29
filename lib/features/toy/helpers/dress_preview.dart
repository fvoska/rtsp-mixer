import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../monitoring/helpers/audio_level_meter.dart';
import '../../monitoring/models/player_state.dart';
import '../models/channel_dress.dart';
import 'some_emojis.dart';

/// Chance behind "Surprise me", replaceable so tests can seed it.
final dressRandomProvider = Provider<Random>((_) => Random());

/// The first sample the preview shows: some noise, about to get louder.
const kSampleStart = 342;

/// How loud the made-up room is at its sample [n], one every
/// [kLevelPollInterval]. For ten seconds it stirs, gets loud and calms down,
/// then it is quiet for four, and the next time it is not quite the same.
double sampleLevel(int n) {
  const loudness = [0.9, 0.5, 0.75], length = 56, stirring = 40;
  final at = n % length;
  final swell = at < stirring
      ? sin(pi * at / stirring) * loudness[n ~/ length % loudness.length]
      : 0.0;
  final cry = 0.8 + 0.2 * sin(n * pi / 3);
  final grain = (n * 73 + 41) % 101 / 101;
  return (0.06 + grain * 0.08 + swell * cry).clamp(0.0, 1.0);
}

/// The room on the dress-up screen. Never the real one: that is quiet more
/// often than not, or lost and grey, and neither shows what can be picked.
///
/// [volume], [muted] and [plugged] are the preview's own and never leave the
/// screen. Pulled out, it is drawn as a lost room.
CameraAudioState previewRoom({
  required String id,
  required String name,
  required int sample,
  double volume = 70,
  bool muted = false,
  bool plugged = true,
}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: name,
      volume: volume,
      isMuted: muted,
      connectionStatus: plugged
          ? CameraConnectionStatus.playing
          : CameraConnectionStatus.error,
      audioLevel: sampleLevel(sample),
      levelSource: LevelSource.pcm,
      levelHistory: [
        for (var n = sample - kLevelHistoryCapacity + 1; n <= sample; n++)
          sampleLevel(n),
      ],
      levelSamples: sample + 1,
    );

/// How many of the five parts differ.
int dressDifference(ChannelDress a, ChannelDress b) => [
      a.plastic != b.plastic,
      a.speaker != b.speaker,
      a.knob != b.knob,
      (a.emoji, a.picture) != (b.emoji, b.picture),
      (a.muffler, a.cover) != (b.muffler, b.cover),
    ].where((differs) => differs).length;

/// A dress that differs from [current] in at least three parts and is not
/// [previous]. It takes a plastic nobody in [taken] wears whenever there is
/// one. Bounded: no redrawing until it fits.
ChannelDress surpriseDress({
  required ChannelDress current,
  required Set<ToyPlastic> taken,
  required Random random,
  ChannelDress? previous,
}) {
  T other<T>(Iterable<T> values, Set<T> not) {
    final left = [for (final v in values) if (!not.contains(v)) v];
    return left[random.nextInt(left.length)];
  }

  final free = {
    for (final p in ToyPlastic.values)
      if (!taken.contains(p) && p != current.plastic) p,
  };
  // Only the current plastic is left to this room: keep it.
  final keepPlastic = free.isEmpty && !taken.contains(current.plastic);
  final stickers = [for (final (_, emoji) in kSomeEmojis) emoji];
  // A picture was made for this room. Chance does not take it away.
  final own = current.picture != null, ownCover = current.cover != null;

  final parts = <ChannelDress Function(ChannelDress)>[
    (d) => d.copyWith(speaker: other(ToySpeaker.values, {current.speaker})),
    (d) => d.copyWith(knob: other(ToyKnob.values, {current.knob})),
    if (!own) (d) => d.copyWith(emoji: other(stickers, {current.emoji})),
    if (!ownCover)
      (d) => d.copyWith(muffler: other(ToyMuffler.values, {current.muffler})),
  ]..shuffle(random);
  final least = min(parts.length, keepPlastic ? 3 : 2);
  final count = least + random.nextInt(parts.length - least + 1);

  var dress = keepPlastic
      ? current
      : current.copyWith(
          plastic: other(
            free.isEmpty ? ToyPlastic.values : free,
            {current.plastic},
          ),
        );
  for (final change in parts.take(count)) {
    dress = change(dress);
  }
  if (dress == previous) {
    dress = own
        ? dress.copyWith(
            speaker:
                other(ToySpeaker.values, {current.speaker, dress.speaker}))
        : dress.copyWith(
            emoji: other(stickers, {current.emoji, dress.emoji}));
  }
  return dress;
}
