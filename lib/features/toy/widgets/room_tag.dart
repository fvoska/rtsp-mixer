import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/channel_dress.dart';
import '../models/channel_mood.dart';

/// One of the rooms whose picture is not on screen.
typedef TaggedRoom = ({
  String id,
  String name,
  ToyPlastic plastic,
  ChannelMood mood,
});

/// No sound comes from this room, or its phone is running out.
bool roomNeedsHelp(ChannelMood mood) => mood.isGone || mood.lowBattery != null;

/// Loud and meant to be heard: a muted room does not light anything up.
bool roomIsLoud(ChannelMood mood) =>
    mood.isLive && !mood.muted && mood.sound == SoundWord.loud;

/// What a tag says after the name.
String roomTagWords(ChannelMood mood) {
  final words = mood.shortWords.toLowerCase();
  if (!mood.isHushed) return words;
  // While the meter rests nobody knows how loud the room is.
  return mood.resting && mood.lowBattery == null ? 'muted' : 'muted, $words';
}

/// "Big kid room: loud", with a chip of that channel's plastic.
class RoomTag extends StatelessWidget {
  const RoomTag({
    super.key,
    required this.room,
    required this.shown,
    this.maxWidth = double.infinity,
  });

  static const height = 32.0;
  static const _pad = EdgeInsets.only(left: 9, right: 11);
  static const _chipSize = 14.0, _chipGap = 8.0;

  final TaggedRoom room;

  /// Whether an ordinary tag shows. One with something to tell always does.
  final bool shown;
  final double maxWidth;

  static Color _chip(ToyPlastic plastic) => switch (plastic) {
        ToyPlastic.tomato => const Color(0xFFD8442F),
        ToyPlastic.sunflower => const Color(0xFFE0A21B),
        ToyPlastic.tangerine => const Color(0xFFDB7124),
        ToyPlastic.pink => const Color(0xFFDB7A9F),
        ToyPlastic.grape => const Color(0xFF8B66B2),
        ToyPlastic.sky => const Color(0xFF4A95C4),
        ToyPlastic.leaf => const Color(0xFF4FA37E),
        ToyPlastic.cream => const Color(0xFFE9DCBE),
      };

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
    return AnimatedOpacity(
      opacity: shown || help || loud ? 1 : 0,
      duration: fade,
      child: Semantics(
        container: true,
        label: '${room.name}: $words',
        excludeSemantics: true,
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
            borderRadius: BorderRadius.circular(9),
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
      ),
    );
  }
}

/// The tags of all other rooms, in as many rows as the space it is given has.
/// Never takes a touch.
class RoomTags extends StatelessWidget {
  const RoomTags({
    super.key,
    required this.rooms,
    required this.shown,
    this.upwards = false,
  });

  static const _gap = 6.0;

  /// Room for [rows] of tags.
  static double heightOf(int rows) =>
      math.max(0, rows * (RoomTag.height + _gap) - _gap);

  /// How many rows fit into [height].
  static int rowsIn(double height) =>
      math.max(0, ((height + _gap) / (RoomTag.height + _gap)).floor());

  final List<TaggedRoom> rooms;
  final bool shown;

  /// Starts at the bottom left instead of the top left.
  final bool upwards;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: LayoutBuilder(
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
                runSpacing: _gap,
                verticalDirection:
                    upwards ? VerticalDirection.up : VerticalDirection.down,
                children: [
                  for (final room in _fitting(rows * columns))
                    RoomTag(
                      key: ValueKey('tag-${room.id}'),
                      room: room,
                      shown: shown,
                      maxWidth: width,
                    ),
                ],
              ),
            );
          },
        ),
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
