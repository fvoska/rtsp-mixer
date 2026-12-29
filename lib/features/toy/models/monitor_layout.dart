import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'channel_contract.dart';
import 'channel_geometry.dart';

/// What a tile of the picture wall shows.
enum TileKind {
  /// The live picture.
  picture,

  /// The room has no camera.
  soundOnly,

  /// The room has a camera whose picture is off.
  offer,
}

/// Wider than this, a tile has room for buttons.
const kBigTileWidth = 260.0;

/// A lower picture shows nothing anyone could recognise. Rather than going
/// below it the desk scrolls. Only what a very small screen can hold is less.
const kMinTileHeight = 80.0;

/// So many pictures are always on screen together; only channels scroll.
const kAlwaysInSight = 4;

/// Below this a standing channel has no fader left worth having.
const kMinStandingHeight = 330.0;

/// The same for channels as narrow as [width]: there the speaker cannot move
/// beside the name, and nothing may be left out.
double minStandingHeight(double width) => width < ChannelGeometry.besideWidth
    ? kMinStandingHeight + 60
    : kMinStandingHeight;

@immutable
class PictureSpot {
  final int room;
  final TileKind kind;
  final Rect rect;

  const PictureSpot(
      {required this.room, required this.kind, required this.rect});

  bool get isBig => rect.width > kBigTileWidth;

  PictureSpot _of(List<int> rooms) =>
      PictureSpot(room: rooms[room], kind: kind, rect: rect);
}

@immutable
class RoomSpot {
  final int room;
  final ChannelForm form;

  /// Where the channel stands, inside the desk's content.
  final Rect rect;

  /// The tile directly above the channel, also inside the desk's content.
  final PictureSpot? picture;

  const RoomSpot({
    required this.room,
    required this.form,
    required this.rect,
    this.picture,
  });
}

/// The space around what stands on the desk.
@immutable
class DeskSpacing {
  /// Nothing around anything: rooms and pictures reach from edge to edge, and
  /// channels grow into what is left over.
  final bool isFlush;

  /// Around lying channels.
  final double lieTop, lieGap, rowGap;

  /// Around standing ones.
  final double standTop, stripGap, wideStripGap;

  /// Below the last channel.
  final double bottom, wideBottom;

  /// Between tiles, and between a tile and its own channel.
  final double tileTop, tileGap, pairGap, stripTileGap;

  /// Between lying channels side by side.
  final double columnGap;

  const DeskSpacing._({
    this.isFlush = false,
    this.lieTop = 0,
    this.lieGap = 0,
    this.rowGap = 0,
    this.standTop = 0,
    this.stripGap = 0,
    this.wideStripGap = 0,
    this.bottom = 0,
    this.wideBottom = 0,
    this.tileTop = 0,
    this.tileGap = 0,
    this.pairGap = 0,
    this.stripTileGap = 0,
    this.columnGap = 0,
  });

  /// Toys stand apart. A standing one needs 14 for the bow of its cable,
  /// and the right one of two lying ones takes its cable through the
  /// gap between them.
  static const apart = DeskSpacing._(
    lieTop: 6,
    lieGap: 6,
    rowGap: 8,
    standTop: 14,
    stripGap: 10,
    wideStripGap: 14,
    bottom: 8,
    wideBottom: 20,
    tileTop: 4,
    tileGap: 6,
    pairGap: 4,
    stripTileGap: 12,
    columnGap: 22,
  );

  static const flush = DeskSpacing._(isFlush: true);
}

/// Where everything below the header of the live monitor goes: a wall of
/// pictures that stays put, and under it the desk with one channel per room,
/// the only part that may scroll.
///
/// Pictures get the largest size at which the channels still fit. On a short
/// screen they shrink first, then the channels lie down, then the desk
/// scrolls. Up to [kAlwaysInSight] pictures never do; when more of them would
/// get lower than [kMinTileHeight], each joins its channel and both scroll.
@immutable
class MonitorLayout {
  final List<PictureSpot> wall;

