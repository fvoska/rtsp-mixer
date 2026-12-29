import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../helpers/camera_ordering.dart';
import '../models/protect_camera.dart';
import 'camera_provider.dart';

/// Every known camera, in the order the user chose for the selection screen.
///
/// Only for choosing cameras. The running session keeps the order its cameras
/// were started in: a usage-based order would move the volume sliders around
/// from one night to the next.
final orderedCamerasProvider = Provider<List<ProtectCamera>>((ref) {
  final cameras = ref.watch(cameraNotifierProvider).value?.cameras ??
      const <ProtectCamera>[];
  final (sort, days, custom) = ref.watch(settingsProvider
      .select((s) => (s.cameraSort, s.cameraSortDays, s.cameraOrder)));
  final history = ref.watch(sessionHistoryProvider).value;
  return orderCameras(
    cameras,
    sort: sort,
    customOrder: custom,
    usage: cameraUsage(
      [?history?.current, ...?history?.past],
      now: DateTime.now(),
      days: days,
    ),
  );
});
