import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/widgets/look_page.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_subtitle.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/models/room_group.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/camera_state.dart';
import '../../monitoring/helpers/session_status.dart';
import '../../monitoring/models/session.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/media_volume_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../../onboarding/services/setup_permissions.dart';
import '../../onboarding/widgets/setup_controls.dart';
import '../../onboarding/widgets/setup_style.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../../sessions/helpers/session_words.dart';
import '../../sessions/models/session_summary.dart';
import '../../sessions/widgets/running_session.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../providers/landing_checks.dart';
import '../widgets/running_rooms.dart';

/// What the page says at [now], in the time of the phone.
String landingGreeting(DateTime now) => switch (now.hour) {
      >= 5 && < 12 => 'Good morning',
      >= 12 && < 17 => 'Ready for nap time?',
      _ => 'Ready for tonight?',
    };

/// The first tab: what this phone does tonight, one tap away, and what stands
/// in the way of a good night.
///
/// It opens things but starts nothing, and never changes which rooms are on
/// while a session runs.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen>
    with WidgetsBindingObserver {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The tab stays alive behind the others; only its ticker stops.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown && !_shown) Future.microtask(_look);
    _shown = shown;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _shown) _look();
  }

  void _look() {
    if (!mounted) return;
    // The greeting goes with the time of day.
    setState(() {});
    try {
      ref.invalidate(thisPhoneProvider);
      ref.read(mediaVolumeProvider.notifier).refresh();
      if (!_listening) ref.invalidate(pairedPhonesProvider);
    } catch (e) {
      appLog('LANDING', 'Not checked again (continuing): $e');
    }
  }

  /// Also while a session of last time is about to come back.
  bool get _listening =>
      ref.read(sessionHistoryProvider).value?.current != null ||
      (ref.read(authNotifierProvider).value?.resumeMonitoring ?? false);

  Future<void> _listenTo(RoomGroup group) async {
    if (!_listening) {
      try {
        await ref.read(cameraNotifierProvider.notifier).chooseGroup(group);
      } catch (e) {
        appLog('LANDING', 'Rooms not switched (continuing): $e');
      }
    }
    if (mounted) context.go('/monitoring');
  }

  /// The rooms that were on stay those of their group: a phone that is paired
  /// here is meant instead of them, not on top.
  Future<void> _pairPhone() async {
    final cameras = ref.read(cameraNotifierProvider.notifier);
    if (!_listening) await cameras.rememberRooms();
    if (!mounted) return;
    await context.push('/pair');
    if (!mounted || _listening) return;
    final state = ref.read(cameraNotifierProvider).value;
    if (state == null || !state.hasPeerCameras) return;
    await cameras.chooseGroup(RoomGroup.phones, remember: false);
    if (mounted) context.go('/monitoring');
  }

  Future<void> _ask(Future<bool> Function() permission) async {
    await permission();
    if (mounted) ref.invalidate(thisPhoneProvider);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(sessionHistoryProvider).value;
    final resuming = ref.watch(authNotifierProvider
        .select((a) => a.value?.resumeMonitoring ?? false));
    final running = history?.current;
    final last = history?.past.firstOrNull;
    final idle = running == null && !resuming;
    return LookPage(
      // The name of the app. The tab says Home, the settings landing page.
      title: 'Roomtone',
      children: [
        if (idle) LookText(landingGreeting(DateTime.now())),
        if (running != null)
          _Running(session: running)
        else if (resuming)
          LookGroup(children: [
            LookLink(
              icon: Icons.graphic_eq_rounded,
              title: 'Connecting to your rooms',
              onTap: () => context.go('/monitoring'),
            ),
          ]),
        _Ways(
          listening: !idle,
          onListen: _listenTo,
          onPair: _pairPhone,
        ),
        _Warnings(onAsk: _ask),
        if (last != null) _LastSession(last),
      ],
    );
  }
}

