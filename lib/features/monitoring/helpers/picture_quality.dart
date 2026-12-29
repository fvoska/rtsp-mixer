import '../models/player_state.dart';

/// Quality names as UniFi Protect uses them, best first.
const _known = ['high', 'medium', 'low'];

/// [qualities] from best to smallest. Unknown ones come first, in the order
/// they were given: nothing says that they are small.
List<String> qualityLadder(Iterable<String> qualities) => [
      for (final q in qualities)
        if (!_known.contains(q)) q,
      for (final q in _known)
        if (qualities.contains(q)) q,
    ];

/// For people: 'high' is 'High'.
String qualityWord(String quality) {
  final q = quality.trim();
  return q.isEmpty ? 'Standard' : q[0].toUpperCase() + q.substring(1);
}

/// Whether [room] is heard over the way in from outside.
bool isHeardFromOutside(CameraAudioState room) =>
    room.activeStreamUrl != null &&
    room.activeStreamUrl != room.availableQualities[room.activeQuality];

/// The stream with the picture of [room] in [quality], at the address its
/// sound comes from: that one is known to answer.
String? pictureUrl(CameraAudioState room, String quality) {
  final heard = room.activeStreamUrl;
  if (heard == null) return null;
  for (final way in [
    room.availableQualities,
    room.remoteQualities,
    room.overrideQualities,
  ]) {
    if (way[room.activeQuality] == heard) return way[quality] ?? heard;
  }
  return heard;
}