  /// Height of the tiles together, without the space around them.
  final double wallHeight;

  /// The part of the screen the desk is seen through.
  final Rect desk;

  /// Height of everything on the desk.
  final double deskHeight;

  /// Horizontal: the rooms stand side by side.
  final Axis direction;
  final List<RoomSpot> rooms;

  const MonitorLayout._({
    this.wall = const [],
    this.wallHeight = 0,
    required this.desk,
    required this.deskHeight,
    required this.direction,
    required this.rooms,
  });

  /// The same places for other rooms: the one at place i is [rooms] of i.
  MonitorLayout withRooms(List<int> rooms) => MonitorLayout._(
        wall: [for (final tile in wall) tile._of(rooms)],
        wallHeight: wallHeight,
        desk: desk,
        deskHeight: deskHeight,
        direction: direction,
        rooms: [
          for (final r in this.rooms)
            RoomSpot(
              room: rooms[r.room],
              form: r.form,
              rect: r.rect,
              picture: r.picture?._of(rooms),
            ),
        ],
      );

  bool get scrolls => deskHeight > desk.height + 0.01;

  /// Each room has its own tile directly above it.
  bool get isPaired => rooms.any((r) => r.picture != null);

  /// [size] is the space below the header. [pictures] holds the places of the
  /// rooms whose picture is on.
  static MonitorLayout compute({
    required Size size,
    required List<bool> hasCamera,
    required Set<int> pictures,
    DeskSpacing spacing = DeskSpacing.apart,
  }) =>
      _Planner(size, hasCamera, pictures, spacing).plan();

  /// Space left and right of everything, so the header can line up with it.
  static double sidePadding(Size size) =>
      isWide(size) && size.height >= _lowScreen ? 20 : 12;

  /// Wide enough for rooms side by side with full controls. A small phone held
  /// sideways counts, although the tab rail leaves it less than 600.
  static bool isWide(Size size) =>
      size.width >= 600 || (size.width >= 548 && size.width > size.height * 1.5);

  static const _lowScreen = 440.0;
}

class _Planner {
  _Planner(Size size, this.hasCamera, Set<int> pictures, this.space)
      : width = size.width.isFinite ? math.max(0, size.width) : 0,
        height = size.height.isFinite ? math.max(0, size.height) : 0,
        shown = [
          for (var i = 0; i < hasCamera.length; i++)
            if (hasCamera[i] && pictures.contains(i)) i,
        ];

  final double width;
  final double height;
  final List<bool> hasCamera;
  final DeskSpacing space;

  /// Rooms whose picture is shown, in order.
  final List<int> shown;

  int get n => hasCamera.length;
  late final double pad =
      space.isFlush ? 0 : MonitorLayout.sidePadding(Size(width, height));
  late final double inner = math.max(0, width - 2 * pad);

  static const _minSlimWidth = 204.0;
  static const _minStripWidth = 100.0;

  /// Not even a few pictures are drawn below this.
  static const _leastTile = 36.0;

  static double _tileHeight(double w) => (w * 9 / 16).roundToDouble();
  static double _tileWidth(double h) => (h * 16 / 9).floorToDouble();

  /// Height of [count] slim rows with the space around them.
  double _slimDesk(int count) => count <= 0
      ? 0
      : space.lieTop +
          count * kSlimChannelHeight +
          (count - 1) * space.lieGap +
          space.bottom;

  /// Left edge and width of place [i] of [count] side by side: in the middle
  /// when they have a width of their own ([centred]), otherwise over all of
  /// [inner]. Flush ones then meet on whole pixels and leave none over.
  (double, double) _place(int i, int count, double gap, {double? centred}) {
    if (centred case final w?) {
      final left = (width - count * w - (count - 1) * gap) / 2;
      return (left + i * (w + gap), w);
    }
    if (space.isFlush) {
      final left = (i * width / count).roundToDouble();
      final right = i == count - 1
          ? width
          : ((i + 1) * width / count).roundToDouble();
      return (left, right - left);
    }
    final w = _share(count, gap);
    return (pad + i * (w + gap), w);
  }

