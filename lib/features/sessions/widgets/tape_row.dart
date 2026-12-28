import 'package:flutter/material.dart';

import '../helpers/session_words.dart';
import '../models/session_summary.dart';
import 'night_tape.dart';
import 'session_tap.dart';
import 'tape_colors.dart';

/// An earlier night: the spine of its cassette.
class TapeRow extends StatelessWidget {
  const TapeRow({
    super.key,
    required this.summary,
    required this.plastics,
    required this.now,
    required this.onTap,
  });

  final SessionSummary summary;
  final TapePlastics plastics;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TapeColors.of(context, plastics);
    final outline = colors.outline;
    final note = sessionNote(summary);
    final length = summary.length;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(dayLabel(summary.from, now: now),
            style: tapeText(15, colors.ink, height: 1.2)),
        Text(
          note.text,
          maxLines: hasBigText(context) ? 4 : 2,
          overflow: TextOverflow.ellipsis,
          style: tapeText(13, note.trouble ? colors.trouble : colors.ink,
              weight: FontWeight.w700),
        ),
      ],
    );
    final time = Text(
      length == null ? '?' : lengthLabel(length),
      style: tapeText(18, colors.ink, weight: FontWeight.w900),
    );
    return SessionTap(
      label: spokenSession(summary, now: now),
      onTap: onTap,
      radius: 12,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.only(bottom: 5),
        decoration: BoxDecoration(
          color: colors.edge,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 61),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: colors.body,
            borderRadius: BorderRadius.circular(12),
            border: outline == null ? null : Border.all(color: outline),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 51),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: colors.label,
              borderRadius: BorderRadius.circular(7),
            ),
            child: hasBigText(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [words, time],
                  )
                : Row(
                    spacing: 10,
                    children: [Expanded(child: words), time],
                  ),
          ),
        ),
      ),
    );
  }
}
