import 'package:flutter/material.dart';

import '../../toy/models/monitor_layout.dart';
import '../helpers/session_status.dart';
import '../models/player_state.dart';

/// The live monitor without its look: header, wall of pictures, desk. Where
/// everything goes and what stays alive when the layout changes is the same in
/// both looks; they only bring the parts.
class LiveDesk extends StatelessWidget {
  const LiveDesk({
    super.key,
    required this.size,
    required this.header,
    required this.headerHeight,
    required this.cameras,
    required this.status,
    required this.pictures,
    required this.tile,
    required this.channel,
    this.spacing = DeskSpacing.apart,
  });

  /// Everything, header included.
  final Size size;
  final Widget header;
  final double headerHeight;
  final List<CameraAudioState> cameras;
  final SessionStatus status;

  /// Ids of the cameras whose picture is on.
  final Set<String> pictures;

  /// Builds one screen of the wall. [named] is false right above the room's
  /// own channel; [more] is the wording of the key that brings the others.
  final Widget Function(PictureSpot spot, {required bool named, String? more})
      tile;
  final Widget Function(RoomSpot spot) channel;
  final DeskSpacing spacing;

  @override
  Widget build(BuildContext context) {
    final below = Size(size.width, size.height - headerHeight);
    final layout = MonitorLayout.compute(
      size: below,
      hasCamera: [for (final c in cameras) !c.isPeer],
      pictures: {
        for (final (i, c) in cameras.indexed)
          if (pictures.contains(c.cameraId)) i,
      },
      spacing: spacing,
    );
    final withCamera = cameras.where((c) => !c.isPeer).length;
    final more = pictures.length == 1 && withCamera > 1
        ? (withCamera == 2 ? 'Show both' : 'Show all')
        : null;
    ValueKey<String> key(String what, int room) =>
        ValueKey('$what-${cameras[room].cameraId}');

    return Stack(
      children: [
        if (cameras.isEmpty)
          Positioned.fill(
            key: const ValueKey('waiting'),
            top: headerHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: status == SessionStatus.error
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
            key: key('wall', spot.room),
            rect: spot.rect.translate(0, headerHeight),
            child: tile(spot,
                named: true, more: layout.wall.length == 1 ? more : null),
          ),
        // Above the wall, below the header: that is where the cables go.
        Positioned.fromRect(
          key: const ValueKey('desk'),
          rect: layout.desk.translate(0, headerHeight),
          child: SingleChildScrollView(
            primary: false,
            physics:
                layout.scrolls ? null : const NeverScrollableScrollPhysics(),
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
                        key: key('stand', spot.room),
                        rect: picture.rect,
                        child: tile(picture, named: false),
                      ),
                  for (final spot in layout.rooms)
                    Positioned.fromRect(
                      // By camera, so a channel keeps its open menu and its
                      // motion when the layout around it changes.
                      key: key('room', spot.room),
                      rect: spot.rect,
                      child: channel(spot),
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
          height: headerHeight,
          child: header,
        ),
      ],
    );
  }
}