  /// The width each of [count] gets side by side.
  double _share(int count, double gap) =>
      ((inner - gap * (count - 1)) / count).floorToDouble();

  TileKind _kindOf(int room) => shown.contains(room)
      ? TileKind.picture
      : hasCamera[room]
          ? TileKind.offer
          : TileKind.soundOnly;

  MonitorLayout plan() {
    if (n == 0) return _desk(const [], 0, const [], 0, Axis.vertical);
    return MonitorLayout.isWide(Size(width, height)) ? _wide() : _phone();
  }

  MonitorLayout _desk(
    List<PictureSpot> wall,
    double wallHeight,
    List<RoomSpot> rooms,
    double deskHeight,
    Axis direction,
  ) {
    final top = wallHeight > 0 ? space.tileTop + wallHeight : 0.0;
    return MonitorLayout._(
      wall: wall,
      wallHeight: wallHeight,
      desk: Rect.fromLTWH(0, top, width, math.max(0, height - top)),
      deskHeight: deskHeight,
      direction: direction,
      rooms: rooms,
    );
  }

  // Phone ------------------------------------------------------------------

  MonitorLayout _phone() {
    if (shown.isEmpty) return _phoneDesk(const [], 0);
    if (n == 2 && shown.length == 2) {
      final pairs = _phonePairs();
      if (pairs != null) return pairs;
    }

    // Three slim rows are worth more than a larger picture; from the fourth
    // the desk scrolls anyway.
    final wanted =
        height - space.tileTop - math.min(_slimDesk(n), _slimDesk(3));
    if (shown.length == 1) {
      var h = math.min(_tileHeight(inner), wanted.floorToDouble());
      final w = h >= _tileHeight(inner) ? inner : _tileWidth(h);
      if (w > kBigTileWidth) {
        return _phoneDesk(
            [_tile(shown.first, (width - w) / 2, space.tileTop, w, h)], h);
      }
    }
    if (n == 3 && shown.length == 3) {
      final low = _grid(shown.sublist(1), 2).height;
      // The large one gives way, as long as it is still a large one.
      final full = _tileHeight(inner);
      final big = math.min(full, (wanted - space.tileGap - low).floorToDouble());
      final w = big >= full ? inner : _tileWidth(math.max(0, big));
      if (w > kBigTileWidth) {
        final small = _grid(shown.sublist(1), 2,
            top: space.tileTop + big + space.tileGap);
        final h = big + space.tileGap + small.height;
        return _phoneDesk([
          _tile(shown.first, (width - w) / 2, space.tileTop, w, big),
          ...small.tiles,
        ], h);
      }
    }

    // Lines of small pictures. A hole at the end offers another room.
    final lines = (shown.length / 2).ceil();
    final tiles = [...shown, ..._offers(2 * lines - shown.length)];
    var grid = _grid(tiles, 2);
    // Rather a little lower than a channel out of sight.
    final over = _slimDesk(n) - (height - space.tileTop - grid.height);
    if (over > 0 && over <= 16 * lines) {
      final old = grid.tiles.first.rect.height;
      final h = (old - over / lines).floorToDouble();
      grid = space.isFlush
          // Edge to edge they stay as wide and lose a little above and below.
          ? (
              tiles: [
                for (final (i, t) in grid.tiles.indexed)
                  PictureSpot(
                    room: t.room,
                    kind: t.kind,
                    rect: Rect.fromLTWH(t.rect.left,
                        t.rect.top - (i ~/ 2) * (old - h), t.rect.width, h),
                  ),
              ],
              height: grid.height - lines * (old - h),
            )
          : _grid(tiles, 2, maxTileHeight: h);
    }
    final left = height - space.tileTop - grid.height;
    // A row and a half still tells that there is more below.
    if (left >= math.min(_slimDesk(n), 168)) {
      return _phoneDesk(grid.tiles, grid.height);
    }
    final wall = _fixedWall();
    return wall == null ? _pairs(1) : _phoneDesk(wall.tiles, wall.height);
  }

