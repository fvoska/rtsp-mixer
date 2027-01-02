import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_geometry.dart';
import 'package:rtsp_mixer/features/toy/models/channel_palette.dart';
import 'package:rtsp_mixer/features/toy/models/monitor_layout.dart';

/// Every size a monitor layout may hand out, and a few in between.
Iterable<(ChannelForm, Size)> _sizes() sync* {
  for (var h = 330.0; h <= 900; h += 15) {
    for (final w in [100.0, 107.0, 115.0, 139.0, 140.0, 178.0, 230.0, 300.0]) {
      if (h < minStandingHeight(w)) continue;
      yield (ChannelForm.strip, Size(w, h));
    }
    for (final w in [280.0, 320.0, 366.0, 400.0, 460.0]) {
      yield (ChannelForm.radio, Size(w, h));
    }
  }
  for (final w in [204.0, 216.0, 249.0, 250.0]) {
    yield (ChannelForm.slim, Size(w, kSlimChannelHeight));
  }
  for (final w in [300.0, 336.0, 366.0, 412.0, 460.0]) {
    yield (ChannelForm.row, Size(w, kRowChannelHeight));
    yield (ChannelForm.slim, Size(w, kSlimChannelHeight));
  }
}

Iterable<(String, ChannelGeometry)> _all() sync* {
  for (final (form, size) in _sizes()) {
    for (final battery in [true, false]) {
      for (final text in [0.0, 80.0, 130.0]) {
        // Only a phone has a battery, and a phone has no picture.
        for (final video in [if (!battery) true, false]) {
          yield (
            '${form.name} $size battery=$battery text=$text video=$video',
            ChannelGeometry.of(form, size,
                battery: battery, textHeight: text, videoKey: video),
          );
        }
      }
    }
  }
}

