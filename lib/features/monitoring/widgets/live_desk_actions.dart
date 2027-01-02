import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/widgets/room_sheets.dart';
import '../models/player_state.dart';
import '../helpers/desk_reading.dart';
import '../models/video_view.dart';
import '../providers/audio_player_provider.dart';
import '../providers/video_views_provider.dart';
import 'live_desk.dart';
import 'room_order_sheet.dart';

/// What people can do on the live monitor, the same in both looks.
///
/// Rooms can come and go at any moment, so every action looks up the camera's
/// place by its id when it runs.
mixin LiveDeskActions<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  LiveDeskProps get props;

  /// One camera's picture over the whole screen, in this look. [onGoTo] is
  /// told when it goes to the picture of another room.
  Route<void> pictureRoute(
    String cameraId, {
    required Widget? Function(String cameraId) picture,
    required ValueChanged<String> onGoTo,
  });

  /// Rooms that somebody removed and that are still on their way off the
  /// screen, by camera id.
  final leaving = <String>{};

  /// How long that takes. The room is heard until then.
  Duration get leaveTime => LiveDesk.fade;

  /// Only in a look that has something to dress up.
  void dressUp(String id) {}

  CameraAudioState? _camera(String id) {
    for (final c in props.cameras) {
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

  /// Ids of the pictures on screen, without leftovers of removed cameras.
  Set<String> get pictures => {
        for (final c in props.cameras)
          if (!c.isPeer && props.pictures.contains(c.cameraId)) c.cameraId,
      };

  void setPicture(String id, bool on) {
    final camera = _camera(id);
    if (camera == null || camera.isPeer) return;
    final next = pictures;
    if (on ? !next.add(id) : !next.remove(id)) return;
    props.onPictures(next);
  }

  /// Remembers which part of a picture somebody zoomed to.
  void setView(String id, VideoView view) {
    try {
      ref.read(videoViewsProvider.notifier).setView(id, view);
    } catch (e) {
      appLog('VIDEO', 'Could not remember picture zoom: $e');
    }
  }

  void showAllPictures() => props.onPictures({
        for (final c in props.cameras)
          if (!c.isPeer) c.cameraId,
      });

  /// Completes as soon as the page begins to close.
  Future<void> openPage(Route<void> route) =>
      Navigator.of(context, rootNavigator: true).push(route);

  Future<void> openPicture(String id) async {
    if (_camera(id) == null) return;
    // A room gone to from the full screen may have no picture on the monitor.
    // It gets one for as long as it is looked at: having looked around costs
    // no more traffic afterwards, and the monitor is as it was left.
    String? lent;
    void lookAt(String? room) {
      if (!mounted || lent != null && lent == room) return;
      final before = pictures, next = {...before}..remove(lent);
      lent = null;
      final camera = room == null ? null : _camera(room);
      if (camera != null && !camera.isPeer && next.add(room!)) lent = room;
      if (!setEquals(before, next)) props.onPictures(next);
    }

    await openPage(pictureRoute(
      id,
      // Through the widget, so the page follows a later change of the props.
      picture: (cameraId) => mounted ? props.picture(cameraId) : null,
      onGoTo: lookAt,
    ));
    lookAt(null);
  }

  Future<void> _remove(String id) async {
    final camera = _camera(id);
    if (camera == null || leaving.contains(id)) return;
    final sure = await confirmRemoveRoom(context, camera);
    if (!sure || !mounted || _camera(id) == null) return;
    final remove = props.onRemoveRoom;
    if (MediaQuery.disableAnimationsOf(context)) return remove(id);
    if (!leaving.add(id)) return;
    setState(() {});
    // By the clock and not by the animation, which stands still while the
    // screen is off: a room somebody removed must not stay on.
    Timer(leaveTime, () {
      // Together, so that it is never seen again in between. Should it not go,
      // it comes back into view.
      if (mounted) setState(() => leaving.remove(id));
      remove(id);
    });
  }

  void _reorder() => showRoomOrder(
        context,
        rooms: [
          for (final c in props.cameras) (id: c.cameraId, name: roomName(c)),
        ],
        onReorder: (ids) {
          if (mounted) props.onReorder(ids);
        },
      );

  RoomActions actionsFor(CameraAudioState camera) {
    final id = camera.cameraId;
    return RoomActions(
      onVolume: (v) {
        if (!v.isFinite) return;
        _onRoom(id, (player, i) => player.setVolume(i, v.clamp(0.0, 100.0)));
      },
      onToggleMute: () => _onRoom(id, (player, i) => player.toggleMute(i)),
      onToggleVideo: camera.isPeer
          ? null
          : () => setPicture(id, !pictures.contains(id)),
      onDressUp: () => dressUp(id),
      onQuality: camera.availableQualities.length < 2
          ? null
          : () => showRoomQuality(context, cameraId: id),
      onDetails: () => showRoomDetails(
        context,
        cameraId: id,
        pictureOn: pictures.contains(id),
      ),
      onRemove: () => _remove(id),
      onReorder: props.cameras.length < 2 ? null : _reorder,
    );
  }
}
