import 'package:flutter/material.dart';

import '../../../core/theme/status_colors.dart';
import '../../toy/models/channel_mood.dart';
import '../../toy/widgets/room_tag.dart' show roomIsLoud;
import 'plain_text.dart';

/// Colours of what lies on a picture, or on the dark screen of a missing one.
/// Pictures are dark by day too, so none of them follows the theme.
abstract final class PlainOnPicture {
  /// The screen of a room that is gone.
  static const screen = Color(0xFF1B2A2C);

  /// The screen of a room that shows no picture.
  static const panel = Color(0xFF122224);
  static const edge = Color(0xFF2A4143);

  static const ink = Color(0xFFFFFFFF);
  static const dark = Color(0xFF0B1618);
  static const veil = Color(0xC70B1618);
  static const key = Color(0xFF1F4A46);
}

/// What a label is about, which decides its colour.
enum PlainTone {
  ordinary(PlainOnPicture.veil, PlainOnPicture.ink),
  loud(null, Color(0xFF00201C)),
  muted(Color(0xFFE8F0EF), PlainOnPicture.dark),

  /// Trying to connect, or a phone that runs low.
  waiting(null, PlainOnPicture.dark),

  /// Silent or lost.
  grave(null, PlainOnPicture.dark);

  const PlainTone(this._fill, this.ink);

  final Color? _fill;
  final Color ink;

  Color get fill =>
      _fill ??
      switch (this) {
        loud => StatusColors.dark.live,
        waiting => StatusColors.dark.reconnecting,
        _ => StatusColors.dark.offline,
      };

  static PlainTone of(ChannelMood mood) => switch (mood.state) {
        ChannelState.connecting || ChannelState.reconnecting => waiting,
        ChannelState.silent || ChannelState.lost => grave,
        ChannelState.live when mood.lowBattery != null => waiting,
        ChannelState.live => roomIsLoud(mood) ? loud : ordinary,
      };
}

/// A few words on a picture.
class PlainLabel extends StatelessWidget {
  const PlainLabel(
    this.text, {
    super.key,
    this.tone = PlainTone.ordinary,
    this.size = 14,
    this.maxWidth = double.infinity,
    this.maxLines = 1,
  });

  final String text;
  final PlainTone tone;
  final double size;
  final double maxWidth;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: EdgeInsets.symmetric(
            horizontal: size * 0.55, vertical: size * 0.3),
        decoration: BoxDecoration(
          color: tone.fill,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          text,
          maxLines: maxLines,
          softWrap: maxLines > 1,
          textAlign: maxLines > 1 ? TextAlign.center : null,
          overflow: TextOverflow.ellipsis,
          style: plainText(size, color: tone.ink, height: 1.15),
        ),
      );
}
