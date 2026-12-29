import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import 'sound_check.dart';

/// How things were when the setup was opened over the running app, for going
/// back out of it. Takes a container, because the screen is gone by then.
class SetupSnapshot {
  SetupSnapshot.take(this._container)
      : _look = _container.read(settingsProvider).look,
        _known = {
          for (final c in _container.read(cameraNotifierProvider).value?.cameras ??
              const [])
            c.id,
        },
        _selected = {
          ...?_container.read(cameraNotifierProvider).value?.selectedIds,
        },
        _session = {
          for (final c in _container.read(audioPlayerProvider).value?.cameras ??
              const [])
            c.cameraId,
        };

  final ProviderContainer _container;
  final AppLook _look;
  final Set<String> _known;
  final Set<String> _selected;
  final Set<String> _session;

  Future<void> restore() async {
    try {
      if (_container.read(settingsProvider).look != _look) {
        _container.read(settingsProvider.notifier).setLook(_look);
      }
      if (_session.isNotEmpty) {
        await _container.read(soundCheckProvider).match(_session);
      }
      final now = _container.read(cameraNotifierProvider).value?.selectedIds ??
          const <String>{};
      // A camera added meanwhile stays, and stays chosen.
      for (final id in _known) {
        if (now.contains(id) != _selected.contains(id)) {
          _container.read(cameraNotifierProvider.notifier).toggleCamera(id);
        }
      }
    } catch (e) {
      appLog('SETUP', 'Could not put everything back: $e');
    }
  }
}
