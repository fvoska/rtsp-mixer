import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../toy/models/channel_contract.dart';

/// Where every part of a plain channel sits, in the channel's own
/// coordinates.
///
/// The fader's place never depends on the state of the room, so it does not
/// move under a finger, and it lines up between neighbours.
@immutable
class PlainGeometry {
  const PlainGeometry._({
    required this.size,
    required this.standing,
    required this.pad,
    required this.header,
    required this.chart,
    required this.axis,
    required this.sentence,
    required this.meter,
    required this.slot,
    required this.grip,
    required this.capSize,
    required this.valueBox,
    required this.mute,
    required this.more,
    required this.video,
  });

  /// The shortest slot a standing fader is ever given. It gives way before the
  /// chart: most people leave it at 100 and use the volume of the phone.
  static const minSlot = 90.0;

  static const lyingHeader = 48.0;
  static const _standingHeader = 70.0;

  static const _minChart = 36.0, _maxChart = 260.0;

  /// Where that does not fit, the bars alone, without the line of times.
  static const _smallChart = 20.0, _smallGap = 8.0;
  static const _chartGap = 12.0, _axisGap = 8.0;

  final Size size;
  final bool standing;

  /// Space left and right of text and chart.
  final double pad;

  /// The band behind name and words.
  final Rect header;

  /// The bars of the last minute, in every form.
  final Rect chart;

  /// The line of time labels under [chart]. Null when there is none.
  final Rect? axis;

  /// Where a sentence may stand instead of the chart, empty when that is too
  /// small.
  final Rect sentence;

  /// Current level, beside a standing fader.
  final Rect? meter;

  final Rect slot;

  /// Where a finger can take hold of the fader.
  final Rect grip;
  final Size capSize;

  /// The percentage of a lying fader; a standing one has it on the cap.
  final Rect? valueBox;

  final Rect mute;
  final Rect more;

  /// Turns the picture on and off. Null without a camera, and where there is
  /// no room for a third key; then the menu has it.
  final Rect? video;

  double get _inset => standing ? capSize.height / 2 : 0;

  /// How far a finger moves the cap from 0 to 100.
  double get travel => math.max(
      1, standing ? slot.height - 2 * _inset : slot.width);

  /// Middle of the cap at [volume] (0..100).
  Offset capAt(double volume) {
    final share = volume.isFinite ? (volume / 100).clamp(0.0, 1.0) : 0.0;
    return standing
        ? Offset(slot.center.dx, slot.top + _inset + travel * (1 - share))
        : Offset(slot.left + travel * share, slot.center.dy);
  }

  /// The sheet "More" opens, for [items] entries.
  ({Rect rect, int columns}) menu(int items) {
    if (!standing) {
      final controls = mute.top - 3;
      // Between header and controls when that is high enough, over the
      // controls when not.
      final room = controls - header.bottom;
      final height = room < 48
          ? size.height - header.bottom
          : room < 110
              ? room
              : 64.0;
      return (
        rect: Rect.fromLTWH(
            0, header.bottom, size.width, math.max(0, height)),
        columns: math.max(1, items),
      );
    }
    final bottom = math.max(0.0, math.min(mute.top, more.top) - 10);
    final wanted = slot.top - (axis == null ? _chartGap : 40);
    bool fits(int columns) =>
        bottom - header.bottom >= (items / columns).ceil() * 44;
    final columns = fits(1) || size.width < 240 ? 1 : 2;
    final rows = (items / columns).ceil();
    // Rather the whole name gone than half of it.
    final top = fits(columns)
        ? math.max(header.bottom, math.min(wanted, bottom - rows * 48))
        : 0.0;
    return (
      rect: Rect.fromLTRB(
          0, math.min(top, bottom), size.width, bottom),
      columns: columns,
    );
  }

  /// [headerHeight] is what name and words need now, [headerReserve] what
  /// they may come to need in another state. [valueWidth] is what "100%"
  /// takes. [videoKey] asks for a key for the picture.
  factory PlainGeometry.of(
    ChannelForm form,
    Size size, {
    double headerHeight = 0,
    double headerReserve = 0,
    double valueWidth = 40,
    double textScale = 1,
    bool videoKey = false,
  }) {
    double sane(double v) => v.isFinite ? v.clamp(0.0, 4000.0) : 0;
    final w = sane(size.width), h = sane(size.height);
    return switch (form) {
      ChannelForm.strip || ChannelForm.radio =>
        _standing(
          w,
          h,
          sane(headerHeight),
          math.max(sane(headerHeight), sane(headerReserve)),
          sane(textScale),
          videoKey,
        ),
      ChannelForm.row ||
      ChannelForm.slim =>
        _lying(w, h, sane(valueWidth), sane(textScale), videoKey),
    };
  }

  /// Like [Rect.fromLTRB], but empty instead of inside out.
  static Rect _box(double l, double t, double r, double b) =>
      Rect.fromLTRB(l, t, math.max(l, r), math.max(t, b));

