import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/toy_theme.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../sessions/helpers/session_words.dart';
import '../../sessions/models/session_summary.dart';
import '../../sessions/widgets/name_tag.dart';
import '../../sessions/widgets/night_tape.dart';
import '../../sessions/widgets/no_sessions.dart';
import '../../sessions/widgets/plain_sessions.dart';
import '../../sessions/widgets/running_session.dart';
import '../../sessions/widgets/tape_colors.dart';
import '../../sessions/widgets/tape_row.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../helpers/session_status.dart';
import '../models/session.dart';
import '../providers/audio_player_provider.dart';
import '../providers/session_history_provider.dart';

/// `/sessions` tab: the running session (if any), the latest finished one
/// with a timeline per room, then up to 100 earlier ones. Tapping any of them
/// opens `/sessions/:id`.
///
/// The running session is labelled with live stream health via
/// [resolveSessionStatus]: "In progress" while a camera is reconnecting or
/// failed would be a lie the parent might sleep through.
class SessionsListScreen extends ConsumerWidget {
  const SessionsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toy =
        ref.watch(settingsProvider.select((s) => s.look)) == AppLook.toy;
    // Only the status: the player state itself changes with every meter tick.
    final status = ref.watch(audioPlayerProvider.select(resolveSessionStatus));
    final brightness = Theme.of(context).brightness;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: brightness,
        statusBarIconBrightness: brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: toy ? null : PlainGround.of(context).page,
        body: SafeArea(
          bottom: false,
          child: ref.watch(sessionHistoryProvider).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (history) => _Sessions(
                  history: history,
                  pieces: toy
                      ? _ToyPieces(context, ref, status)
                      : _PlainPieces(context, status),
                ),
              ),
        ),
      ),
    );
  }
}

/// What a look brings to the list.
abstract class _Pieces {
  _Pieces(this.context, this.status);

  final BuildContext context;
  final SessionStatus status;
  final now = DateTime.now();

  AppLook get look;

  /// Between the edge of the screen and the header's words.
  double get margin;

  /// Between the edge of the screen and a session; a plain one brings its own
  /// margin, so that its ground can run on.
  double get inset;
  double get rowGap;

  /// Of the rooms on a card, by camera id; empty for as they were started.
  List<String> get order => const [];

  Widget header(String? count);
  Widget running(Session session);
  Widget latest(Session session);
  Widget earlier(Session session);

  SessionSummary summary(Session session, {bool running = false}) =>
      summarizeSession(session, running: running, now: now, order: order);

  VoidCallback open(Session session) =>
      () => context.push('/sessions/${session.id}');
}

class _ToyPieces extends _Pieces {
  _ToyPieces(super.context, WidgetRef ref, super.status)
      : dresses = ref.watchDresses(),
        order = ref.watch(roomOrderProvider);

  final Map<String, ChannelDress> dresses;

  @override
  final List<String> order;

  @override
  AppLook get look => AppLook.toy;
  @override
  double get margin => 18;
  @override
  double get inset => 12;
  @override
  double get rowGap => 5;

  @override
  Widget header(String? count) => _Header(
        title: 'Sessions',
        count: count,
        titleStyle: tapeText(34, context.toy.ink,
            weight: FontWeight.w900, height: 1.05),
        countStyle: tapeText(15, context.toy.ink, height: 1.4),
      );

  @override
  Widget running(Session session) {
    final summary = this.summary(session, running: true);
    final rooms = summary.rooms;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ToyRunningSession(
        summary: summary,
        status: status,
        now: now,
        onTap: open(session),
        rooms: rooms.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 7),
                child: NameTags(
                  rooms: rooms,
                  plastics: TapePlastics.of(session, dresses),
                  on: ToyRunningSession.ground(context, status),
                ),
              ),
        spokenRooms: rooms.isEmpty
            ? null
            : [for (final room in rooms) room.name].join(', '),
      ),
    );
  }

  @override
  Widget latest(Session session) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: NightTape(
          summary: summary(session),
          plastics: TapePlastics.of(session, dresses),
          now: now,
          onTap: open(session),
        ),
      );

  @override
  Widget earlier(Session session) => TapeRow(
        summary: summary(session),
        plastics: TapePlastics.of(session, dresses),
        now: now,
        onTap: open(session),
      );
}

class _PlainPieces extends _Pieces {
  _PlainPieces(super.context, super.status);

  @override
  AppLook get look => AppLook.plain;
  @override
  double get margin => 20;
  @override
  double get inset => 0;
  @override
  double get rowGap => 0;

  @override
  Widget header(String? count) {
    final theme = Theme.of(context);
    return _Header(
      title: 'Sessions',
      count: count,
      titleStyle: theme.textTheme.headlineSmall,
      countStyle: theme.textTheme.bodyMedium
          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
  }

  @override
  Widget running(Session session) => PlainRunningSession(
        summary: summary(session, running: true),
        status: status,
        now: now,
        onTap: open(session),
      );

  @override
  Widget latest(Session session) => PlainNight(
        summary: summary(session),
        now: now,
        onTap: open(session),
      );

  @override
  Widget earlier(Session session) => PlainSessionRow(
        summary: summary(session),
        now: now,
        onTap: open(session),
      );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.count,
    required this.titleStyle,
    required this.countStyle,
  });

  final String title;
  final String? count;
  final TextStyle? titleStyle;
  final TextStyle? countStyle;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: Semantics(
                header: true,
                child: Text(title, style: titleStyle),
              ),
            ),
            if (count case final count?) Text(count, style: countStyle),
          ],
        ),
      );
}

/// One column on a phone; on a wide screen the running and the latest session
/// stay put beside the earlier ones.
class _Sessions extends StatelessWidget {
  const _Sessions({required this.history, required this.pieces});

  final SessionHistory history;
  final _Pieces pieces;

  static const _twoColumns = 720.0;
  static const _columnWidth = 560.0;
  static const _pageWidth = 1080.0;

  @override
  Widget build(BuildContext context) {
    final current = history.current;
    final latest = history.past.firstOrNull;
    final earlier = history.past.skip(1).toList();
    final header = Padding(
      padding: EdgeInsets.fromLTRB(pieces.margin, 12, pieces.margin, 12),
      child: pieces.header(monthLabel(
        [?current, ...history.past],
        now: pieces.now,
      )),
    );
    Widget inset(Widget child, {double bottom = 0}) => Padding(
          padding:
              EdgeInsets.fromLTRB(pieces.inset, 0, pieces.inset, bottom),
          child: child,
        );
    final top = [
      if (current != null) inset(pieces.running(current)),
      if (latest != null) inset(pieces.latest(latest)),
    ];
    Widget row(int i) =>
        inset(pieces.earlier(earlier[i]), bottom: pieces.rowGap);

    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      if (top.isEmpty) {
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(child: header),
          SliverFillRemaining(
            hasScrollBody: false,
            child: NoSessions(look: pieces.look),
          ),
        ]);
      }
      if (width >= _twoColumns && earlier.isNotEmpty) {
        final side = math.max(0.0, (width - _pageWidth) / 2);
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.only(bottom: 16),
                        children: top,
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: earlier.length,
                        itemBuilder: (_, i) => row(i),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }
      final side = math.max(0.0, (width - _columnWidth) / 2);
      final fixed = [header, ...top];
      return ListView.builder(
        padding: EdgeInsets.fromLTRB(side, 0, side, 16),
        itemCount: fixed.length + earlier.length,
        itemBuilder: (_, i) =>
            i < fixed.length ? fixed[i] : row(i - fixed.length),
      );
    });
  }
}
