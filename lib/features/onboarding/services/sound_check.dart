import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/helpers/session_starter.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';

/// The session behind the last step of the setup. One that was already
/// running when the setup was opened is never stopped here.
class SoundCheck {
  SoundCheck(this._ref);

  final Ref _ref;
  bool _owns = false;
  Future<void> _ending = Future.value();

  AudioPlayerNotifier get _player => _ref.read(audioPlayerProvider.notifier);

  Set<String> get _inSession => {
        for (final c in _ref.read(audioPlayerProvider).value?.cameras ?? const [])
          c.cameraId,
      };

  bool get _running =>
      _inSession.isNotEmpty ||
      _ref.read(sessionHistoryProvider).value?.current != null;

  /// Brings up the chosen rooms. False when nothing came up.
  Future<bool> begin() async {
    try {
      // Stepping back and forth quickly: the last one is still going down.
      await _ending;
      if (_owns || !_running) {
        _owns = true;
        return await _ref.read(sessionStarterProvider).start();
      }
      await match(
        _ref.read(cameraNotifierProvider).value?.selectedIds ?? const {},
      );
      return true;
    } catch (e) {
      appLog('SETUP', 'The sound check did not start: $e');
      return false;
    }
  }

  /// Stepping back out of the check.
  Future<void> end() {
    if (!_owns) return _ending;
    _owns = false;
    return _ending = _stop();
  }

  Future<void> _stop() async {
    try {
      await _ref.read(sessionStarterProvider).stop();
    } catch (e) {
      appLog('SETUP', 'The sound check did not stop cleanly: $e');
    }
  }

  /// The check becomes the night's session.
  void keep() => _owns = false;

  /// Makes a running session hold exactly [rooms], without interrupting the
  /// ones that stay. Returns before the new ones are connected.
  Future<void> match(Set<String> rooms) async {
    final present = _inSession;
    // Added first: a session that loses its last room stops.
    for (final id in rooms.difference(present)) {
      unawaited(_quietly(() => _player.addCameraToSession(id)));
    }
    for (final id in present.difference(rooms)) {
      await _quietly(() => _player.removeCamera(id));
    }
  }

  Future<void> _quietly(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      appLog('SETUP', 'Could not change the running session: $e');
    }
  }
}

final soundCheckProvider = Provider<SoundCheck>(SoundCheck.new);
