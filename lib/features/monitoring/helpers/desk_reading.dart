import 'package:flutter/foundation.dart';

import '../models/player_state.dart';
import 'session_status.dart';

/// The room's name as shown everywhere on the desk; never empty.
String roomName(CameraAudioState camera) {
  final name = camera.cameraName.trim();
  return name.isEmpty ? 'Camera' : name;
}

/// What the header of the live monitor says, in both looks.
@immutable
class DeskReading {
  final String title;
  final String line;

  /// Something needs attention.
  final bool alert;

  /// The attention is about a room that fell silent or is lost, not about one
  /// that is still connecting. Never without [alert].
  final bool grave;

  /// It is about the volume of the phone, so its slider helps.
  final bool turnedDown;

  const DeskReading(this.title, this.line,
      {this.alert = false, this.grave = false, this.turnedDown = false});

  /// Says "all rooms live" only when every room streams and none is
  /// suspiciously silent. [uptime] is left out when it is not known. [nameOf]
  /// is how the look writes the name of a room. [lowVolume] is the volume of
  /// the phone while that is too low.
  factory DeskReading.of({
    required List<CameraAudioState> cameras,
    required SessionStatus status,
    String? uptime,
    String Function(CameraAudioState) nameOf = roomName,
    double? lowVolume,
  }) {
    if (cameras.isEmpty) {
      return DeskReading(
        sessionNotificationTitle(
            status.isHealthy ? SessionStatus.connecting : status),
        'No room is on yet',
        alert: true,
        grave: status == SessionStatus.error,
      );
    }
    final off = [for (final c in cameras) if (!c.isLive) c];
    // A silent room is connected: it is named further down.
    if (off.isNotEmpty ||
        (!status.isHealthy && status != SessionStatus.silent)) {
      // The status can be a frame older than the rooms.
      final now = status.isHealthy || status == SessionStatus.silent
          ? sessionStatusOf(cameras)
          : status;
      return DeskReading(
        sessionNotificationTitle(now),
        switch (off.length) {
          0 => 'Check the rooms',
          1 when now == SessionStatus.connecting =>
            '${nameOf(off.single)} is connecting',
          final n when now == SessionStatus.connecting =>
            '$n rooms are connecting',
          1 => '${nameOf(off.single)} is off',
          final n => '$n rooms are off',
        },
        alert: true,
        grave: now == SessionStatus.error,
      );
    }
    final silent = [for (final c in cameras) if (c.isSuspiciouslySilent) c];
    if (silent.isNotEmpty) {
      return silent.length == 1
          ? DeskReading(
              'Check a room', 'No sound from ${nameOf(silent.single)}',
              alert: true, grave: true)
          : DeskReading('Check ${silent.length} rooms',
              'No sound from ${silent.length} rooms',
              alert: true, grave: true);
    }
    final muted = cameras.where((c) => c.isInaudible).length;
    if (lowVolume != null && muted < cameras.length) {
      return DeskReading(
        lowVolumeTitle(lowVolume),
        lowVolume <= 0
            ? 'Turn its volume up'
            : 'Phone is at ${(lowVolume * 100).round()}%, turn it up',
        alert: true,
        grave: lowVolume <= 0,
        turnedDown: true,
      );
    }
    final how = muted > 0 && !cameras.any((c) => c.isMuted)
        ? 'at volume 0'
        : 'muted';
    final rooms = cameras.length == 1
        ? (muted == 1 ? 'room $how' : 'room live')
        : muted == cameras.length
            ? 'all rooms $how'
            : muted > 0
                ? '$muted ${muted == 1 ? 'room' : 'rooms'} $how'
                : 'all rooms live';
    return DeskReading(
      monitorTitle(cameras),
      uptime == null
          ? rooms[0].toUpperCase() + rooms.substring(1)
          : '$uptime, $rooms',
    );
  }
}
