import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/status_colors.dart';
import '../models/player_state.dart';

/// Health of the live monitoring session, derived from the per-camera
/// connection states.
///
/// Every surface that summarizes "is the session OK?" — the monitoring
/// banner, the header status line, the mini-bar above the nav bar, the live
/// row in the sessions list — resolves it through here so colour and wording
/// can never disagree. A parent glancing at a red bar that reads "Monitoring
/// active" learns nothing about what is wrong.
///
/// [silent]: every camera is connected, but at least one sends no sound.
enum SessionStatus { playing, silent, connecting, reconnecting, error }

/// Resolve the session status from the audio player state.
///
/// Only [SessionStatus.playing] — every camera actually sending sound — means the
/// session is healthy. A still-loading provider resolves to
/// [SessionStatus.connecting] rather than to a healthy state: not-yet-known is
/// never reported as live.
SessionStatus resolveSessionStatus(AsyncValue<MonitoringState> monitoring) {
  if (monitoring.hasError) return SessionStatus.error;
  final state = monitoring.value;
  if (state == null) return SessionStatus.connecting;
  return sessionStatusOf(state.cameras);
}

/// Same rule as [resolveSessionStatus], for callers that already hold the
/// camera list (the player notifier, the notification builders).
SessionStatus sessionStatusOf(List<CameraAudioState> cameras) {
  if (cameras.isEmpty) return SessionStatus.connecting;
  if (cameras.any((c) => c.isError)) return SessionStatus.error;
  if (cameras.every((c) => c.isLive)) {
    return cameras.any((c) => c.isSuspiciouslySilent)
        ? SessionStatus.silent
        : SessionStatus.playing;
  }
  // A dropped-and-recovering stream is not a first connection; name it so the
  // UI doesn't imply a fresh, healthy start.
  if (cameras.any((c) => c.isReconnecting)) return SessionStatus.reconnecting;
  return SessionStatus.connecting;
}

/// Honest one-line summary of the session. Only [SessionStatus.playing] may
/// claim monitoring is active; every other state names itself.
String sessionStatusLabel(SessionStatus status) => switch (status) {
      SessionStatus.playing => 'Monitoring active',
      SessionStatus.silent => 'No sound from a room',
      SessionStatus.connecting => 'Connecting…',
      SessionStatus.reconnecting => 'Reconnecting…',
      SessionStatus.error => 'Stream failed',
    };

/// Status colour for dots, chips and accents. Mirrors the per-camera palette
/// (teal live / blue connecting / amber reconnecting / red offline).
Color sessionStatusColor(SessionStatus status, StatusColors colors) =>
    switch (status) {
      SessionStatus.playing => colors.live,
      SessionStatus.silent => colors.offline,
      SessionStatus.connecting => colors.connecting,
      SessionStatus.reconnecting => colors.reconnecting,
      SessionStatus.error => colors.offline,
    };

/// Title for the ongoing-monitoring notification and the lock-screen media
/// item. Mirrors the in-app copy: "Listening" is reserved for an all-live mix,
/// so a parent who checks the notification instead of the app gets the same
/// truth. (Deliberately not [sessionStatusLabel]: the notification's healthy
/// title has always been the first-person "Listening", not "Monitoring
/// active".)
String sessionNotificationTitle(SessionStatus status) => switch (status) {
      SessionStatus.playing => 'Listening',
      SessionStatus.silent => 'No sound from a room',
      SessionStatus.connecting => 'Connecting…',
      SessionStatus.reconnecting => 'Reconnecting…',
      SessionStatus.error => 'Stream failed',
    };

/// What to say about a phone at [volume], 0 to 1, that is too low.
String lowVolumeTitle(double volume) =>
    volume <= 0 ? 'Phone is silent' : 'Volume is low';

/// [sessionNotificationTitle], except for a healthy session in which every room
/// is muted or turned down: nobody hears anything, so it must not claim to be
/// listening.
///
/// The same goes for a phone that is turned down: [lowVolume] is its volume
/// while that is too low, see `lowVolumeProvider`.
String monitorTitle(List<CameraAudioState> cameras, {double? lowVolume}) {
  final status = sessionStatusOf(cameras);
  if (!status.isHealthy) return sessionNotificationTitle(status);
  if (!cameras.every((c) => c.isInaudible)) {
    return lowVolume == null
        ? sessionNotificationTitle(status)
        : lowVolumeTitle(lowVolume);
  }
  return cameras.any((c) => c.isMuted) ? 'Paused' : 'Volume is at 0';
}

/// Body text for the ongoing-monitoring notification: the camera names, each
/// with a parenthesised status unless it is playing and can be heard.
String sessionNotificationText(List<CameraAudioState> cameras) {
  final parts = cameras.map((c) {
    final suffix = !c.isLive
        ? ' (${c.connectionStatus.name})'
        : c.isSuspiciouslySilent
            ? ' (no sound)'
            : c.isMuted
                ? ' (muted)'
                : c.isInaudible
                    ? ' (volume at 0)'
                    : '';
    return '${c.cameraName}$suffix';
  });
  return 'Monitoring: ${parts.join(", ")}';
}

extension SessionStatusX on SessionStatus {
  /// True only when every camera in the mix sends sound — the one state
  /// allowed to render the reassuring "Listening / Monitoring · uptime" copy.
  bool get isHealthy => this == SessionStatus.playing;
}
