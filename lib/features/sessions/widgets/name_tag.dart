import 'package:flutter/material.dart';

import '../../../core/theme/oklch.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../models/session_summary.dart';
import 'night_tape.dart';
import 'tape_colors.dart';

/// The name of a room on a piece of its plastic.
class NameTag extends StatelessWidget {
  const NameTag(
    this.name, {
    super.key,
    required this.plastic,
    required this.on,
    this.size = 13,
    this.maxLines = 1,
  });

  final String name;
  final ToyPlastic plastic;

  /// What the tag lies on.
  final Color on;
  final double size;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final mode = ToyMode.of(context);
    final palette = ChannelPalette.of(plastic, mode);
    final rim = mode == ToyMode.oled
        ? tapeFill(plastic, mode)
        // Pale plastic on a pale label, or yellow on the yellow display.
        : colorDistance(palette.base, on) < 0.08
            ? palette.dark
            : palette.base;
    final corners = BorderRadius.circular(8);
    return DecoratedBox(
      decoration: BoxDecoration(color: palette.dark, borderRadius: corners),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2.5),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.base,
            borderRadius: corners,
            border: Border.all(color: rim, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(
              name,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: tapeText(size, palette.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tag for every room of a session, in as many lines as they need.
class NameTags extends StatelessWidget {
  const NameTags({
    super.key,
    required this.rooms,
    required this.plastics,
    required this.on,
  });

  final List<RoomSummary> rooms;
  final TapePlastics plastics;
  final Color on;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 5,
        runSpacing: 4,
        children: [
          for (final room in rooms)
            NameTag(room.name, plastic: plastics[room.id], on: on),
        ],
      );
}
