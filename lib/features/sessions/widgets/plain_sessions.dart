import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../helpers/session_words.dart';
import '../models/session_summary.dart';
import 'session_tap.dart';
import 'session_timeline.dart';

/// The page and the band that lifts the latest session off it.
@immutable
class PlainGround {
  final Color page;
  final Color band;

  const PlainGround(this.page, this.band);

  factory PlainGround.of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return scheme.brightness == Brightness.dark
        ? PlainGround(scheme.surfaceContainerLowest, scheme.surface)
        : PlainGround(scheme.surface, scheme.surfaceContainerLowest);
  }
}

/// The latest session: one chart row per room over a shared line of hours.
class PlainNight extends StatelessWidget {
  const PlainNight({
    super.key,
    required this.summary,
    required this.now,
    required this.onTap,
    this.padding = 20,
    this.headed = true,
  });

  /// With the day and the length above the chart.
  final bool headed;
  final SessionSummary summary;
  final DateTime now;
  final VoidCallback? onTap;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final length = summary.length;
    final charted = summary.recorded && summary.rooms.isNotEmpty;
    return SessionTap(
      label: spokenSession(summary, now: now),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        color: PlainGround.of(context).band,
        padding: EdgeInsets.fromLTRB(padding, 18, padding, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (headed) Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dayLabel(summary.from, now: now),
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontSize: 17)),
                    Text(rangeLabel(summary, now: now), style: soft),
                  ],
                ),
                if (length != null)
                  Text(
                    lengthLabel(length),
                    style: theme.textTheme.displaySmall?.copyWith(height: 1.1),
                  ),
              ],
            ),
            if (!charted)
              Text(sessionNote(summary).text, style: soft)
            else ...[
              for (final room in summary.rooms)
                _Room(room, running: summary.running),
              _Hours(summary, soft),
              if (summary.reopenedAt != null) Text(closedLegend, style: soft),
            ],
          ],
        ),
      ),
    );
  }
}

class _Room extends StatelessWidget {
  const _Room(this.room, {required this.running});

  final bool running;

  final RoomSummary room;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = context.statusColors;
    final quiet = theme.colorScheme.onSurfaceVariant;
    final note = roomNote(room, running: running);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(
              room.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
            ),
            Text(
              note.text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                color: note.trouble ? status.offline : quiet,
              ),
            ),
          ],
        ),
        ChartTimeline(
          room: room,
          live: status.live,
          dropped: status.offline,
          quiet: quiet,
          background: PlainGround.of(context).band,
        ),
      ],
    );
  }
}

class _Hours extends StatelessWidget {
  const _Hours(this.summary, this.style);

  final SessionSummary summary;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = AppTypography.tabular(style)?.copyWith(fontSize: 13);
    final scaler = MediaQuery.textScalerOf(context);
    final height = scaler.scale(18);
    return LayoutBuilder(builder: (context, box) {
      final slot = scaler.scale(56);
      final ticks = axisTicks(summary.from, summary.to,
          max: (box.maxWidth / slot).floor().clamp(0, 9));
      if (ticks.isEmpty) return const SizedBox.shrink();
      return SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final tick in ticks)
              Positioned(
                left: tick.position * box.maxWidth - slot / 2,
                width: slot,
                child: Align(
                  // The first and last hour stay inside the chart.
                  alignment: Alignment(
                    _inside(tick.position * box.maxWidth, slot, box.maxWidth),
                    0,
                  ),
                  child: Text(tick.label, maxLines: 1, style: text),
                ),
              ),
          ],
        ),
      );
    });
  }

  double _inside(double x, double slot, double width) {
    final half = slot / 2;
    if (x < half) return 1 - x / half;
    if (width - x < half) return (width - x) / half - 1;
    return 0;
  }
}

/// An earlier session, over a hairline.
class PlainSessionRow extends StatelessWidget {
  const PlainSessionRow({
    super.key,
    required this.summary,
    required this.now,
    required this.onTap,
    this.padding = 20,
  });

  final SessionSummary summary;
  final DateTime now;
  final VoidCallback onTap;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final big = hasBigText(context);
    final strong = theme.textTheme.titleMedium?.copyWith(fontSize: 17);
    final soft = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final note = sessionNote(summary);
    final length = summary.length;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Text(dayLabel(summary.from, now: now), style: strong),
        Text(
          note.text,
          maxLines: big ? 4 : 2,
          overflow: TextOverflow.ellipsis,
          style: note.trouble
              ? soft?.copyWith(color: context.statusColors.offline)
              : soft,
        ),
      ],
    );
    final times = Column(
      crossAxisAlignment:
          big ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        if (length != null) Text(lengthLabel(length), style: strong),
        Text(
          rangeLabel(summary, now: now),
          textAlign: big ? TextAlign.start : TextAlign.end,
          style: soft,
        ),
      ],
    );
    return SessionTap(
      label: spokenSession(summary, now: now),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: padding),
        padding: const EdgeInsets.symmetric(vertical: 10),
        constraints: const BoxConstraints(minHeight: 72),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: big
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [words, times],
              )
            : Row(
                spacing: 12,
                children: [
                  Expanded(child: words),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: times,
                  ),
                ],
              ),
      ),
    );
  }
}
