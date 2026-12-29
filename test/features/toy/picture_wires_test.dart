import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/toy/models/monitor_layout.dart';
import 'package:rtsp_mixer/features/toy/widgets/picture_wires.dart';

void main() {
  (MonitorLayout, List<PictureWire>) wires(Size size, int rooms, Set<int> on,
      {Set<int> loose = const {}}) {
    final layout = MonitorLayout.compute(
        size: size, hasCamera: List.filled(rooms, true), pictures: on);
    return (
      layout,
      pictureWires(layout,
          pictures: on, wired: (room) => !loose.contains(room)),
    );
  }

  test('a cable leads from a room to its own picture and past all others', () {
    for (final size in const [
      Size(390, 672), Size(320, 460), Size(718, 300), Size(844, 337), //
      Size(1188, 694), Size(640, 700),
    ]) {
      for (var n = 1; n <= 6; n++) {
        for (var mask = 1; mask < 1 << n; mask++) {
          final on = {for (var i = 0; i < n; i++) if (mask >> i & 1 == 1) i};
          final (layout, found) = wires(size, n, on);
          final why = '$size, pictures $on of $n';
          expect(found.map((w) => w.room).toSet(), hasLength(found.length));
          final desk = layout.desk.topLeft;
          final channels = {
            for (final r in layout.rooms) r.room: r.rect.shift(desk),
          };
          final tiles = {
            for (final t in layout.wall) t.room: t.rect,
            for (final r in layout.rooms)
              if (r.picture case final p?) p.room: p.rect.shift(desk),
          };
          for (final wire in found) {
            expect(on, contains(wire.room), reason: why);
            final own = tiles[wire.room]!, end = wire.points.last;
            expect(own.inflate(0.5).contains(end), isTrue, reason: why);
            expect(channels[wire.room]!.inflate(0.5).contains(wire.points.first),
                isTrue,
                reason: why);
            for (var i = 1; i < wire.points.length; i++) {
              final leg = Rect.fromPoints(wire.points[i - 1], wire.points[i])
                  .inflate(2);
              for (final e in [...channels.entries, ...tiles.entries]) {
                if (e.key == wire.room) continue;
                expect(leg.overlaps(e.value), isFalse,
                    reason: '$why: ${wire.room} runs over ${e.key}');
              }
            }
          }
        }
      }
    }
  });

  test('one picture is always wired, several only right above their rooms', () {
    const phone = Size(390, 672), side = Size(718, 300);
    expect(wires(phone, 3, {1}).$2.single.room, 1);
    expect(wires(phone, 4, {2}).$2.single.room, 2);
    expect(wires(side, 4, {3}).$2.single.room, 3);
    expect(wires(phone, 2, {0, 1}).$2, hasLength(2));
    expect(wires(side, 3, {0, 1, 2}).$2, hasLength(3));
    expect(wires(side, 4, {0, 1, 2, 3}).$2, isEmpty);
    expect(wires(phone, 4, {0, 1, 2, 3}).$2, isEmpty);
  });

  test('a room that is gone is not wired', () {
    expect(wires(const Size(390, 672), 3, {1}, loose: {1}).$2, isEmpty);
    expect(wires(const Size(390, 672), 3, {1}, loose: {0}).$2, hasLength(1));
  });
}