bool _standing(ChannelForm f) =>
    f == ChannelForm.strip || f == ChannelForm.radio;

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  group('geometry', () {
    test('nothing overlaps and everything stays inside, at every size', () {
      for (final (why, g) in _all()) {
        final parts = <String, Rect>{
          'socket': Rect.fromCircle(center: g.plug, radius: g.plugRadius),
          'text': g.text,
          'grip': g.grip,
          'mute': g.mute,
          'more': g.more!,
          'video': ?g.video,
          'speaker': g.speaker,
          'bars': g.bars,
        };
        final face = g.body.inflate(0.01);
        for (final MapEntry(key: name, value: rect) in parts.entries) {
          expect(rect.isFinite, isTrue, reason: '$why: $name $rect');
          expect(rect.width > 0 && rect.height > 0, isTrue,
              reason: '$why: $name $rect');
          expect(
              face.contains(rect.topLeft) && face.contains(rect.bottomRight),
              isTrue,
              reason: '$why: $name $rect sticks out of ${g.body}');
        }
        final names = parts.keys.toList();
        for (var i = 0; i < names.length; i++) {
          for (var j = i + 1; j < names.length; j++) {
            final a = parts[names[i]]!.deflate(0.01), b = parts[names[j]]!;
            expect(a.overlaps(b), isFalse,
                reason: '$why: ${names[i]} $a over ${names[j]} $b');
          }
        }
        if (g.video != null) continue;
        for (final other in ['socket', 'text', 'mute', 'more']) {
          expect(g.battery.deflate(0.01).overlaps(parts[other]!),
              other == 'text' && !g.hasBattery ? anything : isFalse,
              reason: '$why: battery ${g.battery} over $other');
        }
      }
    });

    test('the plug can be reached with its cable, and nothing else with it', () {
      for (final (why, g) in _all()) {
        final reach = g.plugReach;
        final socket = Rect.fromCircle(center: g.plug, radius: g.plugRadius);
        expect(reach.expandToInclude(socket), reach, reason: why);
        // The bow over the edge.
        expect(
            reach.contains(_standing(g.form)
                ? Offset(g.plug.dx, g.body.top - 10)
                : Offset(-8, g.plug.dy)),
            isTrue,
            reason: why);
        // Never used on a slim one, where all is close together.
        if (g.form == ChannelForm.slim) continue;
        for (final other in [g.grip, g.mute, g.more!]) {
          expect(reach.overlaps(other), isFalse, reason: '$why: $other');
        }
      }
    });

    test('the plug can be pulled without hitting anything else', () {
      for (final (why, g) in _all()) {
        final at = g.unplug;
        expect(at.contains(g.plug), isTrue, reason: why);
        expect((Offset.zero & g.size).intersect(at), at, reason: why);
        expect(at.height, greaterThanOrEqualTo(48), reason: why);
        // Between the edge and the fader of the narrowest slim ones.
        expect(at.width, greaterThanOrEqualTo(28), reason: why);
        for (final other in [g.grip, g.mute, g.more!, ?g.video]) {
          expect(at.overlaps(other), isFalse, reason: '$why: $at $other');
        }
      }
    });

    test('the fader always keeps 90 dp of slot and its cap inside', () {
      for (final (why, g) in _all()) {
        final length = _standing(g.form) ? g.slot.height : g.slot.width;
        expect(length, greaterThanOrEqualTo(90), reason: why);
        expect(g.travel, greaterThanOrEqualTo(30), reason: why);
        for (final v in [0.0, 100.0]) {
          final cap = Rect.fromCenter(
              center: g.capAt(v), width: 20 * g.capScale, height: 8);
          expect(g.slot.inflate(12).contains(cap.center), isTrue, reason: why);
          expect(cap.overlaps(g.mute) || cap.overlaps(g.more!), isFalse,
              reason: why);
        }
      }
    });

    test('keys are big enough to hit in the dark', () {
      for (final (why, g) in _all()) {
        for (final key in [g.mute, g.more!, ?g.video]) {
          expect(key.width, greaterThanOrEqualTo(44), reason: why);
          expect(key.height, greaterThanOrEqualTo(44), reason: why);
        }
        expect(g.grip.shortestSide, greaterThanOrEqualTo(48), reason: why);
      }
    });

    test('the keys of a low channel keep off its edge and off each other', () {
      for (final w in [250.0, 300.0, 366.0, 460.0]) {
        final g = ChannelGeometry.of(
            ChannelForm.slim, Size(w, kSlimChannelHeight));
        final more = g.moreGap.deflateRect(g.more!);
        final mute = g.muteGap.deflateRect(g.mute);
        expect(mute.top - more.bottom, greaterThanOrEqualTo(6));
        for (final key in [more, mute]) {
          expect(key.top, greaterThanOrEqualTo(8));
          expect(g.size.height - key.bottom, greaterThanOrEqualTo(8));
          expect(w - key.right, greaterThanOrEqualTo(10));
          expect(key.shortestSide, greaterThanOrEqualTo(40));
        }
      }
    });

    test('the menu fits inside, leaves its key free and has room for five', () {
      for (final (why, g) in _all()) {
        final face = g.body.inflate(0.01);
        expect(
            face.contains(g.menu.topLeft) && face.contains(g.menu.bottomRight),
            isTrue,
            reason: '$why: ${g.menu}');
        expect(g.menu.overlaps(g.more!), isFalse, reason: why);
        // Too small to have it on itself: opens a sheet.
        if (!g.menuFits) {
          expect(g.size.width, lessThan(270), reason: why);
          continue;
        }
        final rows = (5 / g.menuColumns).ceil();
        final inner = g.menu.deflate(g.menuPadding);
        expect(inner.height / rows, greaterThanOrEqualTo(44), reason: why);
        expect(inner.width / g.menuColumns, greaterThanOrEqualTo(66),
            reason: why);
        if (g.form == ChannelForm.strip || !_standing(g.form)) {
          expect(g.menu.contains(g.slot.center), isTrue, reason: why);
        }
      }
    });

    test('every part is there at every size, and large enough to see', () {
      for (final (why, g) in _all()) {
        expect(g.speaker.width, greaterThanOrEqualTo(31), reason: why);
        expect(g.bars.height, greaterThanOrEqualTo(13), reason: why);
        expect(g.bars.width, greaterThanOrEqualTo(76), reason: why);
        expect(g.barCount, greaterThan(9), reason: why);
        expect(g.text.height, greaterThanOrEqualTo(38), reason: why);
      }
    });

    test('getting shorter: speaker and bars shrink, and never jump back', () {
      for (final w in [100.0, 115.0, 178.0, 300.0]) {
        var radius = double.infinity, bars = double.infinity;
        for (var h = 900.0; h >= minStandingHeight(w); h -= 1) {
          final g = ChannelGeometry.of(ChannelForm.strip, Size(w, h));
          // Beside the name it may be a little larger than above it.
          final slack = w >= ChannelGeometry.besideWidth ? 5.1 : 0.01;
          final r = g.speaker.width / 2;
          expect(r, lessThanOrEqualTo(radius + slack), reason: '$w x $h');
          if (w < ChannelGeometry.besideWidth) {
            expect(g.bars.height, lessThanOrEqualTo(bars + 0.01),
                reason: '$w x $h');
          }
          radius = r;
          bars = g.bars.height;
        }
      }
    });

    test('without a menu a standing channel has one wide mute key', () {
      for (final (form, size) in _sizes()) {
        final full = ChannelGeometry.of(form, size);
        final bare = ChannelGeometry.of(form, size, menuKey: false);
        expect(bare.more, isNull);
        expect(bare, isNot(full));
        expect(bare.slot, full.slot);
        expect(bare.text, full.text);
        expect(bare.speaker, full.speaker);
        expect(
          bare.mute,
          _standing(form) ? full.mute.expandToInclude(full.more!) : full.mute,
          reason: '${form.name} $size',
        );
      }
    });

    test('sits where the canvas put it at the canvas sizes', () {
      final strip =
          ChannelGeometry.of(ChannelForm.strip, const Size(178, 620));
      expect(strip.speaker, const Rect.fromLTWH(16, 48, 146, 146));
      expect(strip.text.topLeft, const Offset(6, 206));
      expect(strip.bars, const Rect.fromLTWH(12, 273, 154, 38));
      expect(strip.slot, const Rect.fromLTRB(81, 327, 97, 538));
      expect(strip.mute, const Rect.fromLTWH(12, 556, 72, 50));
      expect(strip.more, const Rect.fromLTWH(94, 556, 72, 50));

      final tight =
          ChannelGeometry.of(ChannelForm.strip, const Size(115, 640));
      expect(tight.speaker, const Rect.fromLTWH(13, 48, 89, 89));
      expect(tight.slot.top, closeTo(299, 1));
      expect(tight.mute, const Rect.fromLTWH(7, 576, 48, 50));

      final radio =
          ChannelGeometry.of(ChannelForm.radio, const Size(366, 640));
      expect(radio.speaker, const Rect.fromLTWH(24, 84, 224, 224));
      expect(radio.slot, const Rect.fromLTRB(302, 126, 318, 548));
      expect(radio.bars, const Rect.fromLTRB(26, 410, 250, 548));
      expect(radio.mute, const Rect.fromLTWH(20, 564, 234, 58));
      expect(radio.more, const Rect.fromLTWH(266, 564, 80, 58));

      final row = ChannelGeometry.of(ChannelForm.row, const Size(366, 156));
      expect(row.speaker, const Rect.fromLTWH(31, 16, 74, 74));
      expect(row.slot, const Rect.fromLTRB(78, 116, 288, 132));
      expect(row.bars, const Rect.fromLTRB(116, 68, 354, 94));

      final slim = ChannelGeometry.of(ChannelForm.slim, const Size(366, 112));
      expect(slim.speaker, const Rect.fromLTWH(31, 26, 58, 58));
      expect(slim.slot, const Rect.fromLTRB(98, 78, 304, 94));
      expect(slim.bars, const Rect.fromLTRB(98, 47, 304, 63));
    });

    test('the cap runs from the quiet end to the loud end', () {
      final up = ChannelGeometry.of(ChannelForm.strip, const Size(178, 620));
      expect(up.capAt(100).dy, lessThan(up.capAt(0).dy));
      expect(up.capAt(0).dy - up.capAt(100).dy, closeTo(up.travel, 0.01));
      final lying = ChannelGeometry.of(ChannelForm.row, const Size(366, 156));
      expect(lying.capAt(100).dx, greaterThan(lying.capAt(0).dx));
      expect(up.capAt(double.nan), up.capAt(0));
      expect(up.capAt(500), up.capAt(100));
    });

    test('the tape keeps clear of the number on the cap', () {
      for (final (why, g) in _all()) {
        for (var v = 0.0; v <= 100; v += 5) {
          final number =
              Rect.fromCenter(center: g.capAt(v), width: 30, height: 12);
          expect(g.tapeAt(v).overlaps(number), isFalse, reason: '$why at $v');
          expect(g.tapeAt(v).width, greaterThanOrEqualTo(48), reason: why);
        }
      }
    });

    test('odd sizes give finite numbers instead of exceptions', () {
      for (final form in ChannelForm.values) {
        for (final size in [
          Size.zero,
          const Size(-5, 10),
          const Size(20, 20),
          const Size(double.nan, 300),
          const Size(double.infinity, double.infinity),
        ]) {
          final g = ChannelGeometry.of(form, size,
              textHeight: double.nan, battery: true);
          for (final r in [
            g.body, g.text, g.slot, g.grip, g.mute, g.more!, g.menu, //
            g.tapeAt(double.nan), g.speaker, g.bars,
          ]) {
            expect(r.isFinite && r.width >= 0 && r.height >= 0, isTrue,
                reason: '$form $size $r');
          }
          expect(g.travel, greaterThan(0));
          expect(g.capAt(50).isFinite, isTrue);
        }
      }
    });
  });

  group('palette', () {
    // The seven, and own colours from all over.
    final plastics = [
      ...ToyPlastic.values,
      for (var hue = 0.0; hue < 360; hue += 24)
        for (final saturation in [0.0, 0.3, 0.6, 1.0])
          for (final value in [0.0, 0.42, 0.55, 0.7, 0.85, 1.0])
            ToyPlastic.own(
                HSVColor.fromAHSV(1, hue, saturation, value).toColor()),
    ];

    test('a room that is off has hardly any colour, and is not a lost one', () {
      double colour(Color c) {
        final high = [c.r, c.g, c.b].reduce(math.max);
        final low = [c.r, c.g, c.b].reduce(math.min);
        return high - low;
      }

      for (final (mode, toy) in [
        (ToyMode.night, ToyColors.night),
        (ToyMode.day, ToyColors.day),
        (ToyMode.oled, ToyColors.oled),
      ]) {
        final ground = toy.ground;
        for (final plastic in plastics) {
          final off = ChannelPalette.off(plastic, mode, toy);
          final why = '${plastic.name} ${mode.name}';
          expect(_contrast(off.ink, off.base), greaterThanOrEqualTo(4.5),
              reason: why);
          expect(colour(off.base), lessThan(colour(ground) + 0.06), reason: why);
          expect(off.base,
              isNot(ChannelPalette.of(plastic, mode, gone: true).base));
        }
      }
    });

    test('text reads on every plastic, in every mode and state', () {
      for (final plastic in plastics) {
        for (final mode in ToyMode.values) {
          for (final (hushed, gone) in [
            (false, false),
            (true, false),
            (false, true),
          ]) {
            final p = ChannelPalette.of(plastic, mode,
                hushed: hushed, gone: gone);
            final why = '${plastic.name} ${mode.name} hushed=$hushed gone=$gone';
            expect(_contrast(p.ink, p.base), greaterThanOrEqualTo(4.5),
                reason: '$why: words');
            expect(_contrast(p.capInk, p.cap), greaterThanOrEqualTo(4.5),
                reason: '$why: percentage');
            expect(_contrast(p.keyInk, p.dark), greaterThanOrEqualTo(3),
                reason: '$why: key icon');
            expect(_contrast(p.lit, p.dark), greaterThanOrEqualTo(3),
                reason: '$why: lit hole');
          }
        }
      }
    });

    test('grey is only for lost rooms, and wins over muted', () {
      for (final mode in ToyMode.values) {
        final gone = ChannelPalette.of(ToyPlastic.tomato, mode, gone: true);
        expect(
            ChannelPalette.of(ToyPlastic.leaf, mode, gone: true, hushed: true),
            gone);
        for (final plastic in plastics) {
          final base = ChannelPalette.of(plastic, mode).base;
          expect(base, isNot(gone.base));
          if (mode == ToyMode.oled) continue;
          final parts = [base.r, base.g, base.b]..sort();
          expect(parts.last - parts.first, greaterThan(0.13),
              reason: '${plastic.name} looks grey');
        }
      }
    });

    test('blends without leaving its ends', () {
      final a = ChannelPalette.of(ToyPlastic.tomato, ToyMode.night);
      final b = ChannelPalette.of(ToyPlastic.sky, ToyMode.day, hushed: true);
      expect(ChannelPalette.lerp(a, b, 0), a);
      expect(ChannelPalette.lerp(a, b, 1), b);
    });
  });
}