  static PlainGeometry _standing(double w, double h, double headerHeight,
      double headerReserve, double textScale, bool videoKey) {
    final narrow = w < 150, middle = w / 2;
    // Too narrow for three keys in a row: mute gets a row of its own, also in
    // a room without a camera, whose fader stands beside the others.
    final stacked = w < 168 && h >= 400;
    final three = videoKey && (stacked || w >= 168);
    final pad = narrow ? 12.0 : 18.0;
    final header = Rect.fromLTWH(
        0, 0, w, math.min(h, math.max(_standingHeader, headerHeight)));
    final end = math.max(0.0, h - (stacked ? 138 : 82));

    // Planned with the usual header, so a name over two lines costs its own
    // chart some height and nobody's fader a pixel.
    const under = _standingHeader + _chartGap;
    final axisHeight = 13 * textScale;
    final axisBlock = _axisGap + axisHeight + 19;
    final room = math.max(0.0, end - _standingHeader);
    final slotHeight =
        math.max(room * 0.4, math.min(minSlot, room));
    var top = math.min(end - slotHeight, under + axisBlock + _maxChart);
    final chartTop = header.bottom + _chartGap;
    final lowest = math.max(under, headerReserve + _chartGap);
    final hasChart = top - axisBlock - lowest >= _minChart;
    if (!hasChart) top = lowest + _smallChart + _smallGap;
    top = math.max(0, math.min(top, end - minSlot));

    final slot = _box(middle - 3, top, middle + 3, end);
    final capSize = Size(w < 120 ? 52 : (narrow ? 60 : 72), 36);
    final chart = hasChart
        ? _box(pad, chartTop, w - pad, top - axisBlock)
        : _box(pad, top - _smallGap - _smallChart, w - pad, top - _smallGap);
    final keyY = math.max(0.0, h - 64);
    final Rect mute, more;
    Rect? video;
    if (stacked) {
      final x = w < 120 ? 3.0 : 10.0;
      final half = (w - 2 * x - 6) / 2;
      mute = Rect.fromLTWH(x, keyY - 56, w - 2 * x, 50);
      more = videoKey
          ? Rect.fromLTWH(w - x - half, keyY, half, 50)
          : Rect.fromLTWH(x, keyY, w - 2 * x, 50);
      if (videoKey) video = Rect.fromLTWH(x, keyY, half, 50);
    } else if (three) {
      final x = w < 190 ? 10.0 : 18.0, third = (w - 2 * x - 16) / 3;
      mute = Rect.fromLTWH(x, keyY, third, 50);
      video = Rect.fromLTWH(x + third + 8, keyY, third, 50);
      more = Rect.fromLTWH(w - x - third, keyY, third, 50);
    } else {
      final keyW =
          narrow ? ((w - 12) / 2).clamp(0.0, 50.0) : (w - 46) / 2;
      final keyX = narrow ? ((w - 2 * keyW - 4) / 2).clamp(0.0, 10.0) : 18.0;
      mute = Rect.fromLTWH(keyX, keyY, keyW, 50);
      more = Rect.fromLTWH(math.max(0, w - keyX - keyW), keyY, keyW, 50);
    }
    return PlainGeometry._(
      size: Size(w, h),
      standing: true,
      pad: pad,
      header: header,
      chart: chart,
      axis: hasChart
          ? Rect.fromLTWH(pad, chart.bottom + _axisGap, chart.width,
              axisHeight)
          : null,
      sentence: !hasChart
          ? Rect.zero
          : _box(pad, header.bottom + 14, w - pad, chart.bottom),
      meter: Rect.fromLTWH(
          math.max(0, middle - capSize.width / 2 - (narrow ? 16 : 26)),
          top,
          8,
          slot.height),
      slot: slot,
      grip: _box(0, top, w, end),
      capSize: capSize,
      valueBox: null,
      mute: mute,
      more: more,
      video: video,
    );
  }

  static PlainGeometry _lying(
      double w, double h, double valueWidth, double textScale, bool videoKey) {
    const pad = 20.0;
    final controls = math.max(lyingHeader, h - 56), y = controls + 27;
    final valueX = math.max(0.0, w - pad - valueWidth);
    final video = videoKey && valueX - 140 >= minSlot
        ? Rect.fromLTWH(56, controls + 3, 48, 48)
        : null;
    final faderX = video == null ? 60.0 : 108.0;
    final axisHeight = 13 * textScale;
    final hasAxis = h >= 240;
    final isLow = h < 140;
    final chart = isLow
        ? _box(pad, lyingHeader, w - pad, math.max(lyingHeader + 10, controls - 2))
        : _box(pad, 54, w - pad,
            controls - (hasAxis ? 15 + axisHeight : 4));
    return PlainGeometry._(
      size: Size(w, h),
      standing: false,
      pad: pad,
      header: Rect.fromLTWH(0, 0, w, math.min(h, lyingHeader)),
      chart: chart,
      axis: !hasAxis
          ? null
          : Rect.fromLTWH(
              pad, chart.bottom + _axisGap, chart.width, axisHeight),
      sentence: isLow
          ? Rect.zero
          : _box(pad, 56, w - pad, controls),
      meter: null,
      slot: _box(faderX + 12, y - 3, valueX - 20, y + 3),
      grip: _box(faderX, controls + 3, valueX - 8, controls + 51),
      capSize: const Size.square(20),
      valueBox: _box(valueX, controls + 3, w - pad, controls + 51),
      mute: Rect.fromLTWH(8, controls + 3, 48, 48),
      more: Rect.fromLTWH(math.max(0, w - 54), 0, 48, 48),
      video: video,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlainGeometry &&
      size == other.size &&
      standing == other.standing &&
      header == other.header &&
      chart == other.chart &&
      axis == other.axis &&
      slot == other.slot &&
      mute == other.mute &&
      more == other.more &&
      video == other.video &&
      valueBox == other.valueBox;

  @override
  int get hashCode =>
      Object.hash(size, standing, header, chart, axis, slot, mute, more,
          video, valueBox);
}
