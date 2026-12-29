import '../models/player_state.dart';

/// Writes down now and then how every room is doing, and notices when the app
/// itself stood still. What a session log needs most: without it, a quiet
/// night and a phone that put the app to sleep look the same.
class SessionPulse {
  SessionPulse(this._log);

  final void Function(String line) _log;

  static const every = Duration(minutes: 5);
  static const _first = Duration(seconds: 30);

  /// The timer that calls [beat] runs four times a second.
  static const _heldUp = Duration(seconds: 10);

  DateTime? _last, _due;

  void start(DateTime now) {
    _last = now;
    _due = now.add(_first);
  }

  /// [more] is about the phone, not about a room.
  void beat(DateTime now, List<CameraAudioState> rooms, String Function() more) {
    final last = _last, due = _due;
    if (last == null || due == null) return;
    _last = now;
    final gap = now.difference(last);
    if (gap >= _heldUp) {
      _log('The app stood still for ${gap.inSeconds} s: put to sleep or '
          'too busy');
    } else if (now.isBefore(due)) {
      return;
    }
    _due = now.add(every);
    _log(more());
    for (final room in rooms) {
      _log(describe(room));
    }
  }

  static String describe(CameraAudioState room) {
    final db = room.levelDb;
    return [
      '${room.cameraName}: ${room.connectionStatus.name}',
      if (room.isMuted) 'muted' else 'volume ${room.volume.round()}',
      'level ${(room.audioLevel.clamp(0, 1) * 100).round()} %'
          '${db == null || !db.isFinite ? '' : ' (${db.toStringAsFixed(1)} dB, ${room.levelSource.name})'}',
      if (room.silenceDuration >= 1)
        'no sound for ${room.silenceDuration.round()} s',
      ?room.activeQuality,
      if (room.pictureQuality case final q?) 'picture $q',
      if (room.errorMessage case final e?) 'error: $e',
    ].join(', ');
  }
}
