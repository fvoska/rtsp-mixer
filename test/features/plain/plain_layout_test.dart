import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/monitor_layout.dart';

/// What the canvas phone (390x844) leaves below its header and above its tabs.
const _phone = Size(390, 672);

MonitorLayout _layout(Size size, int rooms, int pictures,
        [Set<int> noCamera = const {}]) =>
    MonitorLayout.compute(
      size: size,
      hasCamera: [for (var i = 0; i < rooms; i++) !noCamera.contains(i)],
      pictures: {for (var i = 0; i < pictures; i++) i},
      spacing: DeskSpacing.flush,
    );

void main() {
  test('strips stand edge to edge and fill the desk', () {
    for (final n in [1, 2, 3]) {
      final rooms = _layout(_phone, n, 0).rooms;
      expect(rooms.first.rect.topLeft, Offset.zero);
      expect(rooms.last.rect.bottomRight, _phone.bottomRight(Offset.zero));
      for (var i = 1; i < n; i++) {
        expect(rooms[i].rect.left, rooms[i - 1].rect.right);
      }
      expect(rooms.first.form, n == 1 ? ChannelForm.radio : ChannelForm.strip);
    }
  });

  test('lying channels share the height, down to 112', () {
    final four = _layout(_phone, 4, 0);
    expect(four.scrolls, isFalse);
    expect([for (final r in four.rooms) r.form],
        everyElement(ChannelForm.row));
    expect([for (final r in four.rooms) r.rect.height], everyElement(168));

    final six = _layout(_phone, 6, 0);
    expect(six.scrolls, isFalse);
    expect([for (final r in six.rooms) r.form],
        everyElement(ChannelForm.slim));
    expect([for (final r in six.rooms) r.rect.height], everyElement(112));

    final seven = _layout(_phone, 7, 0);
    expect(seven.scrolls, isTrue);
    expect([for (final r in seven.rooms) r.rect.height], everyElement(112));
  });

  test('pictures as on the canvas', () {
    final one = _layout(_phone, 2, 1);
    expect(one.wall.single.rect, const Rect.fromLTWH(0, 0, 390, 219));
    expect(one.desk.top, 219);
    expect([for (final r in one.rooms) r.form],
        everyElement(ChannelForm.strip));

    final two = _layout(_phone, 2, 2);
    expect(two.wall, isEmpty);
    expect([for (final r in two.rooms) r.picture!.rect], const [
      Rect.fromLTWH(0, 0, 390, 219),
      Rect.fromLTWH(0, 336, 390, 219),
    ]);
    expect(two.rooms.first.rect, const Rect.fromLTWH(0, 219, 390, 117));
    expect(two.rooms.last.rect.bottom, 672);

    final four = _layout(_phone, 4, 4);
    expect(four.wall.first.rect, const Rect.fromLTWH(0, 0, 195, 110));
    expect(four.wall.last.rect, const Rect.fromLTWH(195, 110, 195, 110));
  });

  test('columns meet on whole pixels in an odd width', () {
    final l = _layout(const Size(411, 672), 4, 4);
    expect([for (final t in l.wall) t.rect.left], [0, 206, 0, 206]);
    expect([for (final t in l.wall) t.rect.right], [206, 411, 206, 411]);
  });

  test('from 320x300 to 1280x800 rooms touch and nothing overlaps', () {
    for (var w = 320.0; w <= 1280; w += 40) {
      for (var h = 300.0; h <= 800; h += 20) {
        for (var n = 1; n <= 7; n++) {
          for (var p = 0; p <= n; p++) {
            _check(_layout(Size(w, h), n, p, {if (p < n) n - 1}), Size(w, h),
                n, p);
          }
        }
      }
    }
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
        for (final r in _layout(size, n, n).rooms) {
          expect(r.rect.isFinite, isTrue, reason: '$size, $n');
          expect(r.rect.size.width, greaterThanOrEqualTo(0));
          expect(r.rect.size.height, greaterThanOrEqualTo(0));
        }
      }
    }
  });
}

void _check(MonitorLayout l, Size size, int n, int p) {
  final why = '$size, $n rooms, $p pictures';
  expect([for (final r in l.rooms) r.room], [for (var i = 0; i < n; i++) i],
      reason: why);

  final desk = [
    for (final r in l.rooms) ...[r.rect, if (r.picture != null) r.picture!.rect],
  ];
  for (final all in [desk, [for (final t in l.wall) t.rect]]) {
    for (var i = 0; i < all.length; i++) {
      final r = all[i];
      if (r.left < -0.01 || r.right > size.width + 0.01 || r.top < -0.01) {
        fail('$r sticks out: $why');
      }
      for (var j = i + 1; j < all.length; j++) {
        final o = r.intersect(all[j]);
        if (o.width > 0.01 && o.height > 0.01) {
          fail('$r and ${all[j]} overlap: $why');
        }
      }
    }
  }
  for (final t in l.wall) {
    if (t.rect.bottom > l.desk.top + 0.01) fail('tile on the desk: $why');
  }

  // No channel is squeezed, and no strip of ground is left beside or below.
  final smallest = l.rooms.map((r) => r.rect.height).reduce((a, b) => a < b ? a : b);
  if (smallest < 112) fail('$smallest dp high: $why');
  for (final r in l.rooms) {
    if (r.rect.width < 100) fail('${r.rect.width} dp wide: $why');
  }
  expect(l.rooms.first.rect.left, 0, reason: why);
  expect(
      l.rooms.map((r) => r.rect.right).reduce((a, b) => a > b ? a : b),
      size.width,
      reason: why);
  if (!l.scrolls) {
    expect(l.deskHeight, closeTo(l.desk.height, l.rooms.length.toDouble()),
        reason: why);
  }
  if (l.desk.height < 112) fail('desk of ${l.desk.height}: $why');

  final shown = [
    ...l.wall,
    for (final r in l.rooms)
      ?r.picture,
  ];
  expect([for (final t in shown) if (t.kind == TileKind.picture) t.room]..sort(),
      [for (var i = 0; i < p; i++) i],
      reason: why);
}
