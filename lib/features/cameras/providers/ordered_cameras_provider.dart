import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../helpers/camera_ordering.dart';
import '../models/protect_camera.dart';
import 'camera_provider.dart';

/// The cameras to choose from, in the order the user chose for the selection
/// screen. Hidden ones are left out.
///
/// Only for choosing cameras. The running session keeps the order its cameras
/// were started in: a usage-based order would move the volume sliders around
/// from one night to the next.
final orderedCamerasProvider = Provider<List<ProtectCamera>>((ref) {
  final hidden = ref.watch(settingsProvider.select((s) => s.hiddenCameras));
  return [
    for (final c in ref.watch(everyCameraProvider))
      if (!isHiddenCamera(c, hidden)) c,
  ];
});

/// Every known camera in the same order, hidden ones included.
final everyCameraProvider = Provider<List<ProtectCamera>>((ref) {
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

/// Ids of all cameras in the user's own order, then those that are saved in it
/// but not known right now. For every place that shows a running session.
final roomOrderProvider = Provider<List<String>>((ref) {
  final cameras = ref.watch(cameraNotifierProvider
      .select((s) => s.value?.cameras ?? const <ProtectCamera>[]));
  final saved = ref.watch(settingsProvider.select((s) => s.cameraOrder));
  return {
    for (final c in inCustomOrder(cameras, saved)) c.id,
    ...saved,
  }.toList();
});
