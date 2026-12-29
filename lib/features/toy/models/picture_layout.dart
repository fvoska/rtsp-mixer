import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../widgets/room_tag.dart';
import 'channel_contract.dart';

/// Sizes for a window of any shape: the picture as large as fits, the channel
/// beside it, or under it when the window is upright or square.
@immutable
class PictureLayout {
  const PictureLayout._({
    required this.upright,
    required this.frame,
    required this.channel,
    required this.tagsUnder,
  });

  /// Between everything on the screen, and around it.
  static const gap = 8.0;

  /// To the tags, which bring the rest of [gap] themselves.
  static const tagGap = gap - RoomTag.reach;

  /// The frame around the picture.
  static const border = 6.0;

  /// Below this the tags of other rooms have no space beside the zoom keys and
  /// move out from the picture.
  static const _tagsInside = 520.0;

  final bool upright;

  /// The picture with its frame.
  final Size frame;
  final Size channel;

  /// Height for tags under the picture, or under the channel when upright; 0
  /// when they lie over the picture.
  final double tagsUnder;

  factory PictureLayout.of(Size window, int others) {
    final w = window.width, h = window.height;
    final upright = w < h * 1.2;
    final channelWidth = math.min(w * 0.45, w < 1000 ? 152.0 : 178.0);
    final maxWidth = upright ? w : w - gap - channelWidth;
    final maxHeight = upright ? h - gap - kSlimChannelHeight : h;

    Size fit(double height) {
      final inner = math.max(
        0.0,
        math.min(maxWidth - 2 * border, (height - 2 * border) * 16 / 9),
      );
      return Size(inner + 2 * border, inner * 9 / 16 + 2 * border);
    }

    var frame = fit(maxHeight);
    var tagsUnder = 0.0;
    if (others > 0 && frame.width - 2 * border < _tagsInside) {
      // Two rows hold four rooms; more would cost too much of the picture.
      final rows = math.min(2, (others + 1) ~/ 2);
      frame = fit(maxHeight - tagGap - RoomTags.heightOf(rows));
      final free = maxHeight - frame.height - tagGap;
      tagsUnder = RoomTags.heightOf(math.min(others, RoomTags.rowsIn(free)));
    }
    return PictureLayout._(
      upright: upright,
      frame: frame,
      channel: upright
          ? Size(frame.width, kSlimChannelHeight)
          : Size(channelWidth, math.max(frame.height, math.min(h, 420))),
      tagsUnder: tagsUnder,
    );
  }
}
