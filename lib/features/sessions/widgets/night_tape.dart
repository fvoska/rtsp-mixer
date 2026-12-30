import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../toy/models/channel_dress.dart';
import '../helpers/session_words.dart';
import '../models/session_summary.dart';
import 'cassette_painter.dart';
import 'name_tag.dart';
import 'session_tap.dart';
import 'session_timeline.dart';
import 'tape_colors.dart';

TextStyle tapeText(double size, Color color,
        {FontWeight weight = FontWeight.w800, double height = 1.25}) =>
    TextStyle(
      fontFamily: ToyTheme.family,
      fontSize: size,
      height: height,
      fontWeight: weight,
      color: color,
    );

/// The latest night: its cassette, and under it the tape of every room.
class NightTape extends StatelessWidget {
  const NightTape({
    super.key,
    required this.summary,
    required this.plastics,
    required this.now,
    required this.onTap,
  });

  final SessionSummary summary;
  final TapePlastics plastics;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SessionTap(
        label: spokenSession(summary, now: now),
        onTap: onTap,
        radius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Cassette(
              summary,
              TapeColors.of(context, plastics.ofRooms(summary.rooms)),
              now,
            ),
            const SizedBox(height: 10),
            TapeRooms(summary: summary, plastics: plastics, now: now),
          ],
        ),
      );
}

class _Cassette extends StatelessWidget {
  const _Cassette(this.summary, this.colors, this.now);

  final SessionSummary summary;
  final TapeColors colors;
  final DateTime now;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: CassettePainter.grid.aspectRatio,
        child: LayoutBuilder(builder: (context, box) {
          final s = box.maxWidth / CassettePainter.grid.width;
          final length = summary.length;
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: CassettePainter(colors)),
              ),
              // The label has room for one size of text; larger settings are
              // served by [TapeRooms].
              Positioned(
                left: 40 * s,
                right: 40 * s,
                top: 24 * s,
                height: 64 * s,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dayLabel(summary.from, now: now),
                                style: tapeText(22 * s, colors.ink,
                                    weight: FontWeight.w900, height: 1.15),
                              ),
                              Text(
                                rangeLabel(summary, now: now),
                                style: tapeText(15 * s, colors.ink),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (length != null) ...[
                        SizedBox(width: 12 * s),
                        Text(
                          lengthLabel(length),
                          style: tapeText(28 * s, colors.ink,
                              weight: FontWeight.w900, height: 1.1),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      );
}

/// The tape of every room, on the display.
class TapeRooms extends StatelessWidget {
  const TapeRooms({
    super.key,
    required this.summary,
    required this.plastics,
    required this.now,
  });

  final SessionSummary summary;
  final TapePlastics plastics;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    final soft = tapeText(15, toy.displaySoft);
    final length = summary.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: toy.display,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          if (hasBigText(context))
            Text(
              [
                dayLabel(summary.from, now: now),
                rangeLabel(summary, now: now),
                if (length != null) lengthLabel(length),
              ].join(', '),
              style: soft,
            ),
          if (!summary.recorded || summary.rooms.isEmpty) ...[
            if (summary.rooms.isNotEmpty)
              NameTags(
                  rooms: summary.rooms, plastics: plastics, on: toy.display),
            Text(sessionNote(summary).text, style: soft),
          ] else ...[
            for (final room in summary.rooms)
              _Room(room, plastics[room.id], soft, running: summary.running),
            if (summary.reopenedAt != null)
              Text(closedLegend, style: soft.copyWith(fontSize: 13)),
          ],
        ],
      ),
    );
  }
}

class _Room extends StatelessWidget {
  const _Room(this.room, this.plastic, this.style, {required this.running});

  final bool running;

  final RoomSummary room;
  final ToyPlastic plastic;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final note = roomNote(room, running: running);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 5,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 3,
          children: [
            NameTag(room.name,
                plastic: plastic,
                on: context.toy.display,
                size: 15,
                maxLines: 2),
            Text(
              note.text,
              style: note.trouble
                  ? style.copyWith(color: context.toy.displayInk)
                  : style,
            ),
          ],
        ),
        TapeTimeline(room: room),
      ],
    );
  }
}
