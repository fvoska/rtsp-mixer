import 'package:flutter/widgets.dart';

import '../../monitoring/helpers/session_status.dart';
import '../../monitoring/models/player_state.dart';

/// The shapes a channel comes in, for both looks.
enum ChannelForm {
  /// Stands upright beside its neighbours: 2 or 3 rooms.
  strip,

  /// Fills the width on its own: 1 room.
  radio,

  /// Lies down, 156 high.
  row,

  /// Lies down, 112 high.
  slim,
}

/// Height of the lying forms; the standing ones fill what they are given.
const kRowChannelHeight = 156.0;
const kSlimChannelHeight = 112.0;

/// Everything a channel can ask for. The channel never touches a provider or
/// a player itself.
@immutable
class RoomActions {
  final ValueChanged<double> onVolume;
  final VoidCallback onToggleMute;

  /// Null when the room has no camera (a paired phone).
  final VoidCallback? onToggleVideo;
  final VoidCallback onDressUp;

  /// Null when the camera offers a single quality, or no picture is shown.
  final VoidCallback? onQuality;
  final VoidCallback onDetails;
  final VoidCallback onRemove;

  /// Null with a single room: there is nothing to change places with.
  final VoidCallback? onReorder;

  const RoomActions({
    required this.onVolume,
    required this.onToggleMute,
    required this.onToggleVideo,
    required this.onDressUp,
    required this.onQuality,
    required this.onDetails,
    required this.onRemove,
    this.onReorder,
  });
}

/// What the live monitor of either look is given by `MonitoringScreen`.
@immutable
class LiveDeskProps {
  final List<CameraAudioState> cameras;
  final SessionStatus status;

  /// Ids of the cameras whose picture is on.
  final Set<String> pictures;
  final ValueChanged<Set<String>> onPictures;
  final VoidCallback onAddRoom;
  final VoidCallback onStop;

  /// Called after the person confirmed.
  final ValueChanged<String> onRemoveRoom;

  /// Gets the ids of all rooms in their new order.
  final ValueChanged<List<String>> onReorder;

  /// The live picture of a camera, or null when it has none yet. A function
  /// so tests can stand in for media_kit's `Video`.
  final Widget? Function(String cameraId) picture;

  const LiveDeskProps({
    required this.cameras,
    required this.status,
    required this.pictures,
    required this.onPictures,
    required this.onAddRoom,
    required this.onStop,
    required this.onRemoveRoom,
    required this.onReorder,
    required this.picture,
  });
}
