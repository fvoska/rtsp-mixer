import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'channel_contract.dart';

/// Where every part of a channel sits, in the channel's own coordinates.
///
/// Pure numbers for any size, so painter, fader, keys and labels can never
/// disagree. The plug's cable and the tilt of a lost channel are the only
/// things drawn outside [size].
@immutable
class ChannelGeometry {
  const ChannelGeometry._({
    required this.form,
    required this.size,
    required this.body,
    required this.bodyRadius,
    required this.hasHandle,
    required this.screws,
    required this.plug,
    required this.speaker,
    required this.text,
    required this.bars,
    required this.barCount,
    required this.slot,
    required this.grip,
    required this.mute,
    required this.more,
    this.video,
    required this.menu,
    required this.menuColumns,
    required this.hasBattery,
    required this.batteryAt,
  });

  /// The shortest slot a fader is ever given. It gives way before anything
  /// else: most people leave it at 100 and use the volume of the phone.
  static const minSlot = 90.0;

  /// Below this a standing channel shares out what there is: speaker and bars
  /// get smaller together, down to [_leastRadius] and [_leastBars]. Neither
  /// ever goes: every part of a channel is there in every shape.
  static const _fullRadius = 44.0;
  static const _leastRadius = 18.0, _leastBars = 16.0;

  /// From here on a strip has room for the speaker beside the name.
  static const besideWidth = 166.0;

  static const _capRoomStanding = (start: 25.0, end: 29.0);
  static const _capRoomLying = 38.0;

  final ChannelForm form;
  final Size size;
  final Rect body;
  final double bodyRadius;

  /// The radio's carrying handle, dropped when the channel is short.
  final bool hasHandle;
  final List<Offset> screws;

  /// Middle of the socket.
  final Offset plug;

  /// The square around the round speaker. Null when there is no room for it.
  final Rect speaker;

  /// Name and words.
  final Rect text;

  /// Sound of the last minute. Null when there is no room for it.
  final Rect bars;
  final int barCount;

  /// The black groove the cap runs in.
  final Rect slot;

  /// Where a finger can take hold of the fader.
  final Rect grip;

  final Rect mute;

  /// Null on a channel without a menu.
  final Rect? more;

  /// Turns the picture on and off. Null without a camera behind the room.
  final Rect? video;

  /// The menu [more] opens, over parts of the channel.
  final Rect menu;
  final int menuColumns;

  /// Whether room was made for the popped-out battery.
  final bool hasBattery;
  final Offset batteryAt;

  bool get standing => form == ChannelForm.strip || form == ChannelForm.radio;

  /// A strip too narrow for the full-size cap and labels.
  bool get tight => form == ChannelForm.strip && size.width < 140;

  double get plugRadius => standing ? 13 : 10;
  double get plugScale => standing ? 1 : 0.8;

  /// From the middle of the socket to the edge the cable goes over, in the
  /// measure of the plug's drawing.
  double get plugEdge =>
      (standing ? plug.dy - body.top : plug.dx - body.left) / plugScale;

  /// Where plug and cable can be seen, in the socket or hanging loose, with the
  /// bow over the edge, which is outside of the channel.
  Rect get plugReach {
    // As drawn by `ToyArt`, with up being where the cable leaves.
    final r = Rect.fromLTRB(-54, -plugEdge - 14, 31, 48 - plugEdge);
    final s = plugScale;
    return (standing
            ? r
            : Rect.fromLTRB(r.top * s, -r.right * s, r.bottom * s, -r.left * s))
        .shift(plug);
  }

  /// Where a finger can take hold of the plug: 48 around it, as far as the
  /// channel goes and nothing else begins that can be used.
  Rect get unplug {
    const reach = 48.0;
    double from(double at, double most) =>
        (at - reach / 2).clamp(0.0, math.max(0.0, most - reach)).toDouble();
    var rect = Rect.fromLTWH(
            from(plug.dx, size.width), from(plug.dy, size.height), reach, reach)
        .intersect(Offset.zero & size);
    // Both are to the right of it.
    for (final other in [grip, ?video]) {
      if (!rect.overlaps(other)) continue;
      rect = Rect.fromLTRB(rect.left, rect.top,
          math.max(rect.left, other.left), rect.bottom);
    }
    return rect;
  }

