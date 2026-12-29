import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../toy/models/monitor_layout.dart';
import '../helpers/session_status.dart';
import '../models/player_state.dart';

/// Makes the body of a channel its handle; see [LiveDesk.channel].
typedef LiftWrapper = Widget Function(Widget body);

/// The live monitor without its look: header, wall of pictures, desk. Where
/// everything goes and what stays alive when the layout changes is the same in
/// both looks; they only bring the parts.
///
/// A channel held for a moment comes off the desk and can be put down
/// elsewhere. The others make room while it is moved.
class LiveDesk extends StatefulWidget {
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
    this.onReorder,
    this.over,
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

  /// Builds a channel. It puts [lift] around what lies behind its keys and
  /// fader, so none of them is ever taken for the handle. Null when there is
  /// nothing to change places with.
  /// With the whole layout while nothing is being moved, otherwise without.
  final Widget Function(
      RoomSpot spot, LiftWrapper? lift, MonitorLayout? resting) channel;

  /// Gets the ids of all rooms in their new order.
  final ValueChanged<List<String>>? onReorder;
  final DeskSpacing spacing;

  /// Drawn over pictures and channels, under the header, on everything below
  /// it. Not while a channel is being moved.
  final Widget Function(MonitorLayout layout, ScrollController scroll)? over;

  @override
  State<LiveDesk> createState() => _LiveDeskState();
}

class _LiveDeskState extends State<LiveDesk> {
  static const _glide = Duration(milliseconds: 200);

  final _deskKey = GlobalKey();
  final _scroll = ScrollController();

  /// The order on screen while a channel is in the hand and until all have
  /// come to rest, as camera ids. Null leaves it to the widget.
  List<String>? _order;

  /// The channel in the hand, where the finger is on the desk, and where on
  /// the channel it holds it.
  String? _lifted;
  Offset _finger = Offset.zero;
  Offset _hold = Offset.zero;
  Timer? _rest;

  /// Of the last build, in the order on screen.
  List<RoomSpot> _spots = const [];

  String _idAt(int room) => widget.cameras[room].cameraId;

