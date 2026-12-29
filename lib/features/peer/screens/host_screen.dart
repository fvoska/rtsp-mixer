import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';
import '../../sessions/helpers/session_words.dart';
import '../models/paired_client.dart';
import '../models/pairing_payload.dart';
import '../models/peer_host_state.dart';
import '../peer_protocol.dart';
import '../providers/peer_host_provider.dart';
import '../services/local_addresses.dart';
import '../services/pairing_code.dart';
import '../widgets/battery_icon.dart';
import '../widgets/pairing_qr.dart';

/// "This phone is the microphone." Reachable before any login (an old phone
/// left in a room needs no UniFi console) and from Settings.
class HostScreen extends ConsumerWidget {
  const HostScreen({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    // Same overnight prerequisites as monitoring: a notification channel
    // for the foreground service and an exemption from battery optimisation.
    // Idempotent on the platform side; skipped off-Android.
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final perm = await FlutterForegroundTask.checkNotificationPermission();
        if (perm != NotificationPermission.granted) {
          await FlutterForegroundTask.requestNotificationPermission();
        }
        if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
          await FlutterForegroundTask.requestIgnoreBatteryOptimization();
        }
      } catch (e) {
        appLog('PEER_HOST', 'Permission prompts failed (continuing): $e');
      }
    }
    await ref.read(peerHostProvider.notifier).start();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(peerHostProvider);
    final notifier = ref.read(peerHostProvider.notifier);

    return LookPage(
      title: 'Phone as microphone',
      children: [
        const LookText(
          'Leave this phone in a room, and another phone with Roomtone can '
          'listen to it over your Wi‑Fi, or from anywhere with Tailscale. Pair '
          'the two once; after that they find each other by themselves.',
        ),
        if (state.isRunning) _LiveDisplay(state: state),
        LookInset(
          child: _StartStopButton(
            state: state,
            onStart: () => _start(context, ref),
            onStop: notifier.stop,
          ),
        ),
        if (state.errorMessage case final message?) LookNotice(message),
        if (state.isRunning)
          _Pairing(state: state, onNewCode: notifier.regenerateCode),
        LookGroup(
          title: 'This phone',
          children: [_NameTile(state: state, onRename: notifier.setName)],
        ),
        _PairedDevices(clients: state.pairedClients, onRevoke: notifier.revoke),
        const _Tips(),
      ],
    );
  }
}

class _NameTile extends StatelessWidget {
  const _NameTile({required this.state, required this.onRename});

  final PeerHostState state;
  final Future<void> Function(String) onRename;

  Future<void> _edit(BuildContext context) async {
    final controller = TextEditingController(text: state.name);
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Camera name'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 32,
            decoration: const InputDecoration(
              hintText: 'Nursery',
              helperText: 'Shown on the listening phone.',
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (result != null && result.trim().isNotEmpty) {
        await onRename(result);
      }
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LookLink(
      icon: Icons.phone_android_rounded,
      title: state.name,
      subtitle: 'Camera name',
      trailing: Icons.edit_outlined,
      onTap: state.loaded ? () => _edit(context) : null,
    );
  }
}

class _StartStopButton extends StatelessWidget {
  const _StartStopButton({
    required this.state,
    required this.onStart,
    required this.onStop,
  });

  final PeerHostState state;
  final Future<void> Function() onStart;
  final Future<void> Function() onStop;

  @override
  Widget build(BuildContext context) {
    if (state.isBusy || !state.loaded) {
      return FilledButton.icon(
        onPressed: null,
        icon: const LookSpinner(),
        label: Text(state.isBusy ? 'Starting' : 'One moment'),
      );
    }
    if (state.isRunning) {
      return OutlinedButton.icon(
        onPressed: onStop,
        icon: const Icon(Icons.stop_rounded),
        label: const Text('Stop sharing'),
      );
    }
    return FilledButton.icon(
      onPressed: onStart,
      icon: const Icon(Icons.mic_rounded),
      label: const Text('Start sharing microphone'),
    );
  }
}

/// The code and its QR, to be read from across the room.
class _Pairing extends StatelessWidget {
  const _Pairing({required this.state, required this.onNewCode});