  double get batteryScale => form == ChannelForm.slim ? 0.7 : 1;
  Rect get battery => Rect.fromLTRB(
        batteryAt.dx - 13 * batteryScale,
        batteryAt.dy - 22 * batteryScale,
        batteryAt.dx + 13 * batteryScale,
        batteryAt.dy + 20 * batteryScale,
      );

  /// What lies between the keys as drawn and [mute], [more] and [video], where
  /// they can be tapped, for those that have little room.
  EdgeInsets get muteGap => form == ChannelForm.slim
      ? const EdgeInsets.fromLTRB(2, 3, 10, 7)
      : EdgeInsets.zero;
  EdgeInsets get moreGap => form == ChannelForm.slim
      ? const EdgeInsets.fromLTRB(2, 5, 10, 3)
      : EdgeInsets.zero;

  EdgeInsets get videoGap => switch (form) {
        ChannelForm.strip => const EdgeInsets.fromLTRB(2, 5, 4, 0),
        ChannelForm.slim => const EdgeInsets.fromLTRB(2, 5, 4, 2),
        _ => EdgeInsets.zero,
      };

  /// Whether the words in the menu can be read there. A sheet has it if not.
  bool get menuFits => (menu.width - 2 * menuPadding) / menuColumns >= 66;

  double get menuPadding => form == ChannelForm.slim ? 2 : 4;

  double get capWidth => tight || !standing ? 66 : 82;
  double get capScale => switch (form) {
        ChannelForm.slim => 0.76,
        ChannelForm.row => 0.86,
        _ => tight ? 0.86 : 1,
      };

  double get _travelStart => standing
      ? slot.top + _capRoomStanding.start
      : slot.left + _capRoomLying;

  double get _travelEnd =>
      standing ? slot.bottom - _capRoomStanding.end : slot.right - _capRoomLying;

  /// How far a finger moves the cap from 0 to 100.
  double get travel => math.max(1, _travelEnd - _travelStart);

  /// Middle of the cap at [volume] (0..100).
  Offset capAt(double volume) {
    final t = _share(volume);
    return standing
        ? Offset(slot.center.dx, _travelStart + travel * (1 - t))
        : Offset(_travelStart + travel * t, slot.center.dy);
  }

  static double _share(double volume) =>
      volume.isFinite ? (volume / 100).clamp(0.0, 1.0) : 0;

  /// How crooked the tape is stuck on, in radians.
  double get tapeAngle =>
      math.pi /
      -180 *
      switch (form) {
        ChannelForm.strip => 7,
        ChannelForm.radio => 9,
        ChannelForm.row || ChannelForm.slim => 5,
      };

  /// Top of the tape on a standing slot: [low] above its foot or [high] below
  /// its head, and pushed along by the cap where the slot is short.
  double _tapeTop(double share, double volume, double low, double high) {
    final cap = capAt(volume).dy;
    return share > 0.45
        ? math.min(slot.bottom - 28, math.max(slot.bottom - low, cap + 22))
        : math.max(slot.top - 14, math.min(slot.top + high, cap - 58));
  }

  /// The strip of masking tape across the end of the slot the cap is not at.
  Rect tapeAt(double volume) {
    final share = _share(volume);
    switch (form) {
      case ChannelForm.strip:
        return Rect.fromLTWH(math.min(5, size.width / 2),
            _tapeTop(share, volume, 62, 22), math.max(0, size.width - 10), 40);
      case ChannelForm.radio:
        return Rect.fromLTWH(
            size.width - 150, _tapeTop(share, volume, 90, 40), 148, 40);
      case ChannelForm.row:
      case ChannelForm.slim:
        // The cap may stop anywhere, so the tape takes what is left beside it.
        final cap = capAt(volume).dx, half = capWidth * capScale / 2;
        final top = slot.center.dy - 20;
        if (share > 0.5) {
          final right = math.min(slot.left + 116, cap - half + 4);
          return Rect.fromLTRB(
              math.min(slot.left + 2, right - 56), top, right, top + 40);
        }
        final left = math.max(slot.right - 116, cap + half - 4);
        return Rect.fromLTRB(
            left, top, math.max(slot.right - 2, left + 56), top + 40);
    }
  }

