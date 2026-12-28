import 'dart:io' show Platform;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../helpers/session_starter.dart';
import '../providers/audio_player_provider.dart';
import 'audio_outputs.dart';
import 'output_guard.dart';

/// Minimal AudioHandler that provides MediaSession integration for
/// lock screen play/pause/stop controls (per D-04).
///
/// This bridges audio_service's MediaSession to the existing
/// AudioPlayerNotifier. It does NOT manage players directly.
class MonitoringAudioHandler extends BaseAudioHandler {
  final Ref _ref;

  MonitoringAudioHandler(this._ref);

  /// The notification's own Stop. A custom action, because a plain "stop" is
  /// also what a car sends as it switches off, and the two must not be mixed
  /// up (see [OutputGuard]).
  static const stopAction = 'stop_monitoring';
  static final _stopControl = MediaControl.custom(
    androidIcon: 'drawable/audio_service_stop',
    label: 'Stop',
    name: stopAction,
  );

  /// Decides about pause and stop keys that come from a device.
  late final OutputGuard guard = OutputGuard(
    policy: () => _ref.read(settingsProvider).outputLoss,
    mute: _muteSounding,
    unmute: _unmuteRooms,
    stop: _stopMonitoring,
    isQuiet: () => !_isSounding,
  );

  /// Mutes every sounding room and returns the ones it muted.
  Set<String> _muteSounding() {
    final muted = <String>{};
    final cameras = _ref.read(audioPlayerProvider).value?.cameras ?? const [];
    final notifier = _ref.read(audioPlayerProvider.notifier);
    for (final (i, camera) in cameras.indexed) {
      if (camera.isMuted) continue;
      notifier.toggleMute(i);
      muted.add(camera.cameraId);
    }
    _showPaused();
    return muted;
  }

  void _unmuteRooms(Set<String> rooms) {
    final cameras = _ref.read(audioPlayerProvider).value?.cameras ?? const [];
    final notifier = _ref.read(audioPlayerProvider.notifier);
    for (final (i, camera) in cameras.indexed) {
      if (camera.isMuted && rooms.contains(camera.cameraId)) {
        notifier.toggleMute(i);
      }
    }
    setPlaying();
  }

  /// Cameras in the mix and the current status title, kept so either can be
  /// refreshed without losing the other.
  List<String> _cameraNames = const [];
  String _statusTitle = 'Listening';

  /// Update the media notification metadata with camera names.
  void setCameraNames(List<String> cameraNames) {
    _cameraNames = List.unmodifiable(cameraNames);
    _publishMediaItem();
  }

  /// Keep the lock-screen title as honest as the in-app header: "Listening"
  /// belongs to an all-live mix only — see `sessionNotificationTitle`. No-op
  /// when the title hasn't changed, since this is called from the 1s poll.
  void setStatusTitle(String title) {
    if (title == _statusTitle) return;
    _statusTitle = title;
    _publishMediaItem();
  }

  /// Title and camera names together, published once. Called on every status or
  /// camera-list change of a live session, so the lock screen never lists a
  /// camera that was removed or misses one that was added.
  void setSession({required String title, required List<String> cameraNames}) {
    if (title == _statusTitle && listEquals(cameraNames, _cameraNames)) return;
    _statusTitle = title;
    _cameraNames = List.unmodifiable(cameraNames);
    _publishMediaItem();
  }

  void _publishMediaItem() {
    mediaItem.add(MediaItem(
      id: 'baby_monitor',
      title: _statusTitle,
      artist: 'Monitoring: ${_cameraNames.join(", ")}',
      album: 'Roomtone',
    ));
  }

  /// Follows what the rooms do, whoever muted or unmuted them.
  void showSounding(bool sounding) {
    final now = playbackState.value;
    if (now.playing == sounding &&
        now.processingState == AudioProcessingState.ready) {
      return;
    }
    sounding ? setPlaying() : _showPaused();
  }

  /// Mark playback as active -- shows pause button on lock screen.
  void setPlaying() {
    playbackState.add(playbackState.value.copyWith(
      playing: true,
      controls: [MediaControl.pause, _stopControl],
      processingState: AudioProcessingState.ready,
    ));
  }

  /// Mark playback as idle -- hides media notification.
  void setIdle() {
    guard.reset();
    playbackState.add(playbackState.value.copyWith(
      playing: false,
      processingState: AudioProcessingState.idle,
      controls: [],
    ));
  }

