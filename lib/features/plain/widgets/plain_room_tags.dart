import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../toy/widgets/room_tag.dart';
import '../models/plain_words.dart';
import 'plain_label.dart';
import 'plain_text.dart';

/// "Big kid room: loud".
class PlainRoomTag extends StatelessWidget {
  const PlainRoomTag({
    super.key,
    required this.room,
    required this.shown,
    this.maxWidth = double.infinity,
  });

  static const _pad = 10.0;

  final TaggedRoom room;

  /// Whether an ordinary tag shows. One with something to tell always does.
  final bool shown;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final name = plainRoomName(room.name), words = roomTagWords(room.mood);
    final tone = PlainTone.of(room.mood);
    final style = plainText(14, color: tone.ink, height: 1);
    return AnimatedOpacity(
      opacity: shown || tone != PlainTone.ordinary ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      child: Semantics(
        container: true,
        label: '$name: $words',
        excludeSemantics: true,
        child: Container(
          height: RoomTag.height,
          constraints: BoxConstraints(maxWidth: math.max(0, maxWidth)),
          padding: const EdgeInsets.symmetric(horizontal: _pad),
          decoration: BoxDecoration(
            color: tone.fill,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // A long name gives way, never the state.
              Flexible(
                child: Text(name,
                    style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: math.max(0, maxWidth - 2 * _pad)),
                child: Text(': $words',
                    style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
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
class PlainRoomTags extends StatelessWidget {
  const PlainRoomTags({
    super.key,
    required this.rooms,
    required this.shown,
    this.upwards = false,
  });

  static const _gap = 6.0;

  final List<TaggedRoom> rooms;
  final bool shown;

  /// Starts at the bottom left instead of the top left.
  final bool upwards;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: LayoutBuilder(builder: (context, box) {
          final rows = math.max(1, RoomTags.rowsIn(box.maxHeight));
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
                  PlainRoomTag(
                    key: ValueKey('tag-${room.id}'),
                    room: room,
                    shown: shown,
                    maxWidth: width,
                  ),
              ],
            ),
          );
        }),
      );

  /// Rooms keep their place, so a tag never moves under the eye. Only when
  /// there is no space for all do the quiet ones drop out.
  List<TaggedRoom> _fitting(int space) {
    if (rooms.length <= space) return rooms;
    int rank(TaggedRoom room) => roomNeedsHelp(room.mood)
        ? 0
        : roomIsLoud(room.mood)
            ? 1
            : 2;
    return [
      for (final r in [0, 1, 2]) ...rooms.where((room) => rank(room) == r),
    ].take(space).toList();
  }
}
