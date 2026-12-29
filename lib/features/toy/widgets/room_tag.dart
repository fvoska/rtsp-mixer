import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/channel_dress.dart';
import '../models/channel_mood.dart';
import '../models/channel_palette.dart';

/// One of the rooms whose picture is not on screen.
typedef TaggedRoom = ({
  String id,
  String name,
  ToyPlastic plastic,
  ChannelMood mood,

  /// Goes to its picture. Null when it has no camera (a paired phone).
  VoidCallback? onTap,
});

/// No sound comes from this room, or its phone is running out.
bool roomNeedsHelp(ChannelMood mood) => mood.isGone || mood.lowBattery != null;

/// Loud and meant to be heard: a muted room does not light anything up.
bool roomIsLoud(ChannelMood mood) =>
    mood.isLive && !mood.muted && mood.sound == SoundWord.loud;

/// What a tag says after the name.
String roomTagWords(ChannelMood mood) {
  final words = mood.shortWords.toLowerCase();
  return !mood.isHushed || words == 'muted' ? words : 'muted, $words';
}

/// Makes a tag, [child], something to tap. Without [onTap] touches go to what
/// lies under it.
class TagKey extends StatelessWidget {
  const TagKey({
    super.key,
    required this.label,
    required this.radius,
    required this.highlight,
    required this.onTap,
    required this.child,
  });

  final String label;
  final double radius;

  /// Over the tag while it has the focus or is pressed.
  final Color highlight;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    final tag = Padding(
      padding: const EdgeInsets.symmetric(vertical: RoomTag.reach),
      child: onTap == null
          ? child
          : Stack(
              children: [
                child,
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(radius),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onTap,
                      focusColor: highlight,
                      splashColor: highlight,
                    ),
                  ),
                ),
              ],
            ),
    );
    return Semantics(
      container: true,
      label: label,
      button: onTap != null,
      onTap: onTap,
      onTapHint: onTap == null ? null : 'show its picture',
      excludeSemantics: true,
      child: onTap == null
          ? IgnorePointer(child: tag)
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: onTap,
              child: tag,
            ),
    );
  }
}

/// "Big kid room: loud", with a chip of that channel's plastic.
class RoomTag extends StatelessWidget {
  const RoomTag({
    super.key,
    required this.room,
    this.maxWidth = double.infinity,
  });

  static const height = 32.0;

  /// This much above and below a tag still belongs to it: 32 px are too little
  /// to hit half asleep.
  static const reach = 6.0;
  static const _pad = EdgeInsets.only(left: 9, right: 11);
  static const _chipSize = 14.0, _chipGap = 8.0, _radius = 9.0;

  final TaggedRoom room;
  final double maxWidth;

  /// Bright enough for the black of the tag.
  static final _chips = {
    ToyPlastic.tomato: const Color(0xFFD8442F),
    ToyPlastic.sunflower: const Color(0xFFE0A21B),
    ToyPlastic.tangerine: const Color(0xFFDB7124),
    ToyPlastic.pink: const Color(0xFFDB7A9F),
    ToyPlastic.grape: const Color(0xFF8B66B2),
    ToyPlastic.sky: const Color(0xFF4A95C4),
    ToyPlastic.leaf: const Color(0xFF4FA37E),
  };

  static Color _chip(ToyPlastic plastic) =>
      _chips[plastic] ?? ChannelPalette.of(plastic, ToyMode.night).light;

  @override
  Widget build(BuildContext context) {
    final help = roomNeedsHelp(room.mood), loud = roomIsLoud(room.mood);
    final words = roomTagWords(room.mood);
    final still = MediaQuery.disableAnimationsOf(context);
    final fade = still ? Duration.zero : const Duration(milliseconds: 300);
    final style = TextStyle(
      fontFamily: ToyTheme.family,
      fontSize: 14,
      height: 1,
      fontWeight: FontWeight.w800,
      color: help || loud ? ToyColors.black : ToyColors.cream,
    );
    return TagKey(
      label: '${room.name}: $words',
      radius: _radius,
      highlight: style.color!.withValues(alpha: 0.3),
      onTap: room.onTap,
      child: AnimatedContainer(
        duration: fade,
        height: height,
        constraints: BoxConstraints(maxWidth: math.max(0, maxWidth)),
        padding: _pad,
        decoration: BoxDecoration(
          color: help
              ? ToyColors.yellow
              : loud
                  ? ToyColors.cream
                  : ToyColors.black,
          borderRadius: BorderRadius.circular(_radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: _chipSize,
              height: _chipSize,
              decoration: BoxDecoration(
                color: _chip(room.plastic),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: _chipGap),
            // A long name gives way, never the state.
            Flexible(
              child: Text(
                room.name,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(
                  0,
                  maxWidth - _pad.horizontal - _chipSize - _chipGap,
                ),
              ),
              child: Text(
                ': $words',
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The tags of all other rooms, in as many rows as the space it is given has.
/// They stay when the keys fade: how the others are is why this picture can be
/// looked at in peace.
class RoomTags extends StatelessWidget {
  const RoomTags({
    super.key,
    required this.rooms,
    this.upwards = false,
  });

  static const _gap = 6.0;
  static const _row = RoomTag.height + 2 * RoomTag.reach;

  /// Room for [rows] of tags, with their reach.
  static double heightOf(int rows) => math.max(0, rows) * _row;

  /// How many rows fit into [height].
  static int rowsIn(double height) => math.max(0, (height / _row).floor());

  final List<TaggedRoom> rooms;

  /// Starts at the bottom left instead of the top left.
  final bool upwards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final rows = math.max(1, rowsIn(box.maxHeight));
          final columns = rooms.length > rows ? 2 : 1;
          // Whole pixels: a rounding error would push the second column down.
          final width =
              ((box.maxWidth - (columns - 1) * _gap) / columns).floorToDouble();
          return Align(
            alignment: upwards ? Alignment.bottomLeft : Alignment.topLeft,
            child: Wrap(
              spacing: _gap,
              verticalDirection:
                  upwards ? VerticalDirection.up : VerticalDirection.down,
              children: [
                for (final room in _fitting(rows * columns))
                  RoomTag(
                    key: ValueKey('tag-${room.id}'),
                    room: room,
                    maxWidth: width,
                  ),
              ],
            ),
          );
        },
      );

  /// Rooms keep their place, so a tag never moves under the eye. Only when
  /// there is no space for all do the quiet ones drop out.
  List<TaggedRoom> _fitting(int space) {
    if (rooms.length <= space) return rooms;
    bool help(TaggedRoom r) => roomNeedsHelp(r.mood);
    bool loud(TaggedRoom r) => !help(r) && roomIsLoud(r.mood);
    return [
      ...rooms.where(help),
      ...rooms.where(loud),
      ...rooms.where((r) => !help(r) && !loud(r)),
    ].take(space).toList();
  }
}
