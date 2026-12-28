import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../monitoring/models/player_state.dart';
import '../models/channel_dress.dart';
import 'some_emojis.dart';

/// Chance behind "Surprise me", replaceable so tests can seed it.
final dressRandomProvider = Provider<Random>((_) => Random());

/// Whether the preview has to make up the room: a dropped or silent one would
/// be grey and hide the plastic. The screen says so while this is true.
bool needsSample(CameraAudioState? camera) =>
    camera == null || !camera.isLive || camera.isSuspiciouslySilent;

/// The room shown on the dress-up screen: the camera itself while it is live,
/// so the preview reacts to the room, otherwise a sample with some noise.
///
/// [volume] and [muted] are the preview's own and never leave the screen.
CameraAudioState previewRoom(
  CameraAudioState? camera, {
  required String id,
  required String name,
  double? volume,
  bool? muted,
}) {
  final room = camera != null && !needsSample(camera)
      ? camera
      : CameraAudioState(
          cameraId: id,
          cameraName: name,
          volume: camera?.volume ?? 70,
          isMuted: camera?.isMuted ?? false,
          connectionStatus: CameraConnectionStatus.playing,
          audioLevel: _sampleLevel,
          levelSource: LevelSource.pcm,
          levelHistory: sampleHistory,
        );
  return room.copyWith(volume: volume, isMuted: muted);
}

/// "Some noise" at the default trigger.
const _sampleLevel = 0.55;

/// A minute that was calm, stirred early on and is getting livelier now.
final List<double> sampleHistory = List.unmodifiable(() {
  const length = 240;
  var seed = 7;
  return [
    for (var i = 0; i < length; i++)
      () {
        seed = (seed * 73 + 41) % 101;
        final grain = seed / 101;
        final at = i * 48 / length;
        final now = max(0.0, 1 - (at - 41).abs() / 12) * _sampleLevel;
        final earlier = max(0.0, 1 - (at - 12).abs() / 3) * 0.4;
        return min(1.0, 0.06 + grain * 0.09 + now * (0.75 + grain * 0.35) + earlier);
      }(),
  ];
}());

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