  /// [battery] makes room for the popped-out battery. [textHeight] is
  /// what name and words need when that is more than usual: large text, a name
  /// over two lines. [menuKey] false leaves out the more key; standing, the
  /// mute key takes its place as well. [videoKey] puts the key for the picture
  /// on the channel.
  factory ChannelGeometry.of(
    ChannelForm form,
    Size size, {
    bool battery = false,
    double textHeight = 0,
    bool menuKey = true,
    bool videoKey = false,
  }) {
    double sane(double v) => v.isFinite ? v.clamp(0.0, 4000.0) : 0;
    final w = sane(size.width), h = sane(size.height), text = sane(textHeight);
    return switch (form) {
      ChannelForm.strip => 
        _strip(w, h, battery, text, menuKey, videoKey),
      ChannelForm.radio => 
        _radio(w, h, battery, text, menuKey, videoKey),
      ChannelForm.row => _row(w, battery, text, menuKey, videoKey),
      ChannelForm.slim => _slim(w, battery, menuKey, videoKey),
    };
  }

  /// Where the cable of a room with a camera goes over the edge of its channel.
  static Offset cableLeaves(ChannelForm form, Size size) {
    final g = ChannelGeometry.of(form, size, videoKey: true);
    return g.standing ? Offset(g.plug.dx, g.body.top) : Offset(0, g.plug.dy);
  }

  /// Like [Rect.fromLTRB], but empty instead of inside out.
  static Rect _box(double l, double t, double r, double b) =>
      Rect.fromLTRB(l, t, math.max(l, r), math.max(t, b));

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  static ChannelGeometry _strip(double w, double h, bool battery,
      double textHeight, bool menuKey, bool videoKey) {
    const speakerTop = 48.0, textGap = 3.0;
    const fullGap = 12.0, fullBars = 38.0, fullBarsGap = 16.0;
    const leastGap = 8.0, leastBarsGap = 8.0;
    final tight = w < 140, middle = w / 2;
    final slotEnd = math.max(0.0, h - 82);
    var textH = math.max(tight ? 93.0 : 64.0, textHeight);

    final maxRadius = math.max(0.0, math.min(w - 26, 146) / 2);
    final fullRadius = math.min(_fullRadius, maxRadius);
    // For speaker, bars and slot, with the gaps between them.
    final free = slotEnd - speakerTop - textH - textGap;
    var radius =
        (free - fullGap - fullBars - fullBarsGap - minSlot) / 2;
    var gap = fullGap, barsHeight = fullBars, barsGap = fullBarsGap;
    // A low and wide one has the speaker beside the name.
    var beside = false;
    if (radius >= fullRadius) {
      radius = math.min(radius, maxRadius);
    } else {
      const least = 2 * _leastRadius + leastGap + _leastBars + leastBarsGap;
      final full = 2 * fullRadius + fullGap + fullBars + fullBarsGap;
      beside = w >= besideWidth && free - least < minSlot;
      final t = beside
          ? ((slotEnd - speakerTop - 4 - textH - textGap - minSlot - 24) /
                  30)
              .clamp(0.0, 1.0)
          : ((free - minSlot - 0.5 - least) / (full - least)).clamp(0.0, 1.0);
      radius = beside ? 23 : _mix(_leastRadius, fullRadius, t);
      gap = _mix(leastGap, fullGap, t);
      barsHeight = _mix(_leastBars, fullBars, t);
      barsGap = _mix(leastBarsGap, fullBarsGap, t);
      final others = (beside ? 4 : 2 * radius + gap) + barsHeight + barsGap;
      // Before the slot gets too short the words get smaller.
      textH = math.min(
          textH,
          math.max(
              28, slotEnd - speakerTop - textGap - others - minSlot));
    }
    radius = math.min(radius, maxRadius);

    final textTop = beside ? speakerTop + 4 : speakerTop + 2 * radius + gap;
    final textLeft = beside ? 12 + 2 * radius + 4 : 6.0;
    final speaker = Rect.fromCircle(
        center: beside
            ? Offset(12 + radius, textTop + radius + 2)
            : Offset(middle, speakerTop + radius),
        radius: radius);
    final barsTop = textTop + textH + textGap;
    final top = barsTop + barsHeight + barsGap;
    final keyW = tight ? ((w - 12) / 2).clamp(0.0, 48.0) : (w - 34) / 2;
    final keyX = tight ? ((w - 2 * keyW - 4) / 2).clamp(0.0, 7.0) : 12.0;
    final keyY = math.max(0.0, h - 64);

    // Five keys of 44 under each other, or in two columns when that is short.
    final menuEnd = math.max(0.0, h - 72);
    final room = menuEnd - (textTop + textH);
    final columns = room < 228 && w >= 166 ? 2 : 1;
    final menuTop = math
        .min(textTop + textH, menuEnd - (columns == 1 ? 228 : 140))
        .clamp(0.0, menuEnd);

    // In the corner above the speaker, where a strip has nothing else. The
    // plug makes way when it would be too close.
    final video =
        videoKey ? _box(math.max(0, w - 54), 3, math.max(0, w - 4), 48) : null;
    final plugX =
        video == null ? middle : math.min(middle, math.max(13.0, video.left - 19));

    return ChannelGeometry._(
      form: ChannelForm.strip,
      size: Size(w, h),
      body: Rect.fromLTWH(0, 0, w, h),
      bodyRadius: 26,
      hasHandle: false,
      screws: [
        if (plugX > 40) const Offset(16, 18),
        if (video == null) Offset(w - 16, 18),
      ],
      plug: Offset(plugX, 26),
      speaker: speaker,
      text: _box(textLeft, textTop, w - 6, textTop + textH),
      bars: _box(12, barsTop, w - 12, barsTop + barsHeight),
      barCount: 12,
      slot: _box(middle - 8, top, middle + 8, slotEnd),
      grip: _box(4, top, w - 4, slotEnd),
      mute: _box(keyX, keyY, menuKey ? keyX + keyW : w - keyX, keyY + 50),
      more: menuKey
          ? _box(w - keyX - keyW, keyY, w - keyX, keyY + 50)
          : null,
      video: video,
      menu: _box(8, menuTop, w - 8, menuEnd),
      menuColumns: columns,
      hasBattery: battery,
      batteryAt: Offset(math.min(34, middle - 30), beside ? 30 : 34),
    );
  }