  /// Two rooms, two pictures: each picture directly above its own slim row.
  MonitorLayout? _phonePairs() {
    final around = space.lieTop + space.rowGap + space.bottom;
    var row = space.pairGap + kSlimChannelHeight;
    final full = _tileHeight(inner);
    final h = math.min(full, ((height - around) / 2 - row).floorToDouble());
    if (h <= 0) return null;
    final w = h >= full ? inner : _tileWidth(h);
    if (w <= kBigTileWidth) return null;
    if (space.isFlush) row = (height / 2).floorToDouble() - h;
    final rooms = <RoomSpot>[];
    var y = space.lieTop;
    for (var i = 0; i < 2; i++) {
      rooms.add(RoomSpot(
        room: i,
        form: ChannelForm.slim,
        rect: Rect.fromLTWH(
            pad, y + h + space.pairGap, inner, row - space.pairGap),
        picture: _tile(i, (width - w) / 2, y, w, h),
      ));
      y += h + row + space.rowGap;
    }
    return _desk(
        const [], 0, rooms, y - space.rowGap + space.bottom, Axis.vertical);
  }

  MonitorLayout _phoneDesk(List<PictureSpot> wall, double wallHeight) {
    final left = height - (wallHeight > 0 ? space.tileTop + wallHeight : 0);
    final standing = left - space.standTop - space.bottom;
    final gap = space.stripGap;
    final w = _share(n, gap);
    final stands = standing >= minStandingHeight(w) &&
        (n == 1 ||
            (n <= 3 &&
                w >= _minStripWidth &&
                (wallHeight == 0 || left >= 400)));
    if (stands) {
      RoomSpot spot(int i) {
        final (x, w) = _place(i, n, gap);
        return RoomSpot(
          room: i,
          form: n == 1 ? ChannelForm.radio : ChannelForm.strip,
          rect: Rect.fromLTWH(x, space.standTop, w, standing),
        );
      }

      return _desk(wall, wallHeight, [for (var i = 0; i < n; i++) spot(i)],
          left, Axis.horizontal);
    }
    return _lying(wall, wallHeight, columns: 1);
  }

  // Wide -------------------------------------------------------------------

  MonitorLayout _wide() {
    final gap = space.wideStripGap;
    final bottom =
        height >= MonitorLayout._lowScreen ? space.wideBottom : space.bottom;
    if (shown.isEmpty) {
      final w = _atMost(260, _share(n, gap));
      final h = _atMost(720, height - space.standTop - bottom);
      if (w < 140 || h < minStandingHeight(w)) {
        return _lying(const [], 0, columns: 2);
      }
      RoomSpot spot(int i) {
        final (x, own) = _place(i, n, gap, centred: space.isFlush ? null : w);
        return RoomSpot(
          room: i,
          form: ChannelForm.strip,
          rect: Rect.fromLTWH(x, space.standTop, own, h),
        );
      }

      return _desk(const [], 0, [for (var i = 0; i < n; i++) spot(i)], height,
          Axis.horizontal);
    }
    var columns = n;
    while (columns > 1 && _share(columns, space.columnGap) < _minSlimWidth) {
      columns--;
    }
    return _wideStanding(gap, bottom) ??
        _wideSlim() ??
        _wideWall() ??
        _pairs(columns);
  }

  /// [limit] keeps a toy in proportion; flush channels take what there is.
  double _atMost(double limit, double v) =>
      space.isFlush ? v : math.min(limit, v);