  @override
  void didUpdateWidget(LiveDesk old) {
    super.didUpdateWidget(old);
    // Removed while it was in the hand.
    if (_lifted != null && !widget.cameras.any((c) => c.cameraId == _lifted)) {
      _lifted = null;
      _order = null;
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Places in [LiveDesk.cameras], in the order on screen.
  List<int> get _shown {
    final order = _order;
    final all = [for (var i = 0; i < widget.cameras.length; i++) i];
    if (order == null) return all;
    // A room that has just joined is not in it yet.
    int rank(int room) {
      final at = order.indexOf(_idAt(room));
      return at < 0 ? order.length + room : at;
    }

    return all..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  Offset? _onDesk(Offset global) {
    final box = _deskKey.currentContext?.findRenderObject();
    return box is RenderBox && box.attached ? box.globalToLocal(global) : null;
  }

  void _lift(String id, Offset global) {
    final at = _onDesk(global);
    if (at == null || _lifted != null) return;
    for (final spot in _spots) {
      if (_idAt(spot.room) != id) continue;
      unawaited(HapticFeedback.mediumImpact().catchError((Object _) {}));
      _rest?.cancel();
      setState(() {
        _order = [for (final room in _shown) _idAt(room)];
        _lifted = id;
        _hold = at - spot.rect.topLeft;
        _finger = at;
      });
      return;
    }
  }

  void _move(String id, Offset global) {
    final at = _onDesk(global), order = _order;
    if (at == null || order == null || _lifted != id) return;
    setState(() {
      _finger = at;
      for (final (place, spot) in _spots.indexed) {
        final picture = spot.picture;
        final whole = picture == null
            ? spot.rect
            : spot.rect.expandToInclude(picture.rect);
        if (!whole.contains(at)) continue;
        if (order.indexOf(id) != place) {
          _order = [...order]
            ..remove(id)
            ..insert(place, id);
        }
        return;
      }
    });
  }

  void _drop(String id) {
    final order = _order;
    if (order == null || _lifted != id) return;
    setState(() => _lifted = null);
    _rest = Timer(_glide, () {
      if (mounted) setState(() => _order = null);
    });
    final before = [for (final c in widget.cameras) c.cameraId];
    if (!listEquals(before, order)) widget.onReorder?.call(order);
  }

  Widget _handle(String id, Widget body) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        // "Reorder" in the menu does the same for those who cannot drag.
        excludeFromSemantics: true,
        onLongPressStart: (d) => _lift(id, d.globalPosition),
        onLongPressMoveUpdate: (d) => _move(id, d.globalPosition),
        onLongPressEnd: (_) => _drop(id),
        onLongPressCancel: () => _drop(id),
        child: body,
      );

  @override
  Widget build(BuildContext context) {
    final LiveDesk(
      :size, :header, :headerHeight, :cameras, :status, :pictures, :tile, //
    ) = widget;
    final below = Size(size.width, size.height - headerHeight);
    final shown = _shown;
    final layout = MonitorLayout.compute(
      size: below,
      hasCamera: [for (final room in shown) !cameras[room].isPeer],
      pictures: {
        for (final (place, room) in shown.indexed)
          if (pictures.contains(_idAt(room))) place,
      },
      spacing: widget.spacing,
    ).withRooms(shown);
    _spots = layout.rooms;
    // Things only glide while somebody rearranges them. After turning the
    // phone or adding a room everything is in its place at once.
    final glide = _order == null || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _glide;
    final movable = widget.onReorder != null && cameras.length > 1;
    final withCamera = cameras.where((c) => !c.isPeer).length;
    final more = pictures.length == 1 && withCamera > 1
        ? (withCamera == 2 ? 'Show both' : 'Show all')
        : null;
    ValueKey<String> key(String what, int room) =>
        ValueKey('$what-${_idAt(room)}');

    Widget place(Key key, Rect rect, Widget child, {bool held = false}) =>
        AnimatedPositioned.fromRect(
          key: key,
          rect: rect,
          duration: held ? Duration.zero : glide,
          curve: Curves.easeOut,
          child: child,
        );

    Widget channel(RoomSpot spot) {
      final id = _idAt(spot.room), held = id == _lifted;
      return place(
        // By camera, so a channel keeps its open menu and its motion when the
        // layout around it changes.
        key('room', spot.room),
        held ? (_finger - _hold) & spot.rect.size : spot.rect,
        held: held,
        AnimatedScale(
          scale: held ? 1.04 : 1,
          duration: glide,
          child: widget.channel(
              spot,
              movable ? (body) => _handle(id, body) : null,
              _order == null ? layout : null),
        ),
      );
    }

    return Stack(
      children: [
        if (cameras.isEmpty)
          Positioned.fill(
            key: const ValueKey('waiting'),
            top: headerHeight,
            child: _Waiting(failed: status == SessionStatus.error),
          ),
        for (final spot in layout.wall)
          place(
            key('wall', spot.room),
            spot.rect.translate(0, headerHeight),
            tile(spot,
                named: true, more: layout.wall.length == 1 ? more : null),
          ),
        // Above the wall, below the header: that is where the cables go.
        Positioned.fromRect(
          key: const ValueKey('desk'),
          rect: layout.desk.translate(0, headerHeight),
          child: SingleChildScrollView(
            controller: _scroll,
            physics:
                layout.scrolls ? null : const NeverScrollableScrollPhysics(),
            clipBehavior: layout.scrolls ? Clip.hardEdge : Clip.none,
            child: SizedBox(
              key: _deskKey,
              width: below.width,
              height: layout.deskHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final spot in layout.rooms)
                    if (spot.picture case final picture?)
                      place(key('stand', spot.room), picture.rect,
                          tile(picture, named: false)),
                  for (final spot in layout.rooms)
                    if (_idAt(spot.room) != _lifted) channel(spot),
                  // On top of all the others.
                  for (final spot in layout.rooms)
                    if (_idAt(spot.room) == _lifted) channel(spot),
                ],
              ),
            ),
          ),
        ),
        if (widget.over case final over? when _order == null)
          Positioned.fill(
            key: const ValueKey('over'),
            top: headerHeight,
            child: IgnorePointer(child: over(layout, _scroll)),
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

/// No room to show: the app has just started and does not know yet which ones
/// were on, or none came up.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.failed});

  final bool failed;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              if (!failed) const CircularProgressIndicator(),
              Text(
                failed
                    ? 'No room could be started. Stop, then start again.'
                    : 'Looking for your rooms',
                textAlign: TextAlign.center,
                style: failed
                    ? Theme.of(context).textTheme.bodyLarge
                    : Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
      );
}