  static ChannelGeometry _radio(double w, double h, bool battery,
      double textHeight, bool menuKey, bool videoKey) {
    const speakerGap = 18.0, textGap = 10.0, wantedBars = 44.0;
    final hasHandle = h >= 400;
    final top = hasHandle ? 56.0 : 0.0;
    final start = top + 28, end = math.max(0.0, h - 92);
    final free = math.max(0.0, end - start);
    var textH = math.max(74.0, textHeight);

    final maxRadius = ((w - 142) / 2).clamp(0.0, 130.0);
    final fullRadius = math.min(_fullRadius, maxRadius);
    // For speaker and bars.
    final room = free - speakerGap - textH - textGap;
    var radius = (room - wantedBars) / 2;
    if (radius < fullRadius) {
      const least = 2 * _leastRadius + _leastBars;
      final t = ((room - least) / (2 * fullRadius + wantedBars - least))
          .clamp(0.0, 1.0);
      radius = _mix(_leastRadius, fullRadius, t);
    }
    radius = math.min(radius, maxRadius);
    final textTop = start + 2 * radius + speakerGap;
    textH = math.min(
        textH, math.max(28, end - textTop - textGap - _leastBars));
    final barsTop = math.max(textTop + textH + textGap, end - 240);
    final fader = w - 56;
    final keyY = math.max(0.0, h - 76);
    // Ends above the name, unless that leaves too little for five keys.
    final menuTop = top + 16, menuEnd = math.max(menuTop, keyY - 8);
    final aboveName = textTop - 4 - menuTop;
    final menuH =
        aboveName >= 228 ? aboveName : math.min(264.0, menuEnd - menuTop);

    return ChannelGeometry._(
      form: ChannelForm.radio,
      size: Size(w, h),
      body: _box(0, top, w, math.max(top, h)),
      bodyRadius: 34,
      hasHandle: hasHandle,
      screws: [Offset(16, top + 18), Offset(w - 16, top + 18)],
      plug: Offset(w - 32, top + 26),
      speaker: Rect.fromCircle(
          center: Offset((w - 94) / 2, start + radius), radius: radius),
      text: _box(22, textTop, w - 112, textTop + textH),
      bars: _box(26, barsTop, w - 116, end),
      barCount: 24,
      slot: _box(fader - 8, top + 70, fader + 8, end),
      grip: _box(w - 100, top + 70, w - 12, end),
      mute: _box(20, keyY,
          w - 20 - (menuKey ? 92 : 0) - (videoKey ? 92 : 0), keyY + 58),
      more: menuKey ? Rect.fromLTWH(w - 100, keyY, 80, 58) : null,
      video: videoKey
          ? Rect.fromLTWH(w - (menuKey ? 192 : 100), keyY, 80, 58)
          : null,
      menu: Rect.fromLTWH(20, menuTop, math.max(0, w - 132), menuH),
      menuColumns: menuH >= 228 ? 1 : 2,
      hasBattery: battery,
      batteryAt: Offset(34, top + 38),
    );
  }

