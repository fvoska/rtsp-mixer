import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../monitoring/helpers/session_status.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/models/video_view.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../../monitoring/providers/video_views_provider.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';
import '../models/channel_mood.dart';
import '../models/monitor_layout.dart';
import '../providers/channel_dress_provider.dart';
import '../screens/dress_up_screen.dart';
import '../screens/toy_picture_screen.dart';
import 'picture_tile.dart';
import 'room_sheets.dart';
import 'toy_channel.dart';
import 'toy_display.dart';

/// The live monitor of the Playful look: header, wall of pictures, desk.
///
/// Reads state and passes on what people ask for; it holds nothing a stream
/// depends on. Rooms can come and go at any moment, so every action looks up
/// the camera's place by its id when it runs.
class ToyMonitor extends ConsumerStatefulWidget {
  const ToyMonitor({super.key, required this.props});

  final LiveDeskProps props;

  @override
  ConsumerState<ToyMonitor> createState() => _ToyMonitorState();
}

class _ToyMonitorState extends ConsumerState<ToyMonitor> {
  LiveDeskProps get _props => widget.props;

  // Actions ----------------------------------------------------------------

  CameraAudioState? _camera(String id) {
    for (final c in _props.cameras) {
      if (c.cameraId == id) return c;
    }
    return null;
  }

  /// Runs [act] with the camera's place in the session right now; does nothing
  /// when it is gone.
  void _onRoom(String id, void Function(AudioPlayerNotifier, int) act) {
    try {
      final cameras = ref.read(audioPlayerProvider).value?.cameras ?? const [];
      final index = cameras.indexWhere((c) => c.cameraId == id);
      if (index < 0) return;
      act(ref.read(audioPlayerProvider.notifier), index);
    } catch (e) {
      appLog('UI', 'Action on $id failed (continuing): $e');
    }
  }

  bool _hasPicture(CameraAudioState c) =>
      !c.isPeer && _props.pictures.contains(c.cameraId);

  /// Ids of the pictures on screen, without leftovers of removed cameras.
  Set<String> get _pictures => {
        for (final c in _props.cameras)
          if (_hasPicture(c)) c.cameraId,
      };

  void _setPicture(String id, bool on) {
    final camera = _camera(id);
    if (camera == null || camera.isPeer) return;
    final next = _pictures;
    if (on ? !next.add(id) : !next.remove(id)) return;
    _props.onPictures(next);
  }

  void _showAll() => _props.onPictures({
        for (final c in _props.cameras)
          if (!c.isPeer) c.cameraId,
      });

  void _open(Route<void> route) =>
      Navigator.of(context, rootNavigator: true).push(route);

  void _openPicture(String id) {
    if (_camera(id) == null) return;
    // Through the widget, so the page follows a later change of the props.
    _open(ToyPictureScreen.route(
      cameraId: id,
      picture: (cameraId) => mounted ? _props.picture(cameraId) : null,
    ));
  }

  void _dressUp(String id) {
    final index = _props.cameras.indexWhere((c) => c.cameraId == id);
    if (index < 0) return;
    _open(DressUpScreen.route(cameraId: id, index: index));
  }

  Future<void> _remove(String id) async {
    final camera = _camera(id);
    if (camera == null) return;
    final sure = await confirmRemoveRoom(context, camera);
    if (sure && mounted && _camera(id) != null) _props.onRemoveRoom(id);
  }

  RoomActions _actionsFor(CameraAudioState camera) {
    final id = camera.cameraId;
    return RoomActions(
      onVolume: (v) {
        if (!v.isFinite) return;
        _onRoom(id, (player, i) => player.setVolume(i, v.clamp(0.0, 100.0)));
      },
      onToggleMute: () => _onRoom(id, (player, i) => player.toggleMute(i)),
      onToggleVideo: camera.isPeer
          ? null
          : () => _setPicture(id, !_pictures.contains(id)),
      onDressUp: () => _dressUp(id),
      onQuality: camera.availableQualities.length < 2
          ? null
          : () => showRoomQuality(
                context,
                cameraId: id,
                onPick: (q) =>
                    _onRoom(id, (player, i) => player.switchQuality(i, q)),
              ),
      onDetails: () => showRoomDetails(
        context,
        cameraId: id,
        pictureOn: _pictures.contains(id),
      ),
      onRemove: () => _remove(id),
    );
  }

