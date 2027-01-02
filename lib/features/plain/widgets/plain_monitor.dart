import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../monitoring/models/video_view.dart';
import '../../monitoring/providers/media_volume_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../../monitoring/providers/video_views_provider.dart';
import '../../monitoring/widgets/live_desk.dart';
import '../../monitoring/widgets/live_desk_actions.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/models/channel_mood.dart';
import '../../toy/models/monitor_layout.dart';
import '../../toy/screens/toy_picture_screen.dart';
import '../models/plain_palette.dart';
import 'plain_channel.dart';
import 'plain_desk_header.dart';
import 'plain_picture_look.dart';
import 'plain_picture_tile.dart';

/// The live monitor of the Plain look: everything the Playful one has, in the
/// same places, from edge to edge with hairlines between. Nothing moves by
/// itself.
class PlainMonitor extends ConsumerStatefulWidget {
  const PlainMonitor({super.key, required this.props});

  final LiveDeskProps props;

  /// The ground of the whole screen, for whoever paints around the monitor.
  static Color paper(ThemeData theme) => _calm(theme).paper;

  static PlainPalette _calm(ThemeData theme) =>
      plainPalette(theme, const ChannelMood(state: ChannelState.live));

  @override
  ConsumerState<PlainMonitor> createState() => _PlainMonitorState();
}

class _PlainMonitorState extends ConsumerState<PlainMonitor>
    with LiveDeskActions {
  @override
  LiveDeskProps get props => widget.props;

  @override
  Route<void> pictureRoute(
    String cameraId, {
    required Widget? Function(String cameraId) picture,
    required ValueChanged<String> onGoTo,
  }) =>
      ToyPictureScreen.route(
        cameraId: cameraId,
        picture: picture,
        onGoTo: onGoTo,
        look: const PlainPictureLook(),
      );

  @override
  Widget build(BuildContext context) {
    final (threshold, saver) = ref.watch(settingsProvider
        .select((s) => (s.levelThreshold, s.batterySaverMode)));
    final views = ref.watch(videoViewsProvider);
    final lowVolume = ref.watch(lowVolumeProvider);
    final startedAt = ref.watch(sessionHistoryProvider
        .select((history) => history.value?.current?.startedAt));
    final palette = PlainMonitor._calm(Theme.of(context));
    final cameras = props.cameras, pictures = this.pictures;

    PlainPictureTile tile(PictureSpot spot,
        {required bool named, String? more}) {
      final camera = cameras[spot.room], id = camera.cameraId;
      return PlainPictureTile(
        key: ValueKey('tile-$id'),
        camera: camera,
        kind: spot.kind,
        mood: ChannelMood.of(camera, threshold: threshold, batterySaver: saver),
        picture: spot.kind == TileKind.picture ? props.picture(id) : null,
        view: views[id] ?? VideoView.whole,
        named: named,
        moreLabel: more,
        onMore: more == null ? null : showAllPictures,
        onOpen: () => openPicture(id),
        onHide: () => setPicture(id, false),
        onShow: () => setPicture(id, true),
        onView: (view) => setView(id, view),
      );
    }

    Widget channel(RoomSpot spot, LiftWrapper? lift, MonitorLayout? _) {
      final camera = cameras[spot.room];
      // A channel has a hairline of its own below it, or on its right when it
      // stands. Lying ones side by side need one more.
      final beside = spot.rect.left > 0 &&
          (spot.form == ChannelForm.row || spot.form == ChannelForm.slim);
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: beside ? Border(left: BorderSide(color: palette.line)) : null,
        ),
        child: PlainChannel(
          lift: lift,
          camera: camera,
          form: spot.form,
          levelThreshold: threshold,
          batterySaver: saver,
          pictureOn: pictures.contains(camera.cameraId),
          actions: actionsFor(camera),
        ),
      );
    }

    return LayoutBuilder(builder: (context, box) {
      final header = PlainDeskHeaderSize.of(box.biggest);
      return LiveDesk(
        size: box.biggest,
        spacing: DeskSpacing.flush,
        headerHeight: header.height,
        header: PlainDeskHeader(
          size: header,
          palette: palette,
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
        onReorder: props.onReorder,
      );
    });
  }
}
