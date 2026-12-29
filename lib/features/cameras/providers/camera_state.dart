import '../models/protect_camera.dart';
import '../models/room_group.dart';

class CameraState {
  final List<ProtectCamera> cameras;
  final Set<String> selectedIds;

  /// The rooms each group listened to last, also those of a list that is not
  /// there yet. See [roomsOf].
  final Map<RoomGroup, Set<String>> groupRooms;

  const CameraState({
    this.cameras = const [],
    this.selectedIds = const {},
    this.groupRooms = const {},
  });

  /// The group that is on right now. A camera among the phones makes it the
  /// cameras, so that a mix of both stays one. Null with nothing on.
  RoomGroup? get group {
    final on = selectedCameras;
    if (on.isEmpty) return null;
    return on.every((c) => c.isPeer) ? RoomGroup.phones : RoomGroup.cameras;
  }

  /// The rooms [group] would listen to: what is on when that is this group,
  /// otherwise those of last time. Phones that were never listened to are all
  /// offered, as they were paired for nothing else. Never one that is gone.
  Set<String> roomsOf(RoomGroup group) {
    if (this.group == group) return selectedIds;
    final known = {for (final c in cameras) c.id};
    final last = {...?groupRooms[group]}.intersection(known);
    if (last.isNotEmpty || group == RoomGroup.cameras) return last;
    return {for (final c in cameras) if (c.isPeer) c.id};
  }

  bool get canStartMonitoring => selectedIds.isNotEmpty;

  bool get hasPerformanceRisk => selectedIds.length > 2;

  bool get hasUnifiCameras => cameras.any((c) => c.source == CameraSource.unifi);

  bool get hasManualCameras =>
      cameras.any((c) => c.source == CameraSource.manual);

  bool get hasPeerCameras =>
      cameras.any((c) => c.source == CameraSource.peer);

  /// More than one source type is present (Unifi, manual, paired phone) —
  /// only then does the UI need to label each camera's source (per
  /// requirement: no distinction when there is only one type).
  bool get hasMixedSources =>
      cameras.map((c) => c.source).toSet().length > 1;

  List<ProtectCamera> get selectedCameras =>
      cameras.where((c) => selectedIds.contains(c.id)).toList();

  CameraState copyWith({List<ProtectCamera>? cameras, Set<String>? selectedIds}) =>
      CameraState(
        cameras: cameras ?? this.cameras,
        selectedIds: selectedIds ?? this.selectedIds,
        groupRooms: groupRooms,
      );
}