  // Looks ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final (threshold, saver) = ref.watch(settingsProvider
        .select((s) => (s.levelThreshold, s.batterySaverMode)));
    final dresses = ref.watch(channelDressProvider);
    final views = ref.watch(videoViewsProvider);
    final startedAt = ref.watch(sessionHistoryProvider
        .select((history) => history.value?.current?.startedAt));

    final cameras = _props.cameras;
    final rooms = [
      for (var i = 0; i < cameras.length; i++)
        _Room(
          camera: cameras[i],
          mood: ChannelMood.of(cameras[i],
              threshold: threshold, batterySaver: saver),
          dress:
              dresses[cameras[i].cameraId] ?? ChannelDress.defaultFor(i),
        ),
    ];
    final pictures = _pictures;
    final withCamera = cameras.where((c) => !c.isPeer).length;

    PictureTile tile(PictureSpot spot, {required bool named, String? more}) {
      final room = rooms[spot.room], id = room.id;
      return PictureTile(
        key: ValueKey('tile-$id'),
        camera: room.camera,
        kind: spot.kind,
        dress: room.dress,
        mood: room.mood,
        picture: spot.kind == TileKind.picture ? _props.picture(id) : null,
        view: views[id] ?? VideoView.whole,
        named: named,
        still: saver,
        moreLabel: more,
        onMore: more == null ? null : _showAll,
        onOpen: () => _openPicture(id),
        onHide: () => _setPicture(id, false),
        onShow: () => _setPicture(id, true),
      );
    }

    return LayoutBuilder(builder: (context, box) {
      final header = ToyHeaderSize.of(box.biggest);
      final below = Size(box.maxWidth, box.maxHeight - header.height);
      final layout = MonitorLayout.compute(
        size: below,
        hasCamera: [for (final c in cameras) !c.isPeer],
        pictures: {
          for (var i = 0; i < cameras.length; i++)
            if (_hasPicture(cameras[i])) i,
        },
      );
      final more = pictures.length == 1 && withCamera > 1
          ? (withCamera == 2 ? 'Show both' : 'Show all')
          : null;

      return Stack(
        children: [
          if (cameras.isEmpty)
            Positioned.fill(
              key: const ValueKey('waiting'),
              top: header.height,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _props.status == SessionStatus.error
                      ? Text(
                          'No room could be started. Stop, then start again.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge,
                        )
                      : const CircularProgressIndicator(),
                ),
              ),
            ),
          for (final spot in layout.wall)
            Positioned.fromRect(
              key: ValueKey('wall-${rooms[spot.room].id}'),
              rect: spot.rect.translate(0, header.height),
              child: tile(spot,
                  named: true, more: layout.wall.length == 1 ? more : null),
            ),
          // Above the wall, below the header: that is where the cables go.
          Positioned.fromRect(
            key: const ValueKey('desk'),
            rect: layout.desk.translate(0, header.height),
            child: SingleChildScrollView(
              primary: false,
              physics: layout.scrolls
                  ? null
                  : const NeverScrollableScrollPhysics(),
              clipBehavior: layout.scrolls ? Clip.hardEdge : Clip.none,
              child: SizedBox(
                width: below.width,
                height: layout.deskHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final spot in layout.rooms)
                      if (spot.picture case final picture?)
                        Positioned.fromRect(
                          key: ValueKey('stand-${rooms[spot.room].id}'),
                          rect: picture.rect,
                          child: tile(picture, named: false),
                        ),
                    for (final spot in layout.rooms)
                      Positioned.fromRect(
                        // By camera, so a channel keeps its open menu and its
                        // motion when the layout around it changes.
                        key: ValueKey('room-${rooms[spot.room].id}'),
                        rect: spot.rect,
                        child: ToyChannel(
                          camera: rooms[spot.room].camera,
                          form: spot.form,
                          dress: rooms[spot.room].dress,
                          levelThreshold: threshold,
                          batterySaver: saver,
                          pictureOn: pictures.contains(rooms[spot.room].id),
                          // One picture takes the speaker from every standing
                          // channel, so their faders stay level.
                          showSpeaker: pictures.isEmpty,
                          actions: _actionsFor(rooms[spot.room].camera),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('header'),
            left: 0,
            top: 0,
            right: 0,
            height: header.height,
            child: ToyDisplay(
              size: header,
              sidePadding: MonitorLayout.sidePadding(below),
              cameras: cameras,
              status: _props.status,
              startedAt: startedAt,
              onAddRoom: _props.onAddRoom,
              onHidePictures: pictures.length < 2
                  ? null
                  : () => _props.onPictures(const {}),
              onStop: _props.onStop,
            ),
          ),
        ],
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