  final PeerHostState state;
  final VoidCallback onNewCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final addresses = [
      for (final a in state.addresses.take(kPeerMaxAddresses)) a.address,
    ];
    final port = state.port;
    final payload = (state.isReachable && port != null)
        ? PairingPayload(
            hostId: state.hostId,
            hostName: state.name,
            address: addresses.first,
            others: addresses.skip(1).toList(),
            port: port,
            code: state.code,
          )
        : null;
    final soft = lookSoft(context)
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return LookGroup(
      title: 'Pairing code',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatPairingCode(state.code),
                  style: TextStyle(
                    fontFamily: AppTypography.mono,
                    fontWeight: FontWeight.w500,
                    fontSize: 48,
                    height: 1.15,
                    letterSpacing: 4,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'On the other phone: Monitor, then "+", then "Pair a spare '
                'phone". Pick this phone and type the code, or scan the QR.',
                textAlign: TextAlign.center,
                style: soft,
              ),
              const SizedBox(height: 16),
              Center(
                child: payload != null
                    ? PairingQr(payload: payload)
                    : Text(
                        state.onMobileData
                            ? 'This phone only has mobile data, and no other '
                                'phone can reach it that way. Join a Wi‑Fi, or '
                                'switch on Tailscale on both phones.'
                            : 'This phone is not on a network yet. Join a '
                                'Wi‑Fi, or switch on Tailscale on both '
                                'phones.',
                        textAlign: TextAlign.center,
                        style: soft?.copyWith(color: theme.colorScheme.error),
                      ),
              ),
              const SizedBox(height: 12),
              for (final a in state.addresses)
                Text(
                  switch (a.kind) {
                    AddressKind.local => '${a.address}:${state.port}',
                    AddressKind.vpn => '${a.address}:${state.port} (VPN)',
                    AddressKind.mobile =>
                      '${a.address}:${state.port} (mobile data)',
                  },
                  textAlign: TextAlign.center,
                  style: AppTypography.tabular(soft),
                ),
              if (state.lastPairingNote case final note?)
                Text(note, textAlign: TextAlign.center, style: soft),
              Center(
                child: TextButton.icon(
                  onPressed: onNewCode,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('New code'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the microphone does right now, as on the desk's own display.
class _LiveDisplay extends StatelessWidget {
  const _LiveDisplay({required this.state});

  final PeerHostState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodyLarge?.copyWith(
        fontSize: 15, height: 1.4, color: LookDisplay.soft(context));
    final battery = state.battery;
    final low = battery != null && battery.isLow;
    // Black by day as well, so it takes the night's colours.
    final status = context.isToy
        ? ToyTheme.night.statusColors
        : context.statusColors;
    return LookDisplay(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(
            state.micActive ? 'Microphone live' : 'Microphone restarting…',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontSize: 22,
              height: 1.2,
              color: state.micActive
                  ? LookDisplay.strong(context)
                  : status.reconnecting,
            ),
          ),
          Text(
            switch (state.listeners) {
              0 => 'No phone listening yet',
              1 => '1 phone listening',
              final n => '$n phones listening',
            },
            style: soft,
          ),
          if (battery != null)
            Row(
              spacing: 6,
              children: [
                Icon(batteryIcon(battery),
                    size: 20, color: low ? status.warning : soft?.color),
                Expanded(
                  child: Text(
                    low
                        ? 'Battery ${battery.percent}% and not charging. '
                            'Plug this phone in.'
                        : 'Battery ${battery.label}',
                    style: low
                        ? soft?.copyWith(
                            color: LookDisplay.strong(context),
                            fontWeight: FontWeight.w700)
                        : soft,
                  ),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: _Level(state.level, color: status.live),
          ),
          if (!state.discoveryActive)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Other phones cannot find this one by themselves on this '
                'network. Scan the QR or type the address below.',
                style: soft,
              ),
            ),
        ],
      ),
    );
  }
}

/// Loudness as a row of lamps.
class _Level extends StatelessWidget {
  const _Level(this.level, {required this.color});

  final double level;
  final Color color;

  static const _lamps = 16;

  @override
  Widget build(BuildContext context) {
    final lit = level.isFinite ? (level.clamp(0.0, 1.0) * _lamps).round() : 0;
    final off = LookDisplay.soft(context).withValues(alpha: 0.2);
    return Semantics(
      label: 'Microphone level',
      value: '${(lit * 100 / _lamps).round()}%',
      child: Row(
        spacing: 4,
        children: [
          for (var i = 0; i < _lamps; i++)
            Expanded(
              child: Container(
                height: 14,
                decoration: BoxDecoration(
                  color: i < lit ? color : off,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PairedDevices extends StatelessWidget {
  const _PairedDevices({required this.clients, required this.onRevoke});

  final List<PairedClient> clients;
  final Future<void> Function(String id) onRevoke;

  @override
  Widget build(BuildContext context) => LookGroup(
        title: 'Paired phones',
        children: [
          if (clients.isEmpty)
            const LookLine('No phone has paired yet.'),
          for (final c in clients)
            ListTile(
              leading: const Icon(Icons.smartphone_rounded),
              title: Text(c.name),
              subtitle: Text(_pairedAtLabel(c.pairedAt)),
              trailing: IconButton(
                icon: Icon(Icons.link_off_rounded,
                    color: Theme.of(context).colorScheme.error),
                tooltip: 'Unpair',
                onPressed: () => onRevoke(c.id),
              ),
            ),
        ],
      );

  static String _pairedAtLabel(DateTime t) {
    if (t.millisecondsSinceEpoch == 0) return 'Paired';
    final local = t.toLocal();
    return 'Paired ${dayLabel(local, now: DateTime.now())}, '
        '${clockLabel(local)}';
  }
}

class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) => LookGroup(
        title: 'For the night',
        children: [
          const LookLine(
            'Keep this phone plugged in, and both phones on the same Wi‑Fi '
                'or the same VPN.',
            icon: Icons.power_rounded,
          ),
          const LookLine(
            'It goes on sharing with the screen off. A '
                'notification shows while it does.',
            icon: Icons.screen_lock_portrait_rounded,
          ),
          const LookLine(
            'Give this phone a fixed address in your router if '
                'you can. The listening phone finds it again either way.',
            icon: Icons.router_outlined,
          ),
          LookLink(
            icon: Icons.luggage_outlined,
            title: 'Away from home',
            subtitle: 'How two phones find each other on mobile data',
            onTap: () => context.push('/help?topic=away'),
          ),
        ],
      );
}
