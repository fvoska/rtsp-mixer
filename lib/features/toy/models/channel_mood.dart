import 'package:flutter/foundation.dart';

import '../../monitoring/models/player_state.dart';

/// What a channel has to tell. Shared by both looks so they can never word or
/// rank a state differently.
enum ChannelState {
  live,

  /// First connection.
  connecting,

  /// Was live, dropped, trying again.
  reconnecting,

  /// Connected but no sound arrives: may be broken.
  silent,

  /// The camera does not answer.
  lost,
}

/// How loud a room is, in words.
enum SoundWord { quiet, someNoise, loud }

/// [threshold] is the user's activity trigger: below it a room is quiet.
SoundWord soundWord(double level, double threshold) {
  if (!level.isFinite) return SoundWord.quiet;
  final t = threshold.isFinite ? threshold.clamp(0.0, 0.95) : 0.25;
  if (level <= t) return SoundWord.quiet;
  return level > t + (1 - t) * 0.45 ? SoundWord.loud : SoundWord.someNoise;
}

@immutable
class ChannelMood {
  final ChannelState state;

  /// Loudness 0..1, always finite. 0 unless live and metered.
  final double level;
  final SoundWord sound;
  final bool muted;

  /// Phone battery percentage when a paired phone is low and unplugged.
  final int? lowBattery;

  /// Battery saver is on: sound plays, the meter rests.
  final bool resting;

  /// Turned all the way down without being muted: easy to forget, because the
  /// meter goes on moving.
  final bool turnedDown;

  /// Seconds without sound, for [ChannelState.silent].
  final int silentFor;

  const ChannelMood({
    required this.state,
    this.level = 0,
    this.sound = SoundWord.quiet,
    this.muted = false,
    this.lowBattery,
    this.resting = false,
    this.turnedDown = false,
    this.silentFor = 0,
  });

  factory ChannelMood.of(
    CameraAudioState camera, {
    double threshold = 0.25,
    bool batterySaver = false,
  }) {
    final state = switch (camera.connectionStatus) {
      CameraConnectionStatus.playing =>
        camera.isSuspiciouslySilent ? ChannelState.silent : ChannelState.live,
      CameraConnectionStatus.reconnecting => ChannelState.reconnecting,
      CameraConnectionStatus.error => ChannelState.lost,
      CameraConnectionStatus.idle ||
      CameraConnectionStatus.connecting =>
        ChannelState.connecting,
    };
    final live = state == ChannelState.live;
    final raw = camera.audioLevel;
    final level = live && !batterySaver && raw.isFinite
        ? raw.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final battery = camera.hostBattery;
    return ChannelMood(
      state: state,
      level: level,
      sound: soundWord(level, threshold),
      muted: camera.isMuted,
      lowBattery: live && (battery?.isLow ?? false) ? battery!.percent : null,
      resting: live && batterySaver,
      turnedDown: live && !camera.isMuted && camera.isInaudible,
      silentFor: camera.silenceDuration.isFinite
          ? camera.silenceDuration.round()
          : 0,
    );
  }

  bool get isLive => state == ChannelState.live;

  /// Grey plastic: nothing useful comes from this room right now.
  bool get isGone => !isLive;

  /// Live and muted: dimmed, stuffed and taped. A lost room stays grey.
  bool get isHushed => muted && isLive;

  /// Wants a look: shown on a yellow (toy) or coloured (plain) label.
  bool get isAlarm =>
      state == ChannelState.silent ||
      state == ChannelState.lost ||
      lowBattery != null;

  static String _sound(SoundWord w) => switch (w) {
        SoundWord.quiet => 'Quiet',
        SoundWord.someNoise => 'Some noise',
        SoundWord.loud => 'Loud',
      };

  /// "42s", "5m", "1h 2m": an hour of silence is not worth counting seconds.
  String get _silence {
    if (silentFor < 60) return '${silentFor}s';
    final minutes = silentFor ~/ 60;
    if (minutes < 60) return '${minutes}m';
    final rest = minutes % 60;
    return rest == 0 ? '${minutes ~/ 60}h' : '${minutes ~/ 60}h ${rest}m';
  }

  /// The line under the room's name.
  String get words => switch (state) {
        ChannelState.connecting => 'Connecting…',
        ChannelState.reconnecting => 'Reconnecting…',
        ChannelState.silent => 'No sound for $_silence',
        ChannelState.lost => 'Camera unreachable',
        ChannelState.live when lowBattery != null =>
          'Phone at $lowBattery%. Plug it in.',
        ChannelState.live when turnedDown => 'Volume is at 0',
        // While the meter rests nobody knows how loud a muted room is.
        ChannelState.live when muted && resting => 'Meter resting',
        ChannelState.live when muted => sound == SoundWord.someNoise
            ? 'Room: some noise'
            : 'Room is ${_sound(sound).toLowerCase()}',
        ChannelState.live when resting => 'Live, meter resting',
        ChannelState.live => _sound(sound),
      };

  /// The same in at most two words, for slim rows.
  String get shortWords => switch (state) {
        ChannelState.connecting => 'Connecting',
        ChannelState.reconnecting => 'Reconnecting',
        ChannelState.silent => 'No sound',
        ChannelState.lost => 'Gone',
        ChannelState.live when lowBattery != null => 'Phone $lowBattery%',
        ChannelState.live when turnedDown => 'Volume 0',
        ChannelState.live when resting => muted ? 'Muted' : 'Live',
        ChannelState.live => _sound(sound),
      };
}