  /// A column per room: tile, cable, strip.
  MonitorLayout? _wideStanding(double gap, double bottom) {
    final cable = space.stripTileGap;
    final column = _share(n, gap);
    if (column < 140) return null;
    final th = _tileHeight(column);
    final h = _atMost(720, height - space.standTop - th - cable - bottom);
    if (h < minStandingHeight(column)) return null;
    RoomSpot spot(int i) {
      final (x, column) = _place(i, n, gap);
      final w = _atMost(300, column);
      return RoomSpot(
        room: i,
        form: ChannelForm.strip,
        rect: Rect.fromLTWH(
            x + (column - w) / 2, space.standTop + th + cable, w, h),
        picture: _tile(i, x, space.standTop, column, th),
      );
    }

    return _desk(const [], 0, [for (var i = 0; i < n; i++) spot(i)], height,
        Axis.horizontal);
  }

  /// A column per room: tile, slim row.
  MonitorLayout? _wideSlim() {
    final column = _share(n, space.columnGap);
    if (column < _minSlimWidth) return null;
    final full = _tileHeight(column);
    final around = space.tileTop + kSlimChannelHeight + 2 * space.pairGap;
    final h = math.min(full, (height - around).floorToDouble());
    if (h < 90) return null;
    final top = space.tileTop + h + space.pairGap;
    final row = space.isFlush ? height - top : kSlimChannelHeight;
    RoomSpot spot(int i) {
      final (x, column) = _place(i, n, space.columnGap);
      final tw = h >= full ? column : _tileWidth(h);
      final w = _atMost(math.max(tw, 480), column);
      return RoomSpot(
        room: i,
        form: ChannelForm.slim,
        rect: Rect.fromLTWH(x + (column - w) / 2, top, w, row),
        picture: _tile(i, x + (column - tw) / 2, space.tileTop, tw, h),
      );
    }

    return _desk(const [], 0, [for (var i = 0; i < n; i++) spot(i)], top + row,
        Axis.horizontal);
  }

  /// More rooms than columns: the pictures stay on screen, over two columns of
  /// slim rows that scroll.
  MonitorLayout? _wideWall() {
    final wall = _fixedWall();
    return wall == null ? null : _lying(wall.tiles, wall.height, columns: 2);
  }

  // Shared -----------------------------------------------------------------

  /// The pictures as large as they get above at least one slim row. Up to
  /// [kAlwaysInSight] of them must be seen at a glance, however small that
  /// makes them; more than that rather scroll than get lower than
  /// [kMinTileHeight].
  ({List<PictureSpot> tiles, double height})? _fixedWall() {
    final few = shown.length <= kAlwaysInSight;
    final left = height - space.tileTop - _slimDesk(1);
    ({List<PictureSpot> tiles, double height})? best;
    var bestTile = few ? _leastTile : kMinTileHeight - 1;
    for (var columns = 1; columns <= shown.length; columns++) {
      final lines = (shown.length / columns).ceil();
      final h = ((left - (lines - 1) * space.tileGap) / lines).floorToDouble();
      if (h <= bestTile) continue;
      // A hole at the end offers another room.
      final holes = columns * lines - shown.length;
      final grid = _grid([...shown, ..._offers(holes)], columns,
          maxTileHeight: h);
      final tile = grid.tiles.first.rect.height;
      if (tile <= bestTile) continue;
      best = grid;
      bestTile = tile;
    }
    return best;
  }

