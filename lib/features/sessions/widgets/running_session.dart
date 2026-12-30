import 'package:flutter/material.dart';

import '../../../core/theme/spacing.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../monitoring/helpers/session_status.dart';
import '../helpers/session_words.dart';
import '../models/session_summary.dart';
import 'live_uptime.dart';
import 'night_tape.dart';
import 'plain_sessions.dart';
import 'session_tap.dart';

/// "In progress" is reserved for a mix in which every room is live; anything
/// else says what is actually happening.
String runningLabel(SessionStatus status) =>
    status.isHealthy ? 'In progress' : sessionStatusLabel(status);

String _since(SessionSummary s, DateTime now) =>
    '${dayLabel(s.from, now: now)}, since ${clockLabel(s.from)}';

String _spoken(
        SessionSummary s, SessionStatus status, DateTime now, String? rooms) =>
    [
      runningLabel(status),
      _since(s, now),
      ?runningNote(s, healthy: status.isHealthy)?.text,
      ?rooms,
    ].join('. ');

/// The session that is running now, on the desk's display. Yellow when a room
/// needs attention, like everywhere else.
class ToyRunningSession extends StatelessWidget {
  const ToyRunningSession({
    super.key,
    required this.summary,
    required this.status,
    required this.now,
    required this.onTap,
    this.rooms,
    this.spokenRooms,
  });

  final SessionSummary summary;
  final SessionStatus status;
  final DateTime now;
  final VoidCallback? onTap;

  /// Goes below the words, from edge to edge; [spokenRooms] says the same to a
  /// screen reader.
  final Widget? rooms;
  final String? spokenRooms;

  /// What [rooms] lie on.
  static Color ground(BuildContext context, SessionStatus status) =>
      status.isHealthy ? context.toy.display : ToyColors.yellow;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    final healthy = status.isHealthy;
    final strong = healthy ? toy.displayInk : ToyColors.black;
    final soft = healthy ? toy.displaySoft : ToyColors.black;
    final note = runningNote(summary, healthy: healthy);
    return SessionTap(
      label: _spoken(summary, status, now, spokenRooms),
      onTap: onTap,
      radius: 18,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: ground(context, status),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Layout(
              head: Text(
                runningLabel(status),
                style: tapeText(21, strong, weight: FontWeight.w900, height: 1.2),
              ),
              since: Text(_since(summary, now), style: tapeText(15, soft)),
              note: note == null
                  ? null
                  : Text(
                      note.text,
                      style: tapeText(15, note.trouble ? strong : soft),
                    ),
              uptime: LiveUptime(
                startedAt: summary.from,
                style: tapeText(28, strong, weight: FontWeight.w900, height: 1.1),
              ),
              caption: Text('Uptime', style: tapeText(13, soft)),
            ),
            ?rooms,
          ],
        ),
      ),
    );
  }
}

/// The same between hairlines.
class PlainRunningSession extends StatelessWidget {
  const PlainRunningSession({
    super.key,
    required this.summary,
    required this.status,
    required this.now,
    required this.onTap,
    this.padding = 20,
    this.rooms,
    this.spokenRooms,
  });

  final SessionSummary summary;
  final SessionStatus status;
  final DateTime now;
  final VoidCallback? onTap;

  /// Goes below the words, from edge to edge; [spokenRooms] says the same to a
  /// screen reader.
  final Widget? rooms;
  final String? spokenRooms;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final note = runningNote(summary, healthy: status.isHealthy);
    return SessionTap(
      label: _spoken(summary, status, now, spokenRooms),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        color: PlainGround.of(context).page,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                  padding, 12, padding, rooms == null ? 16 : 12),
              child: _Layout(
                head: _Badge(status),
                since: Text(_since(summary, now), style: soft),
                note: note == null
                    ? null
                    : Text(
                        note.text,
                        style: note.trouble
                            ? soft?.copyWith(color: context.statusColors.offline)
                            : soft,
                      ),
                uptime: LiveUptime(
                  startedAt: summary.from,
                  style: theme.textTheme.headlineMedium?.copyWith(height: 1.1),
                ),
                caption: Text('Uptime', style: soft),
              ),
            ),
            ?rooms,
          ],
        ),
      ),
    );
  }
}

class _Layout extends StatelessWidget {
  const _Layout({
    required this.head,
    required this.since,
    required this.note,
    required this.uptime,
    required this.caption,
  });

  final Widget head;
  final Widget since;
  final Widget? note;
  final Widget uptime;
  final Widget caption;

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: head,
        ),
        since,
      ],
    );
    final big = hasBigText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        if (big) ...[
          words,
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [uptime, caption],
          ),
        ] else
          Row(
            spacing: 12,
            children: [
              Expanded(child: words),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [uptime, caption],
              ),
            ],
          ),
        ?note,
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.status);

  final SessionStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final healthy = status.isHealthy;
    final accent = sessionStatusColor(status, context.statusColors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: healthy
            ? theme.colorScheme.primaryContainer
            : accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Text(
        runningLabel(status),
        style: theme.textTheme.labelLarge?.copyWith(
          color: healthy ? theme.colorScheme.onPrimaryContainer : accent,
        ),
      ),
    );
  }
}
