import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../sessions/models/session_summary.dart';
import '../../sessions/widgets/night_tape.dart';
import '../../sessions/widgets/plain_sessions.dart';
import '../../sessions/widgets/running_session.dart';
import '../../sessions/widgets/session_tap.dart';
import '../../sessions/widgets/tape_colors.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../helpers/session_status.dart';
import '../models/health_event.dart';
import '../models/session.dart';
import '../providers/audio_player_provider.dart';

/// One session in full (MNTR-01): the same picture of the night as in the
/// Sessions tab, and under it everything that was written down.
class HealthSummaryScreen extends ConsumerWidget {
  const HealthSummaryScreen({
    super.key,
    required this.session,
    this.running = false,
  });

  final Session session;

  /// The session that is going on now. One that was never closed has no end
  /// either, so its missing end does not tell.
  final bool running;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final summary = summarizeSession(
      session,
      running: running,
      now: now,
      order: context.isToy ? ref.watch(roomOrderProvider) : const [],
    );
    final events = session.events.reversed.toList();
    return LookPage.filled(
      title: 'Session',
      maxWidth: 640,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: context.isToy
                ? _toyNight(ref, summary, now)
                : _plainNight(ref, summary, now),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'What happened',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 20,
                          fontWeight: context.isToy ? FontWeight.w900 : null),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        context.push('/sessions/${session.id}/log'),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Full log'),
                  ),
                ],
              ),
            ),
          ),
          if (events.isEmpty)
            const SliverToBoxAdapter(
              child: LookText('Nothing was written down, so nobody can tell '
                  'how this session went.'),
            )
          else
            SliverList.separated(
              itemCount: events.length,
              itemBuilder: (_, i) => _EventRow(event: events[i]),
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, indent: 20, endIndent: 20),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  SessionStatus _status(WidgetRef ref) =>
      ref.watch(audioPlayerProvider.select(resolveSessionStatus));

  Widget _toyNight(WidgetRef ref, SessionSummary summary, DateTime now) {
    final plastics = TapePlastics.of(session, ref.watchDresses());
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: running
            ? Column(
                spacing: 10,
                children: [
                  ToyRunningSession(
                    summary: summary,
                    status: _status(ref),
                    now: now,
                    onTap: null,
                  ),
                  TapeRooms(
                      summary: summary, plastics: plastics, now: now),
                ],
              )
            : NightTape(
                summary: summary,
                plastics: plastics,
                now: now,
                onTap: null,
              ),
      );
  }

  Widget _plainNight(WidgetRef ref, SessionSummary summary, DateTime now) =>
      Column(
        children: [
          if (running)
            PlainRunningSession(
              summary: summary,
              status: _status(ref),
              now: now,
              onTap: null,
            ),
          // The running session has said since when and for how long.
          PlainNight(
            summary: summary,
            now: now,
            onTap: null,
            headed: !running,
          ),
        ],
      );
}

/// `02:14:00  Nursery: connection lost`, and the technical detail below it.
class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final HealthEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = context.isToy;
    final words = eventWords(event.type);
    final room = event.cameraName?.trim() ?? '';
    final detail = event.detail?.trim() ?? '';
    final strong = theme.textTheme.titleSmall?.copyWith(
        fontSize: 16,
        height: 1.3,
        color: toy ? context.toy.ink : theme.colorScheme.onSurface);
    final soft = lookSoft(context)?.copyWith(fontSize: 14);
    final time = Text(
      _clock(event.timestamp),
      style: toy
          ? soft?.copyWith(
              fontSize: 15, fontFeatures: const [FontFeature.tabularFigures()])
          : AppTypography.tabular(soft),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(room.isEmpty ? words.text : '$room: ${words.inline}',
            style: strong),
        if (detail.isNotEmpty) Text(detail, style: soft),
      ],
    );
    final icon = Icon(
      words.icon,
      size: 22,
      color: switch (words.kind) {
        EventKind.good => context.statusColors.live,
        EventKind.bad => context.statusColors.offline,
        EventKind.busy => context.statusColors.warning,
        EventKind.neutral => soft?.color,
      },
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            icon,
            const SizedBox(width: 12),
            if (hasBigText(context))
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [time, text],
                ),
              )
            else ...[
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(82),
                child: time,
              ),
              Expanded(child: text),
            ],
          ],
        ),
      ),
    );
  }

  static String _clock(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}

enum EventKind { good, bad, busy, neutral }

/// What an event means to someone who was asleep. [text] stands alone,
/// [inline] follows the name of a room.
({String text, String inline, IconData icon, EventKind kind}) eventWords(
    HealthEventType type) {
  final (text, icon, kind) = switch (type) {
    HealthEventType.monitoringStarted => (
        'Started listening',
        Icons.play_circle_outline_rounded,
        EventKind.good
      ),
    HealthEventType.monitoringStopped => (
        'Stopped',
        Icons.stop_circle_outlined,
        EventKind.neutral
      ),
    HealthEventType.streamStarted => (
        'Connected',
        Icons.check_circle_outline_rounded,
        EventKind.good
      ),
    HealthEventType.streamError => (
        'Connection lost',
        Icons.error_outline_rounded,
        EventKind.bad
      ),
    HealthEventType.reconnectAttempt => (
        'Trying again',
        Icons.refresh_rounded,
        EventKind.busy
      ),
    HealthEventType.reconnectSuccess => (
        'Back again',
        Icons.check_circle_outline_rounded,
        EventKind.good
      ),
    HealthEventType.zombieDetected => (
        'Connected, but no sound came',
        Icons.warning_amber_rounded,
        EventKind.bad
      ),
    HealthEventType.wifiDropped => (
        'WiFi lost',
        Icons.wifi_off_rounded,
        EventKind.busy
      ),
    HealthEventType.wifiReconnected => (
        'WiFi back',
        Icons.wifi_rounded,
        EventKind.good
      ),
    HealthEventType.alertFired => (
        'Alert sent after 5 minutes without sound',
        Icons.notifications_active_outlined,
        EventKind.busy
      ),
    HealthEventType.driftResync => (
        'Fell behind, caught up with live',
        Icons.fast_forward_rounded,
        EventKind.busy
      ),
  };
  return (
    text: text,
    inline: text.startsWith('WiFi')
        ? text
        : text[0].toLowerCase() + text.substring(1),
    icon: icon,
    kind: kind,
  );
}
