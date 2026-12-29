import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../helpers/camera_ordering.dart';
import '../models/protect_camera.dart';
import 'camera_provider.dart';
import 'ordered_cameras_provider.dart';

/// The cameras that can be hidden, those that are included.
final consoleCamerasProvider = Provider<List<ProtectCamera>>((ref) => [
      for (final c in ref.watch(everyCameraProvider))
        if (c.isUnifi) c,
    ]);

/// The cameras added by their address.
final manualCamerasProvider = Provider<List<ProtectCamera>>((ref) => [
      for (final c in ref.watch(everyCameraProvider))
        if (c.isManual) c,
    ]);

/// How many cameras of the console are hidden right now.
final hiddenCameraCountProvider = Provider<int>((ref) {
  final hidden = ref.watch(settingsProvider.select((s) => s.hiddenCameras));
  return ref
      .watch(consoleCamerasProvider)
      .where((c) => isHiddenCamera(c, hidden))
      .length;
});

/// Rooms of the running session, also of one that is about to come back. They
/// cannot be hidden: hiding switches a room off, and the choice of rooms is
/// what the app goes on with after a restart.
final roomsInUseProvider = Provider<Set<String>>((ref) {
  final playing = ref.watch(audioPlayerProvider.select((s) =>
      (s.value?.cameras ?? const []).map((c) => c.cameraId).join('\n')));
  final running = ref.watch(
          sessionHistoryProvider.select((s) => s.value?.current != null)) ||
      ref.watch(authNotifierProvider
          .select((s) => s.value?.resumeMonitoring ?? false));
  final chosen = ref.watch(
      cameraNotifierProvider.select((s) => s.value?.selectedIds ?? const {}));
  return {
    if (playing.isNotEmpty) ...playing.split('\n'),
    if (running) ...chosen,
  };
});
