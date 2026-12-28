import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/monitor_layout.dart';

/// What the canvas phone (390x844) leaves below its header and above its tabs.
const _phone = Size(390, 668);

/// A 844x390 phone held sideways, below the low header.
const _sideways = Size(844, 337);

MonitorLayout _layout(
  Size size,
  int rooms, {
  Set<int> pictures = const {},
  Set<int> noCamera = const {},
}) =>
    MonitorLayout.compute(
      size: size,
      hasCamera: [for (var i = 0; i < rooms; i++) !noCamera.contains(i)],
      pictures: pictures,
    );

Set<int> _first(int n) => {for (var i = 0; i < n; i++) i};

List<ChannelForm> _forms(MonitorLayout l) => [for (final r in l.rooms) r.form];

void main() {
  group('phone without pictures', () {
    test('one room is a radio', () {
      final l = _layout(_phone, 1);
      expect(_forms(l), [ChannelForm.radio]);
      expect(l.rooms.single.rect, const Rect.fromLTWH(12, 14, 366, 646));
      expect(l.wall, isEmpty);
      expect(l.wallHeight, 0);
      expect(l.scrolls, isFalse);
    });

    test('two and three rooms are strips side by side', () {
      final two = _layout(_phone, 2);
      expect(_forms(two), everyElement(ChannelForm.strip));
      expect(two.direction, Axis.horizontal);
      expect(two.rooms[0].rect, const Rect.fromLTWH(12, 14, 178, 646));
      expect(two.rooms[1].rect, const Rect.fromLTWH(200, 14, 178, 646));

      final three = _layout(_phone, 3);
      expect(_forms(three), everyElement(ChannelForm.strip));
      expect(three.rooms[0].rect.width, 115);
      expect(three.rooms[2].rect.right, lessThanOrEqualTo(378));
      expect(three.scrolls, isFalse);
    });

    test('four rooms are rows of 156', () {
      final l = _layout(_phone, 4);
      expect(_forms(l), everyElement(ChannelForm.row));
      expect(l.direction, Axis.vertical);
      expect(l.rooms.map((r) => r.rect.height), everyElement(156));
      expect(l.rooms[1].rect.top - l.rooms[0].rect.bottom, 8);
      expect(l.scrolls, isFalse);
    });

    test('five and six slim rows fit, seven scroll', () {
      for (final n in [5, 6]) {
        final l = _layout(_phone, n);
        expect(_forms(l), everyElement(ChannelForm.slim));
        expect(l.rooms.map((r) => r.rect.height), everyElement(104));
        expect(l.scrolls, isFalse, reason: '$n rooms');
      }
      expect(_layout(_phone, 7).scrolls, isTrue);
    });
  });

  group('phone with pictures', () {
    test('one picture is full width above the desk', () {
      for (final n in [1, 2, 3, 5]) {
        final l = _layout(_phone, n, pictures: {0});
        expect(l.wallHeight, 206, reason: '$n rooms');
        expect(l.wall.single.rect, const Rect.fromLTWH(12, 4, 366, 206));
        expect(l.wall.single.kind, TileKind.picture);
        expect(l.wall.single.isBig, isTrue);
      }
      expect(_forms(_layout(_phone, 1, pictures: {0})), [ChannelForm.radio]);
      expect(_forms(_layout(_phone, 2, pictures: {0})),
          everyElement(ChannelForm.strip));
      expect(_layout(_phone, 2, pictures: {0}).rooms.first.rect.height, 436);
      expect(_forms(_layout(_phone, 5, pictures: {0})),
          everyElement(ChannelForm.slim));
      expect(_forms(_layout(_phone, 4, pictures: {0})),
          everyElement(ChannelForm.slim));
    });

    test('strips need 400 dp under a picture', () {
      expect(_forms(_layout(const Size(390, 610), 2, pictures: {0})),
          everyElement(ChannelForm.strip));
      expect(_forms(_layout(const Size(390, 609), 2, pictures: {0})),
          everyElement(ChannelForm.row));
    });

    test('two pictures of two rooms each stand on their own slim row', () {
      final l = _layout(_phone, 2, pictures: {0, 1});
      expect(l.wall, isEmpty);
      expect(l.isPaired, isTrue);
      expect(_forms(l), everyElement(ChannelForm.slim));
      for (final r in l.rooms) {
        final tile = r.picture!;
        expect(tile.room, r.room);
        expect(tile.rect.size, const Size(366, 206));
        expect(r.rect.top - tile.rect.bottom, 4);
        // Picture and row together, as on the canvas.
        expect(r.rect.bottom - tile.rect.top, 314);
      }
      expect(l.scrolls, isFalse);
    });

    test('two pictures of three rooms are one low line', () {
      final l = _layout(_phone, 3, pictures: {0, 2});
      expect(l.wallHeight, 101);
      expect(l.wall.map((t) => t.room), [0, 2]);
      expect(l.wall.map((t) => t.rect.size), everyElement(const Size(180, 101)));
      expect(_forms(l), everyElement(ChannelForm.strip));
    });

    test('three pictures of three rooms are one large and two small', () {
      final l = _layout(_phone, 3, pictures: {0, 1, 2});
      expect(l.wallHeight, 313);
      expect(l.wall.map((t) => t.rect.size), [
        const Size(366, 206),
        const Size(180, 101),
        const Size(180, 101),
      ]);
      expect(_forms(l), everyElement(ChannelForm.slim));
      expect(l.scrolls, isFalse);
    });

    test('four and six pictures are two columns', () {
      final four = _layout(_phone, 4, pictures: _first(4));
      expect(four.wallHeight, 208);
      expect(four.wall, hasLength(4));
      expect(four.scrolls, isFalse);

      final six = _layout(_phone, 6, pictures: _first(6));
      expect(six.wallHeight, 315);
      expect(six.scrolls, isTrue);
    });

    test('an odd number offers a room that has no picture yet', () {
      final l = _layout(_phone, 4, pictures: {0, 1, 3});
      expect(l.wallHeight, 208);
      expect(l.wall.last.room, 2);
      expect(l.wall.last.kind, TileKind.offer);

      final phone = _layout(_phone, 4, pictures: {0, 1, 2}, noCamera: {3});
      expect(phone.wall.last.room, 3);
      expect(phone.wall.last.kind, TileKind.soundOnly);
    });

    test('a room without a camera never gets a picture', () {
      final l = _layout(_phone, 2, pictures: {0, 1}, noCamera: {1});
      expect(l.isPaired, isFalse);
      expect(l.wall.map((t) => t.room), [0]);
    });

    test('unknown rooms are ignored', () {
      final l = _layout(_phone, 1, pictures: {-1, 4});
      expect(l.wall, isEmpty);
      expect(_layout(_phone, 0, pictures: {0}).rooms, isEmpty);
    });
  });

  group('short phones', () {
    test('a radio or strips below 330 dp lie down', () {
      expect(_forms(_layout(const Size(390, 352), 1)), [ChannelForm.radio]);
      expect(_forms(_layout(const Size(390, 351), 1)), [ChannelForm.row]);
      expect(_forms(_layout(const Size(390, 352), 3)),
          everyElement(ChannelForm.strip));
      expect(_forms(_layout(const Size(390, 351), 3)),
          everyElement(ChannelForm.slim));
    });

    test('pictures shrink before the desk has to scroll', () {
      // 320x480 with the header and the tabs taken off.
      const size = Size(320, 348);
      final one = _layout(size, 2, pictures: {0});
      expect(one.scrolls, isFalse);
      expect(one.wall.first.rect.height, lessThan(166));

      final two = _layout(size, 2, pictures: {0, 1});
      expect(two.scrolls, isFalse);
      expect(two.wall, hasLength(2));
    });

    test('four rows that do not fit become slim, then scroll', () {
      expect(_forms(_layout(const Size(390, 600), 4)),
          everyElement(ChannelForm.slim));
      expect(_layout(const Size(390, 600), 4).scrolls, isFalse);
      expect(_layout(const Size(320, 348), 4).scrolls, isTrue);
    });
  });

  group('wide', () {
    test('strips side by side, 140 to 260 wide, at most 720 high', () {
      final l = _layout(const Size(1188, 1000), 3);
      expect(_forms(l), everyElement(ChannelForm.strip));
      expect(l.rooms.map((r) => r.rect.width), everyElement(260));
      expect(l.rooms.map((r) => r.rect.height), everyElement(720));

      final seven = _layout(const Size(1188, 700), 7);
      expect(_forms(seven), everyElement(ChannelForm.strip));
      expect(seven.rooms.first.rect.width, greaterThanOrEqualTo(140));
    });

    test('two columns when strips do not fit, as high as there is room', () {
      for (final (l, form) in [
        (_layout(_sideways, 4), ChannelForm.row),
        (_layout(_sideways, 5), ChannelForm.slim),
        (_layout(const Size(640, 700), 6), ChannelForm.row),
        (_layout(const Size(640, 700), 9), ChannelForm.slim),
      ]) {
        expect(_forms(l), everyElement(form));
        expect(l.rooms[0].rect.top, l.rooms[1].rect.top);
        expect(l.rooms[2].rect.top, greaterThan(l.rooms[0].rect.top));
        expect(l.rooms[1].rect.left - l.rooms[0].rect.right,
            greaterThanOrEqualTo(22));
      }
    });

    test('two rooms on a phone held sideways are not squeezed', () {
      final l = _layout(const Size(718, 300), 2);
      expect(_forms(l), everyElement(ChannelForm.row));
      expect(l.rooms[1].rect.top, l.rooms[0].rect.top);
      expect(l.scrolls, isFalse);
    });

    test('every room has its picture above a strip', () {
      final l = _layout(const Size(1188, 694), 4,
          pictures: {0, 1}, noCamera: {3});
      expect(l.isPaired, isTrue);
      expect(_forms(l), everyElement(ChannelForm.strip));
      expect(l.rooms.map((r) => r.picture!.kind), [
        TileKind.picture,
        TileKind.picture,
        TileKind.offer,
        TileKind.soundOnly,
      ]);
      expect(l.rooms.map((r) => r.rect.height),
          everyElement(greaterThanOrEqualTo(330)));
      expect(l.scrolls, isFalse);
    });

    test('a phone held sideways: two pictures side by side over slim rows', () {
      final l = _layout(_sideways, 2, pictures: {0, 1});
      expect(l.isPaired, isTrue);
      expect(_forms(l), everyElement(ChannelForm.slim));
      final a = l.rooms[0], b = l.rooms[1];
      expect(a.picture!.rect.top, b.picture!.rect.top);
      expect(a.rect.top, greaterThan(a.picture!.rect.bottom));
      expect(b.rect.left, greaterThan(a.rect.right));
      expect(a.picture!.rect.width, greaterThan(360));
      expect(l.scrolls, isFalse);
    });

    test('a small phone held sideways next to the tab rail does the same', () {
      final l = _layout(const Size(560, 283), 2, pictures: {0, 1});
      expect(l.isPaired, isTrue);
      expect(l.rooms[1].rect.top, l.rooms[0].rect.top);
      expect(l.scrolls, isFalse);
    });

    test('three pictures on a phone held sideways can be recognised', () {
      // As on a real one: 833 wide, less the tab rail.
      final l = _layout(const Size(718, 300), 3, pictures: {0, 1, 2});
      expect(l.isPaired, isTrue);
      expect(l.scrolls, isFalse);
      for (final r in l.rooms) {
        expect(r.picture!.rect.height, greaterThanOrEqualTo(118));
        expect(r.picture!.rect.center.dx, r.rect.center.dx);
      }
    });

    test('up to four pictures are on screen together, more are never tiny', () {
      for (final size in const [
        Size(718, 300), Size(844, 337), Size(560, 283), //
        Size(390, 672), Size(390, 500), Size(320, 460), Size(1188, 694),
      ]) {
        for (var n = 1; n <= 7; n++) {
          for (var on = 1; on <= n; on++) {
            final l = _layout(size, n, pictures: _first(on));
            final why = '$size, $on of $n rooms';
            final tiles = [
              for (final t in [...l.wall, for (final r in l.rooms) ?r.picture])
                if (t.kind == TileKind.picture) t,
            ];
            expect(tiles, hasLength(on), reason: why);
            for (final t in tiles) {
              expect(t.rect.height, greaterThanOrEqualTo(on <= 4 ? 60 : 80),
                  reason: why);
              if (on > 4 || l.wall.contains(t)) continue;
              expect(t.rect.bottom + l.desk.top, lessThanOrEqualTo(size.height),
                  reason: why);
            }
          }
        }
      }
    });

    test('more rooms than columns: only the pictures, over two columns', () {
      final l = _layout(_sideways, 5, pictures: {0, 1});
      expect(l.wall, hasLength(2));
      expect(l.wall.map((t) => t.rect.top).toSet(), hasLength(1));
      expect(l.rooms[0].rect.top, l.rooms[1].rect.top);
    });
  });

  test('from 320x360 to 1280x800 nothing overlaps or leaves the screen', () {
    var checked = 0;
    for (var w = 320.0; w <= 1280; w += 40) {
      for (var h = 360.0; h <= 800; h += 20) {
        for (var n = 0; n <= 7; n++) {
          for (var p = 0; p <= n; p++) {
            for (final noCamera in [<int>{}, if (p < n) {n - 1}]) {
              _check(Size(w, h), n, _first(p), noCamera);
              checked++;
            }
          }
        }
      }
    }
    expect(checked, greaterThan(10000));
  });

  test('sizes that leave no room at all do not throw', () {
    for (final size in const [
      Size.zero,
      Size(320, 0),
      Size(0, 400),
      Size(320, 90),
      Size(700, 60),
      Size(double.infinity, 400),
      Size(400, double.infinity),
      Size(double.nan, 400),
    ]) {
      for (var n = 0; n <= 4; n++) {
        final l = _layout(size, n, pictures: _first(n));
        expect(l.rooms, hasLength(n), reason: '$size, $n');
        for (final r in l.rooms) {
          expect(r.rect.isFinite, isTrue);
          expect(r.rect.width, greaterThanOrEqualTo(0));
          expect(r.rect.height, greaterThanOrEqualTo(0));
        }
      }
    }
  });
}