/// The session that runs now, as its tab shows it, with what goes on in every
/// room.
class _Running extends ConsumerWidget {
  const _Running({required this.session});

  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(audioPlayerProvider.select(resolveSessionStatus));
    final now = DateTime.now();
    final summary = summarizeSession(session, running: true, now: now);
    final spoken = watchSpokenRooms(ref);
    final rooms = RunningRooms(alert: !status.isHealthy);
    void open() => context.go('/monitoring');
    return context.isToy
        ? LookInset(
            child: ToyRunningSession(
              summary: summary,
              status: status,
              now: now,
              onTap: open,
              rooms: rooms,
              spokenRooms: spoken,
            ),
          )
        : Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: PlainRunningSession(
              summary: summary,
              status: status,
              now: now,
              onTap: open,
              rooms: rooms,
              spokenRooms: spoken,
            ),
          );
  }
}

/// The two ways to listen, and being the microphone.
class _Ways extends ConsumerWidget {
  const _Ways({
    required this.listening,
    required this.onListen,
    required this.onPair,
  });

  /// A session runs: its rooms are not up for a choice.
  final bool listening;
  final Future<void> Function(RoomGroup) onListen;
  final Future<void> Function() onPair;

  static String _names(CameraState state, RoomGroup group) {
    final on = state.roomsOf(group);
    return [
      for (final c in state.cameras) if (on.contains(c.id)) cameraName(c),
    ].join(', ');
  }

  static String _cameraLine(CameraState? state) {
    if (state == null) return 'Looking for your cameras';
    if (state.cameras.every((c) => c.isPeer)) return 'None added yet';
    final names = _names(state, RoomGroup.cameras);
    return names.isEmpty ? 'Choose the rooms to listen to' : names;
  }

  static String _phoneLine(
      CameraState? state, AsyncValue<Map<String, PairedPhone>> checked) {
    final phones = <ProtectCamera>[
      for (final c in state?.cameras ?? const <ProtectCamera>[])
        if (c.isPeer) c,
    ];
    if (phones.isEmpty) return 'Pair a phone, at home or on the road';
    final on = state!.roomsOf(RoomGroup.phones);
    return [
      for (final c in phones)
        if (on.contains(c.id))
          switch (checked.value?[c.id]) {
            null => cameraName(c),
            PairedPhone(answers: false) => '${cameraName(c)} does not answer',
            PairedPhone(:final battery?) =>
              '${cameraName(c)}, battery ${battery.label}',
            _ => '${cameraName(c)} is ready',
          },
    ].join('\n');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = SetupStyle.watch(context, ref);
    final host = ref.watch(peerHostProvider.select((h) =>
        (sharing: h.isRunning, name: h.name, listeners: h.listeners)));
    final cameras = ref.watch(cameraNotifierProvider);
    final phones = listening
        ? const AsyncValue<Map<String, PairedPhone>>.loading()
        : ref.watch(pairedPhonesProvider);
    final state = cameras.value;
    return Padding(
      padding: EdgeInsets.fromLTRB(style.rowInset, 0, style.rowInset, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!listening) ...[
            _Way(
              style: style,
              place: 0,
              icon: Icons.videocam_outlined,
              title: 'Home cameras',
              line: _cameraLine(cameras.hasError ? const CameraState() : state),
              onPressed: () => onListen(RoomGroup.cameras),
            ),
            _Way(
              style: style,
              place: 2,
              icon: Icons.smartphone_outlined,
              title: 'Paired phones',
              line: _phoneLine(state, phones),
              onPressed: () => state?.hasPeerCameras ?? false
                  ? onListen(RoomGroup.phones)
                  : onPair(),
            ),
          ],
          _Way(
            style: style,
            place: 3,
            icon: host.sharing ? Icons.mic_rounded : Icons.mic_none_rounded,
            title: 'Use this phone as the microphone',
            line: !host.sharing
                ? 'Leave it here and listen from another'
                : 'Sharing now as “${host.name}”, '
                    '${switch (host.listeners) {
                    0 => 'nobody listening yet',
                    1 => '1 phone listening',
                    final n => '$n phones listening',
                  }}',
            onPressed: () => context.go('/landing/microphone'),
          ),
        ],
      ),
    );
  }
}

