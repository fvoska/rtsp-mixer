import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/models/session.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../models/session_summary.dart';

/// The colour of a small piece of [plastic]. On OLED the plastic itself is
/// almost black, so there dark colours are lifted and pale ones dimmed. They
/// keep their hue: grey means a lost room.
Color tapeFill(ToyPlastic plastic, ToyMode mode) {
  if (mode != ToyMode.oled) return ChannelPalette.of(plastic, mode).base;
  final color = ChannelPalette.of(plastic, ToyMode.night).base;
  final light = color.computeLuminance();
  if (light < 0.08) {
    return HSLColor.fromColor(color).withLightness(0.42).toColor();
  }
  return Color.lerp(color, const Color(0xFF000000), light > 0.5 ? 0.3 : 0.1)!;
}

/// What one cassette is made of right now. The shell is the same for all of
/// them; the colours are those of the rooms.
@immutable
class TapeColors {
  final Color body;
  final Color edge;

  /// Drawn around the body where that is too dark to see.
  final Color? outline;

  /// The band on the label, a section for each room.
  final List<Color> band;
  final Color label;
  final Color ink;

  /// Words about a drop.
  final Color trouble;

  const TapeColors._({
    required this.body,
    required this.edge,
    required this.outline,
    required this.band,
    required this.label,
    required this.ink,
    required this.trouble,
  });

  factory TapeColors.of(BuildContext context, List<ToyPlastic> rooms) {
    final mode = ToyMode.of(context);
    final oled = mode == ToyMode.oled;
    return TapeColors._(
      body: oled ? const Color(0xFF1A1512) : const Color(0xFF3A2C26),
      edge: oled ? const Color(0xFF0D0A09) : ToyColors.black,
      outline: oled ? const Color(0xFF5B4A42) : null,
      band: [for (final plastic in rooms) tapeFill(plastic, mode)],
      label: switch (mode) {
        ToyMode.day => ToyColors.cream,
        ToyMode.night => const Color(0xFFE9DCBE),
        ToyMode.oled => const Color(0xFF1F1A17),
      },
      ink: oled ? ToyColors.cream : ToyColors.black,
      trouble: oled ? ToyColors.yellow : const Color(0xFF8F2618),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TapeColors &&
      other.body == body &&
      other.edge == edge &&
      other.outline == outline &&
      listEquals(other.band, band) &&
      other.label == label &&
      other.ink == ink &&
      other.trouble == trouble;

  @override
  int get hashCode => Object.hash(
      body, edge, outline, Object.hashAll(band), label, ink, trouble);
}

/// The plastic of every room of a session, by camera id.
@immutable
class TapePlastics {
  final Map<String, ToyPlastic> _rooms;

  const TapePlastics._(this._rooms);

  factory TapePlastics.of(Session session, Map<String, ChannelDress> dresses) =>
      TapePlastics._({
        for (final (i, c) in session.cameras.indexed)
          c.id: (dresses[c.id] ?? ChannelDress.defaultFor(i)).plastic,
      });

  ToyPlastic operator [](String id) =>
      _rooms[id] ?? ChannelDress.defaultFor(0).plastic;

  List<ToyPlastic> ofRooms(List<RoomSummary> rooms) =>
      [for (final room in rooms) this[room.id]];
}