  /// Each picture above its own slim row, in lines of [columns], and all of it
  /// scrolls. In a single column a room whose picture is off is only its row.
  MonitorLayout _pairs(int columns) {
    final gap = columns == 1 ? 0.0 : space.columnGap;
    final column = _share(columns, gap);
    // A picture and its row are on screen together.
    final fits = height -
        space.lieTop -
        space.pairGap -
        kSlimChannelHeight -
        space.bottom;
    final full = _tileHeight(column);
    final h = math.min(
        full, math.max(math.min(full, kMinTileHeight), fits.floorToDouble()));
    final rooms = <RoomSpot>[];
    var top = space.lieTop;
    for (var line = 0; line * columns < n; line++) {
      final from = line * columns, to = math.min(n, from + columns);
      final bare = columns == 1 && !shown.contains(from);
      final row = bare ? top : top + h + space.pairGap;
      for (var i = from; i < to; i++) {
        // A last line that is not full gives its rooms the whole width only
        // when nothing may stay empty.
        final (x, own) = _place(
            i - from, space.isFlush ? to - from : columns, gap);
        final tw = h >= full ? own : math.min(own, _tileWidth(h));
        rooms.add(RoomSpot(
          room: i,
          form: ChannelForm.slim,
          rect: Rect.fromLTWH(x, row, own, kSlimChannelHeight),
          picture:
              bare ? null : _tile(i, x + (own - tw) / 2, top, tw, h),
        ));
      }
      top = row + kSlimChannelHeight + space.rowGap;
    }
    return _desk(const [], 0, rooms, top - space.rowGap + space.bottom,
        Axis.vertical);
  }

  /// Channels lying down, all of them high where that fits without scrolling
  /// and slim otherwise.
  MonitorLayout _lying(
    List<PictureSpot> wall,
    double wallHeight, {
    required int columns,
  }) {
    final cols = math.min(columns, n);
    final w =
        columns == 1 ? inner : _atMost(560, _share(cols, space.columnGap));
    final lines = (n / cols).ceil();
    final left = height - (wallHeight > 0 ? space.tileTop + wallHeight : 0);
    final tall = left >=
        space.lieTop +
            lines * kRowChannelHeight +
            (lines - 1) * space.rowGap +
            space.bottom;
    final gap = tall ? space.rowGap : space.lieGap;
    var h = tall ? kRowChannelHeight : kSlimChannelHeight;
    if (space.isFlush) {
      h = math.max(h, (left / lines).floorToDouble());
    }
    RoomSpot spot(int i) {
      final (x, own) = _place(i % cols, cols, space.columnGap,
          centred: space.isFlush ? null : w);
      return RoomSpot(
        room: i,
        form: h >= kRowChannelHeight ? ChannelForm.row : ChannelForm.slim,
        rect: Rect.fromLTWH(
            x, space.lieTop + (i ~/ cols) * (h + gap), own, h),
      );
    }

    return _desk(
      wall,
      wallHeight,
      [for (var i = 0; i < n; i++) spot(i)],
      space.lieTop + lines * h + (lines - 1) * gap + space.bottom,
      Axis.vertical,
    );
  }

  PictureSpot _tile(int room, double x, double y, double w, double h) =>
      PictureSpot(
        room: room,
        kind: _kindOf(room),
        rect: Rect.fromLTWH(x, y, w, h),
      );

  /// Tiles for [rooms] in lines of [columns], as wide as fits.
  ({List<PictureSpot> tiles, double height}) _grid(
    List<int> rooms,
    int columns, {
    double? top,
    double maxTileHeight = double.infinity,
  }) {
    final from = top ?? space.tileTop;
    var w = math.max(0.0, _share(columns, space.tileGap));
    var h = _tileHeight(w);
    final fits = h <= maxTileHeight;
    if (!fits) {
      h = maxTileHeight;
      w = _tileWidth(h);
    }
    PictureSpot tile(int i) {
      final (x, own) = _place(i % columns, columns, space.tileGap,
          centred: space.isFlush && fits ? null : w);
      return _tile(
          rooms[i], x, from + (i ~/ columns) * (h + space.tileGap), own, h);
    }

    final lines = (rooms.length / columns).ceil();
    return (
      tiles: [for (var i = 0; i < rooms.length; i++) tile(i)],
      height: lines * h + (lines - 1) * space.tileGap,
    );
  }

  /// Rooms for [count] holes in the wall: first those with a camera.
  List<int> _offers(int count) {
    final others = [
      for (var i = 0; i < n; i++)
        if (!shown.contains(i)) i,
    ];
    return [
      ...others.where((i) => hasCamera[i]),
      ...others.where((i) => !hasCamera[i]),
    ].take(count).toList();
  }
}