  static ChannelGeometry _row(double w, bool battery, double textHeight,
      bool menuKey, bool videoKey) {
    const h = kRowChannelHeight, fader = 124.0, barsEnd = 94.0;
    final double textEnd =
        math.min(barsEnd - _leastBars, 12 + math.max(56, textHeight));
    return ChannelGeometry._(
      form: ChannelForm.row,
      size: Size(w, h),
      body: Rect.fromLTWH(0, 0, w, h),
      bodyRadius: 26,
      hasHandle: false,
      screws: const [],
      plug: const Offset(15, 53),
      speaker: Rect.fromCircle(center: const Offset(68, 53), radius: 37),
      text: _box(114, 12, w - (videoKey ? 74 : battery ? 46 : 12), textEnd),
      bars: _box(116, textEnd, w - 12, barsEnd),
      barCount: 24,
      slot: _box(78, fader - 8, w - 78, fader + 8),
      grip: _box(72, fader - 25, w - 72, fader + 25),
      mute: const Rect.fromLTWH(12, 100, 54, 44),
      more: menuKey ? Rect.fromLTWH(w - 66, 100, 54, 44) : null,
      video: videoKey ? Rect.fromLTWH(w - 66, 12, 54, 44) : null,
      menu: _box(8, 6, w - 74, h - 12),
      menuColumns: 3,
      hasBattery: battery,
      batteryAt: Offset(w - 26, 40),
    );
  }

  static ChannelGeometry _slim(
      double w, bool battery, bool menuKey, bool videoKey) {
    const h = kSlimChannelHeight, fader = 86.0;
    // A short one has its speaker in the corner, above the plug.
    final short = w < (videoKey ? 330 : 280);
    final left = short ? 34.0 : 98.0;
    // The battery takes the place of the key a phone does not have.
    final keys = videoKey ? 110.0 : (short && battery ? 82.0 : 58.0);
    return ChannelGeometry._(
      form: ChannelForm.slim,
      size: Size(w, h),
      body: Rect.fromLTWH(0, 0, w, h),
      bodyRadius: 26,
      hasHandle: false,
      screws: const [],
      plug: Offset(15, short ? 65 : 55),
      speaker: short
          ? Rect.fromCircle(center: const Offset(24, 28), radius: 16)
          : Rect.fromCircle(center: const Offset(60, 55), radius: 29),
      text: _box(short ? 46 : left, 5, w - keys, 44),
      bars: _box(left, 47, w - 62, 63),
      barCount: short ? 18 : 24,
      slot: _box(left, fader - 8, w - 62, fader + 8),
      grip: _box(left - 6, h - 48, w - 56, h),
      mute: Rect.fromLTWH(w - 56, 59, 56, 50),
      more: menuKey ? Rect.fromLTWH(w - 56, 3, 56, 48) : null,
      video: videoKey ? Rect.fromLTWH(w - 106, 3, 50, 44) : null,
      menu: _box(6, 3, w - 60, h - 6),
      menuColumns: 3,
      hasBattery: battery,
      batteryAt: short ? Offset(w - 70, 26) : const Offset(26, 24),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChannelGeometry &&
      form == other.form &&
      size == other.size &&
      speaker == other.speaker &&
      text == other.text &&
      bars == other.bars &&
      more == other.more &&
      video == other.video &&
      hasBattery == other.hasBattery;

  @override
  int get hashCode =>
      Object.hash(form, size, speaker, text, bars, more, video, hasBattery);
}
