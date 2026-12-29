import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/services/foreground_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../providers/audio_player_provider.dart';
import '../services/audio_handler.dart';
import 'session_status.dart';
import '../providers/media_volume_provider.dart';

/// Starts a listening session with everything that keeps it alive around it:
/// the foreground service, the resume flag and the media session.
///
/// Lives in a provider, so a start goes on when the screen that asked for it
/// is gone.
class SessionStarter {
  SessionStarter(this._ref, {this._keepAlive = ForegroundServiceManager.start});

  final Ref _ref;

  /// What keeps the app running in the background.
  final Future<void> Function(List<String> names, {String title}) _keepAlive;

  /// How often [stop] was called, so a start that is still connecting notices
  /// that it was overtaken.
  int _stops = 0;
  Future<void> _running = Future.value();

  AudioPlayerNotifier get _player => _ref.read(audioPlayerProvider.notifier);

  /// Begins with the selected cameras. False when nothing came up.
  ///
  /// [audible]: someone pressed "Start listening". When every room is still
  /// muted from last time, by a car that switched off for example, that would
  /// be a night of silence, so they are unmuted. A single muted room stays.
  Future<bool> start({bool audible = false}) {
    final stops = _stops;
    // Two starts at once would open every stream twice; one after the other,
    // the second finds the session running and leaves it alone.
    final started = _running.then((_) => _start(stops, audible));
    _running = started.then<void>((_) {}, onError: (_) {});
    return started;
  }

  /// Ends the session, also one whose cameras are still connecting.
  Future<void> stop() async {
    _stops++;
    await _player.stopMonitoringAndCleanup();
    // An overtaken start stops once more what it brought up meanwhile.
    await _running;
  }

  Future<bool> _start(int stops, bool audible) async {
    if (stops != _stops) return false;
    await _player.startMonitoring(audible: audible);
    if (await _overtaken(stops)) return false;
    if (_ref.read(audioPlayerProvider).value?.cameras.isEmpty ?? true) {
      await _forgetEmptySelection();
      return false;
    }
    final cameras = _ref.read(audioPlayerProvider).value?.cameras ?? const [];
    final names = [for (final c in cameras) c.cameraName];
    // Seed both notifications with the health we already know: a camera that
    // failed to open must not spend its first second labelled "Listening".
    // Subsequent transitions are pushed by the notifier's own refresh.
    final title = monitorTitle(cameras,
        lowVolume: _ref.read(lowVolumeProvider));
    await _try('foreground service', () => _keepAlive(names, title: title));
    await _try('resume flag',
        () => _ref.read(storageProvider).write('was_monitoring', 'true'));
    await _try('rooms of the group',
        () => _ref.read(cameraNotifierProvider.notifier).rememberRooms());
    await _try('media session', () async {
      await _ref.read(audioHandlerProvider.future);
      // Which rooms are muted or failed, on both surfaces: they were created
      // after the notifier said so for the first time.
      await _player.republishStatus();
    });
    return !await _overtaken(stops);
  }

  Future<bool> _overtaken(int stops) async {
    if (stops == _stops) return false;
    appLog('AUDIO', 'Stopped while connecting');
    await _try('late stop', _player.stopMonitoringAndCleanup);
    return true;
  }

  /// Nothing to start: resume with a lost or empty camera selection.
  /// startMonitoring() bails out, so drop the resume signal too; otherwise
  /// the monitor shows "Connecting…" forever and the next launch retries.
  /// Only for an empty selection: a start that failed for another reason
  /// (console unreachable at boot) must keep resuming.
  Future<void> _forgetEmptySelection() async {
    final selected =
        _ref.read(cameraNotifierProvider).value?.selectedCameras ?? const [];
    if (selected.isNotEmpty) return;
    appLog('UI', 'No cameras selected — clearing resume state');
    await _try('resume state', () async {
      _ref.read(authNotifierProvider.notifier).clearResumeFlag();
      await _ref.read(storageProvider).delete('was_monitoring');
    });
  }

  /// The sound is what counts: everything around it may fail.
  Future<void> _try(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      appLog('AUDIO', 'Session $what failed (continuing): $e');
    }
  }
}

final sessionStarterProvider =
    Provider<SessionStarter>((ref) => SessionStarter(ref));