  @override
  Future<void> play() async {
    appLog('AUDIO_SERVICE', 'MediaSession play');
    guard.personActed();
    // Resume: unmute all cameras
    try {
      final notifier = _ref.read(audioPlayerProvider.notifier);
      final state = _ref.read(audioPlayerProvider).value;
      if (state != null) {
        for (int i = 0; i < state.cameras.length; i++) {
          if (state.cameras[i].isMuted) {
            notifier.toggleMute(i);
          }
        }
      }
    } catch (e) {
      appLog('AUDIO_SERVICE', 'Error in play: $e');
    }
    setPlaying();
  }

  /// Pause from the notification or the lock screen: someone meant it.
  @override
  Future<void> pause() async {
    appLog('AUDIO_SERVICE', 'MediaSession pause');
    guard.personActed();
    // Pause: mute all cameras (don't stop streams -- per D-04 play/pause toggle)
    try {
      _muteSounding();
    } catch (e) {
      appLog('AUDIO_SERVICE', 'Error in pause: $e');
    }
    _showPaused();
  }

  void _showPaused() {
    playbackState.add(playbackState.value.copyWith(
      playing: false,
      controls: [MediaControl.play, _stopControl],
      processingState: AudioProcessingState.ready,
    ));
  }

  /// The play/pause key of a device: headphones, a car, a speaker. Android
  /// reports a separate pause key as the same press.
  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    if (button != MediaButton.media) return super.click(button);
    final playing = playbackState.value.playing;
    appLog('AUDIO_SERVICE', 'Media key while ${playing ? 'playing' : 'paused'}');
    // After a device left, a late pause key must not read as "play".
    if (playing || guard.hasJustLost) {
      guard.remotePause();
    } else {
      await play();
    }
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) {
    if (name == stopAction) return _stopMonitoring();
    return super.customAction(name, extras);
  }

  /// Stop from outside the app: a device, a watch, the system.
  @override
  Future<void> stop() async {
    appLog('AUDIO_SERVICE', 'MediaSession stop');
    guard.remoteStop();
  }

  Future<void> _stopMonitoring() async {
    appLog('AUDIO_SERVICE', 'Stopping monitoring');
    // Full cleanup so the user's expectation matches the label: Stop ends
    // monitoring everywhere — deletes was_monitoring, clears the resume
    // flag, tears down players, and stops the foreground service. Without
    // this the inline banner / mini-bar stay visible after the media-
    // notification Stop, which made it look like the button did nothing.
    try {
      await _ref.read(sessionStarterProvider).stop();
    } catch (e) {
      appLog('AUDIO_SERVICE', 'Error in stop: $e');
    }
    setIdle();
    await super.stop();
  }

  /// Lets [guard] know about headphones, cars and speakers. Android only;
  /// without it a key is simply taken at its word.
  Future<void> watchOutputs() async {
    final watch = await AudioOutputs.watch(
      onPresent: guard.present,
      onConnected: guard.connected,
      onDisconnected: (gone) =>
          _isListening ? guard.disconnected(gone) : guard.forgetOutputs(gone),
    );
    if (watch != null) _ref.onDispose(watch.cancel);
  }

  bool get _isSounding =>
      _ref.read(audioPlayerProvider).value?.cameras.any((c) => !c.isMuted) ??
      false;

  bool get _isListening =>
      _ref.read(audioPlayerProvider).value?.cameras.isNotEmpty ?? false;
}

/// Riverpod provider for the AudioHandler. Initialized once.
/// Usage: final handler = await ref.read(audioHandlerProvider.future);
///
/// On non-Android platforms (Windows desktop, etc.) the MediaSession layer
/// is unsupported — the handler is returned without calling
/// `AudioService.init`. Its public methods (`setCameraNames`, `setPlaying`,
/// `setIdle`, `play`, `pause`, `stop`) all push to the inherited streams
/// from `BaseAudioHandler`, which is safe without platform init.
final audioHandlerProvider = FutureProvider<MonitoringAudioHandler>((ref) async {
  final handler = MonitoringAudioHandler(ref);
  if (kIsWeb || !Platform.isAndroid) {
    appLog('AUDIO_SERVICE',
        'MediaSession unsupported on this platform — skipping AudioService.init');
    return handler;
  }
  await AudioService.init(
    builder: () => handler,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'baby_monitor_media',
      androidNotificationChannelName: 'Roomtone Media',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: true,
    ),
  );
  await handler.watchOutputs();
  return handler;
});
