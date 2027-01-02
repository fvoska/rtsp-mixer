import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/models/video_view.dart';
import '../../monitoring/providers/media_volume_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../../monitoring/providers/video_views_provider.dart';
import '../../monitoring/widgets/live_desk.dart';
import '../../monitoring/widgets/live_desk_actions.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';
import '../models/channel_mood.dart';
import '../models/monitor_layout.dart';
import '../providers/channel_dress_provider.dart';
import '../screens/dress_up_screen.dart';
import '../screens/toy_picture_screen.dart';
import 'picture_tile.dart';
import 'picture_wires.dart';
import 'toy_channel.dart';
import 'toy_channel_motion.dart';
import 'toy_display.dart';

/// The live monitor of the Playful look: header, wall of pictures, desk.
///
/// Reads state and passes on what people ask for; it holds nothing a stream
/// depends on.
class ToyMonitor extends ConsumerStatefulWidget {
  const ToyMonitor({super.key, required this.props});

  final LiveDeskProps props;

  @override
  ConsumerState<ToyMonitor> createState() => _ToyMonitorState();
}

class _ToyMonitorState extends ConsumerState<ToyMonitor> with LiveDeskActions {
  @override
  LiveDeskProps get props => widget.props;

  /// Time to pull the plug before the channel goes.
  @override
  Duration get leaveTime => const Duration(milliseconds: 500);

  @override
  Route<void> pictureRoute(
    String cameraId, {
    required Widget? Function(String cameraId) picture,
    required ValueChanged<String> onGoTo,
  }) =>
      ToyPictureScreen.route(
          cameraId: cameraId, picture: picture, onGoTo: onGoTo);

  @override
  void dressUp(String id) {
    final index = props.cameras.indexWhere((c) => c.cameraId == id);
    if (index < 0) return;
    openPage(DressUpScreen.route(cameraId: id, index: index));
  }

  @override
  Widget build(BuildContext context) {
    final (threshold, saver) = ref.watch(settingsProvider
        .select((s) => (s.levelThreshold, s.batterySaverMode)));
    final dresses = ref.watchDresses();
    final views = ref.watch(videoViewsProvider);
    final lowVolume = ref.watch(lowVolumeProvider);
    final startedAt = ref.watch(sessionHistoryProvider
        .select((history) => history.value?.current?.startedAt));

    final cameras = props.cameras;
    final rooms = [
      for (final (i, camera) in cameras.indexed)
        _Room(
          camera: camera,
          mood:
              ChannelMood.of(camera, threshold: threshold, batterySaver: saver),
          dress: dresses[camera.cameraId] ?? ChannelDress.defaultFor(i),
        ),
    ];
    final pictures = this.pictures;

    PictureTile tile(PictureSpot spot, {required bool named, String? more}) {
      final room = rooms[spot.room], id = room.id;
      return PictureTile(
        key: ValueKey('tile-$id'),
        camera: room.camera,
        kind: spot.kind,
        dress: room.dress,
        mood: room.mood,
        picture: spot.kind == TileKind.picture ? props.picture(id) : null,
        view: views[id] ?? VideoView.whole,
        named: named,
        still: saver,
        moreLabel: more,
        onMore: more == null ? null : showAllPictures,
        onOpen: () => openPicture(id),
        onHide: () => setPicture(id, false),
        onShow: () => setPicture(id, true),
        onView: (view) => setView(id, view),
      );
    }

    List<PictureWire> wires(MonitorLayout layout) => pictureWires(
          layout,
          pictures: {
            for (final (i, c) in cameras.indexed)
              if (pictures.contains(c.cameraId)) i,
          },
          // A room that is gone has its cable hanging loose, and one that is
          // being removed has just been unplugged.
          wired: (room) =>
              ChannelMotion.isPlugged(rooms[room].mood) &&
              !leaving.contains(rooms[room].id),
        );

    ToyChannel channel(
            RoomSpot spot, LiftWrapper? lift, MonitorLayout? resting) =>
        ToyChannel(
          lift: lift,
          wired: resting != null &&
              wires(resting).any((wire) => wire.room == spot.room),
          camera: rooms[spot.room].camera,
          form: spot.form,
          dress: rooms[spot.room].dress,
          levelThreshold: threshold,
          batterySaver: saver,
          pictureOn: pictures.contains(rooms[spot.room].id),
          unplugged: leaving.contains(rooms[spot.room].id),
          actions: actionsFor(rooms[spot.room].camera),
        );

    return LayoutBuilder(builder: (context, box) {
      final header = ToyHeaderSize.of(box.biggest);
      return LiveDesk(
        size: box.biggest,
        headerHeight: header.height,
        header: ToyDisplay(
          size: header,
          sidePadding: MonitorLayout.sidePadding(
              Size(box.maxWidth, box.maxHeight - header.height)),
          cameras: cameras,
          status: props.status,
          startedAt: startedAt,
          onAddRoom: props.onAddRoom,
          onHidePictures: pictures.length < 2
              ? null
              : () => props.onPictures(const {}),
          onStop: props.onStop,
          lowVolume: lowVolume,
          onVolume: () => ref.read(mediaVolumeSourceProvider).show(),
        ),
        cameras: cameras,
        status: props.status,
        pictures: pictures,
        leaving: leaving,
        leaveTime: leaveTime,
        tile: tile,
        channel: channel,
        over: (layout, scroll) => CustomPaint(
          painter: PictureWirePainter(
            wires: wires(layout),
            desk: layout.desk,
            scroll: scroll,
          ),
        ),
        onReorder: props.onReorder,
      );
    });
  }
}

@immutable
class _Room {
  const _Room({required this.camera, required this.mood, required this.dress});

  final CameraAudioState camera;
  final ChannelMood mood;
  final ChannelDress dress;

  String get id => camera.cameraId;
}
