import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/plain/models/plain_geometry.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';

Iterable<(String, PlainGeometry)> _all() sync* {
  for (final scale in [1.0, 1.3]) {
    for (var h = 330.0; h <= 900; h += 10) {
      for (final w in [100.0, 107.0, 130.0, 149.0, 150.0, 195.0, 260.0, 480.0]) {
        for (final header in [70.0, 100.0, 130.0]) {
          for (final picture in [true, false]) {
            for (final video in [true, false]) {
              yield (
                'standing ${w}x$h header=$header picture=$picture '
                    'scale=$scale video=$video',
                PlainGeometry.of(ChannelForm.strip, Size(w, h),
                    headerHeight: header,
                    pictureOn: picture,
                    textScale: scale,
                    videoKey: video),
              );
            }
          }
        }
      }
    }
    for (var h = 104.0; h <= 334; h += 5) {
      for (final w in [300.0, 336.0, 390.0, 480.0]) {
        for (final video in [true, false]) {
          yield (
            'lying ${w}x$h scale=$scale video=$video',
            PlainGeometry.of(ChannelForm.row, Size(w, h),
                textScale: scale, valueWidth: 40 * scale, videoKey: video),
          );
        }
      }
    }
  }
}

PlainGeometry _strip(double w, double h, {bool picture = false}) =>
    PlainGeometry.of(ChannelForm.strip, Size(w, h), pictureOn: picture);
PlainGeometry _row(double w, double h) =>
    PlainGeometry.of(ChannelForm.row, Size(w, h));

void main() {
  test('nothing overlaps and everything stays inside, at every size', () {
    for (final (why, g) in _all()) {
      final parts = <String, Rect>{
        'header': g.standing
            ? g.header
            // The more key lies on the header.
            : Rect.fromLTRB(0, 0, g.more.left, g.header.bottom),
        'chart': ?g.chart,
        'axis': ?g.axis,
        'fader': g.standing ? g.slot.inflate(1) : g.grip,
        'meter': ?g.meter,
        'mute': g.mute,
        'more': g.more,
        'video': ?g.video,
        'value': ?g.valueBox,
      };
      final names = parts.keys.toList();
      for (var i = 0; i < names.length; i++) {
        final a = parts[names[i]]!;
        expect(a.width >= 0 && a.height >= 0, isTrue, reason: '$why $names');
        expect(
          a.left >= -0.01 &&
              a.top >= -0.01 &&
              a.right <= g.size.width + 0.01 &&
              a.bottom <= g.size.height + 0.01,
          isTrue,
          reason: '$why: ${names[i]} $a leaves the channel',
        );
        for (var j = i + 1; j < names.length; j++) {
          expect(a.deflate(0.01).overlaps(parts[names[j]]!.deflate(0.01)),
              isFalse,
              reason: '$why: ${names[i]} $a and ${names[j]} '
                  '${parts[names[j]]}');
        }
      }
    }
  });

  test('controls stay large enough for a thumb', () {
    for (final (why, g) in _all()) {
      for (final key in [g.mute, g.more, ?g.video]) {
        expect(key.width, greaterThanOrEqualTo(44), reason: why);
        expect(key.height, greaterThanOrEqualTo(44), reason: why);
      }
      if (g.standing) {
        expect(g.slot.height, greaterThanOrEqualTo(90), reason: why);
      } else {
        expect(g.grip.height, greaterThanOrEqualTo(48), reason: why);
        expect(g.slot.width, greaterThanOrEqualTo(90), reason: why);
      }
      for (final items in [2, 3, 4, if (g.standing) 5]) {
        final menu = g.menu(items);
        final rows = (items / menu.columns).ceil();
        expect(menu.rect.height / rows, greaterThanOrEqualTo(44),
            reason: '$why: menu of $items');
        expect(menu.rect.width / menu.columns, greaterThanOrEqualTo(72),
            reason: '$why: menu of $items');
        // Never over the key that closes it, and never half over the name.
        expect(menu.rect.overlaps(g.more), isFalse, reason: why);
        expect(
          menu.rect.top == 0 || menu.rect.top >= g.header.bottom,
          isTrue,
          reason: '$why: menu starts at ${menu.rect.top}',
        );
      }
    }
  });

  test('the key for the picture is left out only where nothing fits', () {
    PlainGeometry strip(double w, double h) => PlainGeometry.of(
        ChannelForm.strip, Size(w, h), videoKey: true);
    expect(strip(107, 400).video, isNotNull);
    expect(strip(107, 399).video, isNull);
    expect(strip(195, 330).video, isNotNull);
    for (final w in [107.0, 130.0, 195.0]) {
      // A room without a camera keeps its fader level with its neighbours.
      expect(strip(w, 600).slot, _strip(w, 600).slot);
    }
  });

  test('a short channel shrinks its chart, then drops it', () {
    double? before;
    for (var h = 900.0; h >= 330; h -= 5) {
      final chart = _strip(195, h).chart?.height;
      if (before != null && chart != null) {
        expect(chart, lessThanOrEqualTo(before));
      }
      if (before == null && h < 900) expect(chart, isNull);
      before = chart;
    }
    expect(_strip(195, 620).chart, isNotNull);
    expect(_strip(195, 330).chart, isNull);
  });

  test('a picture takes from the chart before the fader', () {
    final without = _strip(195, 460), shown = _strip(195, 460, picture: true);
    expect(shown.slot.height, greaterThan(without.slot.height));
    expect(shown.chart!.height, lessThan(without.chart!.height));
  });

  test('a longer header leaves the fader where it is', () {
    final one = _strip(130, 600);
    final two = PlainGeometry.of(ChannelForm.strip, const Size(130, 600),
        headerHeight: 110);
    expect(two.slot, one.slot);
    expect(two.chart!.bottom, one.chart!.bottom);
  });

  test('what the header may come to need decides once and for all states', () {
    for (var h = 330.0; h <= 700; h += 5) {
      PlainGeometry at(double needs) => PlainGeometry.of(
          ChannelForm.strip, Size(130, h),
          headerHeight: needs, headerReserve: 120);
      expect(at(70).slot, at(120).slot, reason: 'height $h');
      expect(at(70).chart == null, at(120).chart == null);
    }
  });

  test('lying: chart from 140 high, time axis from 240', () {
    expect(_row(390, 104).chart, isNull);
    expect(_row(390, 139).chart, isNull);
    expect(_row(390, 140).chart, isNotNull);
    expect(_row(390, 239).axis, isNull);
    expect(_row(390, 240).axis, isNotNull);
  });

  test('the cap runs the whole way, and odd volumes stay on it', () {
    for (final g in [_strip(195, 600), _row(390, 156)]) {
      final from = g.capAt(0), to = g.capAt(100);
      expect((to - from).distance, closeTo(g.travel, 0.01));
      expect(g.capAt(double.nan), from);
      expect(g.capAt(-20), from);
      expect(g.capAt(900), to);
    }
  });

  test('sizes nobody should ask for give rectangles, not errors', () {
    for (final form in ChannelForm.values) {
      for (final size in const [
        Size.zero,
        Size(10, 10),
        Size(60, 200),
        Size(double.infinity, double.infinity),
      ]) {
        final g = PlainGeometry.of(form, size);
        for (final rect in [
          g.header,
          g.slot,
          g.grip,
          g.mute,
          g.more,
          g.menu(4).rect,
        ]) {
          expect(rect.width >= 0 && rect.height >= 0, isTrue,
              reason: '$form $size $rect');
          expect(rect.isFinite, isTrue);
        }
      }
    }
  });
}
