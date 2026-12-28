import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'channel_contract.dart';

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

/// Below this a standing channel has no fader left worth having.
const kMinStandingHeight = 330.0;

@immutable
class PictureSpot {
  final int room;
  final TileKind kind;
  final Rect rect;

  const PictureSpot(
      {required this.room, required this.kind, required this.rect});

  bool get isBig => rect.width > kBigTileWidth;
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

/// Where everything below the header of the live monitor goes: a wall of
/// pictures that stays put, and under it the desk with one channel per room,
/// the only part that may scroll.
///
/// Pictures get the largest size at which the channels still fit. On a short
/// screen they shrink first, then the channels lie down, then the desk
/// scrolls.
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

  bool get scrolls => deskHeight > desk.height + 0.01;

  /// Each room has its own tile directly above it.
  bool get isPaired => rooms.any((r) => r.picture != null);

  /// [size] is the space below the header. [pictures] holds the places of the
  /// rooms whose picture is on.
  static MonitorLayout compute({
    required Size size,
    required List<bool> hasCamera,
    required Set<int> pictures,
  }) =>
      _Planner(size, hasCamera, pictures).plan();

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
  _Planner(Size size, this.hasCamera, Set<int> pictures)
      : width = size.width.isFinite ? math.max(0, size.width) : 0,
        height = size.height.isFinite ? math.max(0, size.height) : 0,
        shown = [
          for (var i = 0; i < hasCamera.length; i++)
            if (hasCamera[i] && pictures.contains(i)) i,
        ];

  final double width;
  final double height;
  final List<bool> hasCamera;

  /// Rooms whose picture is shown, in order.
  final List<int> shown;

  int get n => hasCamera.length;
  late final double pad = MonitorLayout.sidePadding(Size(width, height));
  late final double inner = math.max(0, width - 2 * pad);

  // Around lying channels, around standing ones (their cable needs 14 to reach
  // the header), between tiles, and between a tile and its own channel.
  static const _lieTop = 6.0, _lieGap = 6.0, _rowGap = 8.0;
  static const _standTop = 14.0, _bottom = 8.0;
  static const _tileTop = 4.0, _tileGap = 6.0;
  static const _pairGap = 4.0;

  /// Between lying channels side by side: the right one's cable goes there.
  static const _cableGap = 22.0;

  static const _minSlimWidth = 250.0;
  static const _minStripWidth = 100.0;
  static const _minTileHeight = 36.0;

  static double _tileHeight(double w) => (w * 9 / 16).roundToDouble();
  static double _tileWidth(double h) => (h * 16 / 9).floorToDouble();

  /// Height of [count] slim rows with the space around them.
  static double _slimDesk(int count) => count <= 0
      ? 0
      : _lieTop +
          count * kSlimChannelHeight +
          (count - 1) * _lieGap +
          _bottom;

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
    final top = wallHeight > 0 ? _tileTop + wallHeight : 0.0;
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
    final wanted = height - _tileTop - math.min(_slimDesk(n), _slimDesk(3));
    if (shown.length == 1) {
      var h = math.min(_tileHeight(inner), wanted.floorToDouble());
      final w = h >= _tileHeight(inner) ? inner : _tileWidth(h);
      if (w > kBigTileWidth) {
        return _phoneDesk([_tile(shown.first, (width - w) / 2, _tileTop, w, h)],
            h);
      }
    }
    if (n == 3 && shown.length == 3) {
      final big = _tileHeight(inner);
      final small = _grid(shown.sublist(1), 2, top: _tileTop + big + _tileGap);
      final h = big + _tileGap + small.height;
      if (h <= wanted) {
        return _phoneDesk(
            [_tile(shown.first, pad, _tileTop, inner, big), ...small.tiles], h);
      }
    }