class _Way extends StatelessWidget {
  const _Way({
    required this.style,
    required this.place,
    required this.icon,
    required this.title,
    required this.line,
    required this.onPressed,
  });

  final SetupStyle style;

  /// Picks the plastic, as in the setup.
  final int place;
  final IconData icon;
  final String title;
  final String line;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final plastic = ChannelPalette.of(
        ChannelDress.defaultFor(place).plastic, ToyMode.of(context));
    final ink = style.isToy ? plastic.ink : style.ink;
    return SetupRow(
      style: style,
      color: plastic.base,
      edge: plastic.dark,
      minHeight: 92,
      onPressed: onPressed,
      child: Row(
        children: [
          Icon(icon, size: 34, color: ink),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: style.label(18, color: ink)),
                const SizedBox(height: 2),
                Text(
                  line,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: style.body(15, color: ink, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What could spoil the night. Nothing at all when nothing could.
class _Warnings extends ConsumerWidget {
  const _Warnings({required this.onAsk});

  final Future<void> Function(Future<bool> Function()) onAsk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.watch(thisPhoneProvider).value ?? const ThisPhone();
    final volume = ref.watch(lowVolumeProvider);
    final permissions = ref.read(setupPermissionsProvider);
    final battery = phone.battery;
    final rows = [
      if (volume != null)
        LookLink(
          icon: Icons.volume_down_rounded,
          title: 'Volume is low',
          subtitle: 'This phone is at ${(volume * 100).round()}%. Tap to turn '
              'it up.',
          trailing: null,
          onTap: () => ref.read(mediaVolumeSourceProvider).show(),
        ),
      if (battery != null && !battery.plugged)
        LookLine(
          'Not charging, battery at ${battery.percent}%',
          icon: Icons.power_off_outlined,
        ),
      if (!phone.notificationsAllowed)
        LookLink(
          icon: Icons.notifications_off_outlined,
          title: 'Notifications are off',
          subtitle: 'Nobody would tell you when a room drops. Tap to allow '
              'them.',
          onTap: () => onAsk(permissions.askNotifications),
        ),
      if (!phone.mayRunAllNight)
        LookLink(
          icon: Icons.battery_alert_outlined,
          title: 'Android may stop Roomtone',
          subtitle: 'Its battery optimisation can end the sound while the '
              'screen is off. Tap to make an exception.',
          onTap: () => onAsk(permissions.askBattery),
        ),
      if (phone.onMobileData)
        LookLink(
          icon: Icons.signal_cellular_alt_rounded,
          title: 'On mobile data',
          subtitle: 'A paired phone takes about 100 MB an hour. Home cameras '
              'and phones need a VPN from here. Tap for how that works.',
          onTap: () => context.push('/help?topic=away'),
        ),
    ];
    return rows.isEmpty
        ? const SizedBox.shrink()
        : LookGroup(title: 'Before you go to sleep', children: rows);
  }
}

class _LastSession extends StatelessWidget {
  const _LastSession(this.session);

  final Session session;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final summary = summarizeSession(session, running: false, now: now);
    final length = summary.length;
    return LookGroup(
      title: 'Last session',
      children: [
        LookLink(
          icon: Icons.bedtime_outlined,
          title: '${dayLabel(summary.from, now: now)}, '
              '${rangeLabel(summary, now: now)}',
          subtitle: [
            if (length != null) lengthLabel(length),
            sessionNote(summary).text,
          ].join('. '),
          onTap: () => context.push('/sessions/${session.id}'),
        ),
      ],
    );
  }
}