void _check(Size size, int n, Set<int> pictures, Set<int> noCamera) {
  final l = _layout(size, n, pictures: pictures, noCamera: noCamera);
  final why = '$size, $n rooms, pictures $pictures, no camera $noCamera';

  void inside(Rect r, String what) {
    if (r.left < -0.01 || r.right > size.width + 0.01 || r.top < -0.01) {
      fail('$what sticks out ($r): $why');
    }
  }

  void apart(List<Rect> rects, String what) {
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        final o = rects[i].intersect(rects[j]);
        if (o.width > 0.01 && o.height > 0.01) {
          fail('$what overlap (${rects[i]}, ${rects[j]}): $why');
        }
      }
    }
  }

  // Every room once.
  expect(l.rooms.map((r) => r.room), [for (var i = 0; i < n; i++) i],
      reason: why);

  // The wall stands above the desk, which ends inside the screen.
  for (final t in l.wall) {
    inside(t.rect, 'tile');
    if (t.rect.bottom > l.desk.top + 0.01) fail('tile on the desk: $why');
    if (t.rect.width < 60) fail('tile of ${t.rect.width} dp: $why');
  }
  apart([for (final t in l.wall) t.rect], 'tiles');
  expect(l.desk.bottom, lessThanOrEqualTo(size.height + 0.01), reason: why);
  if (n > 0) {
    // At least one row stays in reach.
    expect(l.desk.height, greaterThanOrEqualTo(math.min(size.height, 110)),
        reason: why);
  }

  // On the desk.
  final content = [
    for (final r in l.rooms) ...[r.rect, if (r.picture != null) r.picture!.rect],
  ];
  for (final r in content) {
    inside(r, 'room');
    if (r.bottom > l.deskHeight + 0.01) fail('below the desk ($r): $why');
  }
  apart(content, 'rooms');
  if (!l.scrolls) {
    expect(l.deskHeight, lessThanOrEqualTo(l.desk.height + 0.01), reason: why);
  }

  // Sizes the channel can work with.
  for (final r in l.rooms) {
    switch (r.form) {
      case ChannelForm.slim:
        expect(r.rect.height, 104, reason: why);
        expect(r.rect.width, greaterThanOrEqualTo(204), reason: why);
      case ChannelForm.row:
        expect(r.rect.height, 156, reason: why);
        expect(r.rect.width, greaterThanOrEqualTo(250), reason: why);
      case ChannelForm.strip:
        expect(r.rect.height, greaterThanOrEqualTo(330), reason: why);
        if (MonitorLayout.isWide(size)) {
          expect(r.rect.width, inInclusiveRange(140, 300), reason: why);
          expect(r.rect.height, lessThanOrEqualTo(720), reason: why);
        }
        expect(r.rect.width, greaterThanOrEqualTo(100), reason: why);
        expect(l.scrolls, isFalse, reason: why);
      case ChannelForm.radio:
        expect(r.rect.height, greaterThanOrEqualTo(330), reason: why);
        expect(l.scrolls, isFalse, reason: why);
    }
  }

  // Every picture that is on is shown exactly once.
  final shown = [
    ...l.wall,
    for (final r in l.rooms)
      if (r.picture != null) r.picture!,
  ];
  expect(
    [for (final t in shown) if (t.kind == TileKind.picture) t.room]..sort(),
    pictures.where((i) => !noCamera.contains(i)).toList()..sort(),
    reason: why,
  );
  expect(shown.map((t) => t.room).toSet(), hasLength(shown.length),
      reason: why);
  for (final t in shown) {
    expect(t.kind == TileKind.soundOnly, noCamera.contains(t.room),
        reason: why);
  }
}