    // Lines of small pictures. A hole at the end offers another room.
    for (final columns in const [2, 3]) {
      final lines = (shown.length / columns).ceil();
      final rooms = [...shown, ..._offers(columns * lines - shown.length)];
      final grid = _grid(rooms, columns);
      final left = height - _tileTop - grid.height;
      // A row and a half still tells that there is more below.
      if (left >= math.min(_slimDesk(n), 168)) {
        return _phoneDesk(grid.tiles, grid.height);
      }
      if (columns < 3) continue;
      final h = ((height - _tileTop - _slimDesk(1) - (lines - 1) * _tileGap) /
              lines)
          .floorToDouble();
      if (h < _minTileHeight) continue;
      final low = _grid(rooms, columns, maxTileHeight: h);
      return _phoneDesk(low.tiles, low.height);
    }
    return _phoneDesk(const [], 0);
  }

  /// Two rooms, two pictures: each picture directly above its own slim row.
  MonitorLayout? _phonePairs() {
    const around = _lieTop + _rowGap + _bottom;
    const row = _pairGap + kSlimChannelHeight;
    final full = _tileHeight(inner);
    final h = math.min(full, ((height - around) / 2 - row).floorToDouble());
    if (h <= 0) return null;
    final w = h >= full ? inner : _tileWidth(h);
    if (w <= kBigTileWidth) return null;
    final rooms = <RoomSpot>[];
    var y = _lieTop;
    for (var i = 0; i < 2; i++) {
      rooms.add(RoomSpot(
        room: i,
        form: ChannelForm.slim,
        rect: Rect.fromLTWH(pad, y + h + _pairGap, inner, kSlimChannelHeight),
        picture: _tile(i, (width - w) / 2, y, w, h),
      ));
      y += h + row + _rowGap;
    }
    return _desk(const [], 0, rooms, y - _rowGap + _bottom, Axis.vertical);
  }

  MonitorLayout _phoneDesk(List<PictureSpot> wall, double wallHeight) {
    final left = height - (wallHeight > 0 ? _tileTop + wallHeight : 0);
    final standing = left - _standTop - _bottom;
    const gap = 10.0;
    final w = ((inner - gap * (n - 1)) / n).floorToDouble();
    final stands = standing >= kMinStandingHeight &&
        (n == 1 ||
            (n <= 3 &&
                w >= _minStripWidth &&
                (wallHeight == 0 || left >= 400)));
    if (stands) {
      return _desk(
        wall,
        wallHeight,
        [
          for (var i = 0; i < n; i++)
            RoomSpot(
              room: i,
              form: n == 1 ? ChannelForm.radio : ChannelForm.strip,
              rect: Rect.fromLTWH(pad + i * (w + gap), _standTop, w, standing),
            ),
        ],
        left,
        Axis.horizontal,
      );
    }
    const fourRows =
        _lieTop + 4 * kRowChannelHeight + 3 * _rowGap + _bottom;
    final tall = n == 4 && wallHeight == 0 && left >= fourRows;
    return _lying(wall, wallHeight, columns: 1, tall: tall);
  }

  // Wide -------------------------------------------------------------------

  MonitorLayout _wide() {
    const gap = 14.0;
    final bottom = height >= MonitorLayout._lowScreen ? 20.0 : _bottom;
    if (shown.isEmpty) {
      final w = math.min(
          260.0, ((inner - gap * (n - 1)) / n).floorToDouble());
      final h = math.min(720.0, height - _standTop - bottom);
      if (w < 140 || h < kMinStandingHeight) {
        return _lying(const [], 0, columns: 2);
      }
      final left = (width - n * w - (n - 1) * gap) / 2;
      return _desk(
        const [],
        0,
        [
          for (var i = 0; i < n; i++)
            RoomSpot(
              room: i,
              form: ChannelForm.strip,
              rect: Rect.fromLTWH(left + i * (w + gap), _standTop, w, h),
            ),
        ],
        height,
        Axis.horizontal,
      );
    }
    return _wideStanding(gap, bottom) ??
        _wideSlim() ??
        _wideWall() ??
        _lying(const [], 0, columns: 2);
  }

  /// A column per room: tile, cable, strip.
  MonitorLayout? _wideStanding(double gap, double bottom) {
    const cable = 12.0;
    final column = ((inner - gap * (n - 1)) / n).floorToDouble();
    if (column < 140) return null;
    final th = _tileHeight(column);
    final h =
        math.min(720.0, height - _standTop - th - cable - bottom);
    if (h < kMinStandingHeight) return null;
    final w = math.min(column, 300.0);
    return _desk(
      const [],
      0,
      [
        for (var i = 0; i < n; i++)
          RoomSpot(
            room: i,
            form: ChannelForm.strip,
            rect: Rect.fromLTWH(
              pad + i * (column + gap) + (column - w) / 2,
              _standTop + th + cable,
              w,
              h,
            ),
            picture:
                _tile(i, pad + i * (column + gap), _standTop, column, th),
          ),
      ],
      height,
      Axis.horizontal,
    );
  }

  /// A column per room: tile, slim row.
  MonitorLayout? _wideSlim() {
    final column = ((inner - _cableGap * (n - 1)) / n).floorToDouble();
    if (column < _minSlimWidth) return null;
    final full = _tileHeight(column);
    final h = math.min(
        full,
        (height - _tileTop - _pairGap - kSlimChannelHeight - _pairGap)
            .floorToDouble());
    if (h < 90) return null;
    final tw = h >= full ? column : _tileWidth(h);
    final w = math.min(column, math.max(tw, 480.0));
    double center(int i, double own) =>
        pad + i * (column + _cableGap) + (column - own) / 2;
    return _desk(
      const [],
      0,
      [
        for (var i = 0; i < n; i++)
          RoomSpot(
            room: i,
            form: ChannelForm.slim,
            rect: Rect.fromLTWH(center(i, w), _tileTop + h + _pairGap, w,
                kSlimChannelHeight),
            picture: _tile(i, center(i, tw), _tileTop, tw, h),
          ),
      ],
      _tileTop + h + _pairGap + kSlimChannelHeight,
      Axis.horizontal,
    );
  }

  /// More rooms than columns: a tile per room over two columns of slim rows.
  MonitorLayout? _wideWall() {
    final wanted = math.min(_slimDesk((n / 2).ceil()), _slimDesk(2));
    final rooms = [for (var i = 0; i < n; i++) i];
    ({List<PictureSpot> tiles, double height})? best;
    var bestTile = 0.0;
    for (var columns = 1; columns <= n; columns++) {
      final lines = (n / columns).ceil();
      final h = ((height - _tileTop - wanted - (lines - 1) * _tileGap) / lines)
          .floorToDouble();
      if (h < _minTileHeight) continue;
      final grid = _grid(rooms, columns, maxTileHeight: h);
      final tile = grid.tiles.first.rect.height;
      if (tile <= bestTile) continue;
      best = grid;
      bestTile = tile;
    }
    if (best == null) return null;
    return _lying(best.tiles, best.height, columns: 2);
  }

  // Shared -----------------------------------------------------------------

  MonitorLayout _lying(
    List<PictureSpot> wall,
    double wallHeight, {
    required int columns,
    bool tall = false,
  }) {
    final cols = math.min(columns, n);
    final w = columns == 1
        ? inner
        : math.min(
            560.0, ((inner - _cableGap * (cols - 1)) / cols).floorToDouble());
    final left = (width - cols * w - (cols - 1) * _cableGap) / 2;
    final h = tall ? kRowChannelHeight : kSlimChannelHeight;
    final gap = tall ? _rowGap : _lieGap;
    final lines = (n / cols).ceil();
    return _desk(
      wall,
      wallHeight,
      [
        for (var i = 0; i < n; i++)
          RoomSpot(
            room: i,
            form: tall ? ChannelForm.row : ChannelForm.slim,
            rect: Rect.fromLTWH(
              left + (i % cols) * (w + _cableGap),
              _lieTop + (i ~/ cols) * (h + gap),
              w,
              h,
            ),
          ),
      ],
      _lieTop + lines * h + (lines - 1) * gap + _bottom,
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
    double top = _tileTop,
    double maxTileHeight = double.infinity,
  }) {
    var w = math.max(
        0.0, ((inner - (columns - 1) * _tileGap) / columns).floorToDouble());
    var h = _tileHeight(w);
    if (h > maxTileHeight) {
      h = maxTileHeight;
      w = _tileWidth(h);
    }
    final left = (width - columns * w - (columns - 1) * _tileGap) / 2;
    final lines = (rooms.length / columns).ceil();
    return (
      tiles: [
        for (var i = 0; i < rooms.length; i++)
          _tile(
            rooms[i],
            left + (i % columns) * (w + _tileGap),
            top + (i ~/ columns) * (h + _tileGap),
            w,
            h,
          ),
      ],
      height: lines * h + (lines - 1) * _tileGap,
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
