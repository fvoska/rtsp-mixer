import '../../toy/models/channel_mood.dart';

/// A camera's name as it can be drawn and read out: never empty, on one line,
/// and without the broken half of an emoji, which text layout refuses.
String plainRoomName(String raw) {
  final runes = [
    for (final r in raw.runes) r >= 0xD800 && r <= 0xDFFF ? 0xFFFD : r,
  ];
  final name =
      String.fromCharCodes(runes).replaceAll(RegExp(r'\s+'), ' ').trim();
  return name.isEmpty ? 'Room' : name;
}

/// What a state means, for channels with room for a sentence. Null when the
/// words in the header already say it all.
String? plainSentence(ChannelMood mood) => switch (mood.state) {
      ChannelState.silent => 'Connected, but silent for '
          '${_time(mood.silentFor)}. The stream may be broken.',
      ChannelState.lost => 'The camera did not answer. Roomtone keeps trying.',
      _ when mood.lowBattery != null =>
        'Phone battery at ${mood.lowBattery}% and not charging. Plug it in.',
      _ => null,
    };

String _time(int seconds) {
  if (seconds < 120) return '$seconds seconds';
  final minutes = seconds ~/ 60;
  return minutes < 120 ? '$minutes minutes' : '${minutes ~/ 60} hours';
}

/// Why the words of a room that is live stand out.
enum PlainStress { none, loud, battery }

/// [explained] as for [plainWords]: the sentence then carries the battery.
PlainStress plainStress(ChannelMood mood, {bool explained = false}) {
  if (mood.lowBattery != null && !explained) return PlainStress.battery;
  return mood.isLive && !mood.muted && mood.sound == SoundWord.loud
      ? PlainStress.loud
      : PlainStress.none;
}

/// The words beside a room's name, the best first and then shorter ones for
/// narrow channels. The shared wording leads, except that there is no tape
/// here to say "Muted", so the words do.
///
/// [explained]: [plainSentence] is on screen, so the words may be brief.
List<String> plainWords(ChannelMood mood, {bool explained = false}) {
  switch (mood.state) {
    case ChannelState.connecting:
    case ChannelState.reconnecting:
      return [mood.words];
    case ChannelState.silent:
      return [if (!explained) mood.words, 'No sound'];
    case ChannelState.lost:
      return [if (!explained) mood.words, 'Unreachable'];
    case ChannelState.live:
  }
  final battery = mood.lowBattery;
  if (battery != null && !explained) {
    return mood.muted
        ? ['Muted, phone at $battery%', 'Phone $battery%']
        : [mood.words, 'Phone at $battery%', 'Phone $battery%'];
  }
  if (mood.turnedDown) return [mood.words, mood.shortWords];
  if (mood.resting) {
    return mood.muted
        ? const ['Muted, meter resting', 'Muted']
        : const ['Live, meter resting', 'Live'];
  }
  final sound = switch (mood.sound) {
    SoundWord.quiet => 'Quiet',
    SoundWord.someNoise => 'Some noise',
    SoundWord.loud => 'Loud',
  };
  return mood.muted ? ['Muted, ${sound.toLowerCase()}', 'Muted'] : [sound];
}
