import 'package:flutter/material.dart';

import '../../../core/theme/spacing.dart';

/// Setup instructions reachable from both the setup (before any credentials
/// exist) and the Settings tab (after it). Static content
/// only — no providers, so it renders regardless of auth state.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Help & Setup')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.lg,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'This app plays audio (and optional video) from cameras on '
                  'your local network. Connect a UniFi Protect console with an '
                  'API key, add rtsp:// stream URLs from any camera brand '
                  'manually, or turn a spare phone into a camera — or all '
                  'three.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Spacing.lg),
                const _HelpSection(
                  icon: Icons.vpn_key_outlined,
                  title: 'UniFi Protect — create an API key',
                  children: [
                    _Step(1, 'Open the UniFi Protect web app: browse to your '
                        'console\'s IP address (e.g. https://192.168.1.1) and '
                        'sign in, or use unifi.ui.com.'),
                    _Step(2, 'Go to Settings → Integrations (on some versions: '
                        'Settings → Control Plane → Integrations).'),
                    _Step(3, 'Ensure the API is enabled, then choose '
                        '"Generate API Key". Give it a name like '
                        '"Roomtone".'),
                    _Step(4, 'Copy the key immediately — Protect shows it '
                        'only once. If you lose it, generate a new one.'),
                    _Step(5, 'In this app, enter the console\'s IP address '
                        'and paste the API key, then tap "Connect".'),
                    SizedBox(height: Spacing.sm),
                    _Note('Streaming also requires RTSP to be enabled per '
                        'camera: in Protect, select the camera → Settings → '
                        'Advanced → enable RTSP for at least one quality '
                        '(High/Medium/Low). The app picks up the stream '
                        'automatically once enabled.'),
                    _Note('The API key only works on your local network — '
                        'this app connects directly to the console, not '
                        'through UniFi\'s cloud.'),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const _HelpSection(
                  icon: Icons.phone_android,
                  title: 'Use a spare phone as a camera',
                  children: [
                    _Note('Any phone that runs Roomtone can be the camera: it '
                        'shares its microphone over your Wi‑Fi and the phone '
                        'you listen from treats it like any other '
                        'camera — same mixing, reconnects and alerts.'),
                    SizedBox(height: Spacing.sm),
                    _Step(1, 'On the phone in the room, open Roomtone and '
                        'choose "This phone is the microphone" (during setup), or '
                        '"Use this phone as a camera" in Settings → Phone '
                        'cameras. Give it a name, then tap "Start sharing '
                        'microphone" and allow the '
                        'microphone and notification prompts.'),
                    _Step(2, 'It shows a 6-digit pairing code and a QR '
                        'code. Leave that screen open for a moment.'),
                    _Step(3, 'On the phone you listen from: Monitor tab → "+" → '
                        '"Pair a spare phone", or "A spare phone" during '
                        'setup. The other phone appears in the list — tap '
                        'it and type the code, or tap "Scan '
                        'QR code" and point the camera at the host\'s QR.'),
                    _Step(4, 'Select the new camera and start listening as '
                        'usual. The pairing is remembered on both phones; '
                        'it reconnects on its own, even if the phone in '
                        'the room gets a new Wi‑Fi address.'),
                    SizedBox(height: Spacing.sm),
                    _Note('Both phones must be on the same Wi‑Fi network. '
                        'If the other phone does not appear in the list, '
                        'use the QR code or "Enter address and code '
                        'manually" with the address shown under the QR.'),
                    _Note('Keep the phone in the room plugged in. Sharing '
                        'keeps running with the screen off; a notification shows '
                        'while it does, with a "Stop sharing" button.'),
                    _Note('Each pairing code works once. Paired phones are '
                        'listed on the host screen and can be removed there '
                        'at any time.'),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const _HelpSection(
                  icon: Icons.videocam_outlined,
                  title: 'Reolink — enable RTSP',
                  children: [
                    _Step(1, 'In the Reolink app or web interface, open the '
                        'camera\'s Settings → Network → Advanced → Port '
                        'Settings (in the app: tap the camera → gear icon → '
                        'Network Information / Advanced).'),
                    _Step(2, 'Enable the RTSP toggle. On most wired and WiFi '
                        'Reolink cameras it is available (often on by '
                        'default); note that most battery-powered Reolink '
                        'cameras do NOT support RTSP.'),
                    _Step(3, 'Use the camera\'s admin username and password '
                        'in the stream URL (the same credentials you use to '
                        'log into the camera).'),
                    SizedBox(height: Spacing.sm),
                    _UrlExample(
                      label: 'Main stream (high quality):',
                      url: 'rtsp://admin:PASSWORD@CAMERA_IP:554/'
                          'h264Preview_01_main',
                    ),
                    _UrlExample(
                      label: 'Sub stream (lower quality, less CPU — '
                          'recommended for audio monitoring):',
                      url: 'rtsp://admin:PASSWORD@CAMERA_IP:554/'
                          'h264Preview_01_sub',
                    ),
                    _Note('On newer firmware / H.265 models the path is '
                        '"Preview_01_main" (without the h264 prefix). If one '
                        'form fails, try the other.'),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const _HelpSection(
                  icon: Icons.videocam_outlined,
                  title: 'TP-Link Tapo — enable RTSP',
                  children: [
                    _Step(1, 'In the Tapo app, open the camera and tap the '
                        'gear icon to open its settings.'),
                    _Step(2, 'Go to Advanced Settings → Camera Account and '
                        'create an account (username + password). This is a '
                        'separate, local account just for RTSP/ONVIF — not '
                        'your TP-Link ID.'),
                    _Step(3, 'Use that account in the stream URL below.'),
                    SizedBox(height: Spacing.sm),
                    _UrlExample(
                      label: 'Main stream (1080p or higher):',
                      url: 'rtsp://USERNAME:PASSWORD@CAMERA_IP:554/stream1',
                    ),
                    _UrlExample(
                      label: 'Sub stream (360p, less CPU — recommended for '
                          'audio monitoring):',
                      url: 'rtsp://USERNAME:PASSWORD@CAMERA_IP:554/stream2',
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const _HelpSection(
                  icon: Icons.vpn_lock_outlined,
                  title: 'Remote access (VPN / Tailscale)',
                  children: [
                    _Note('A remote address is a second way to reach the '
                        'same console or camera over a VPN — so the monitor '
                        'keeps working when your phone is away from the '
                        'home network.'),
                    _Note('Works with Tailscale, WireGuard, or any VPN that '
                        'makes your camera network routable from your '
                        'phone.'),
                    SizedBox(height: Spacing.sm),
                    _Step(1, 'Set up your VPN so the phone can reach the '
                        'console or camera (e.g. install Tailscale on both '
                        'ends, or enable a WireGuard tunnel on your '
                        'router).'),
                    _Step(2, 'For a UniFi console: open Settings → '
                        'Connection and set "Console remote URL" to the '
                        'console\'s VPN address (e.g. 100.64.0.9 or '
                        'nvr.tailnet.ts.net).'),
                    _Step(3, 'For manually-added cameras served from one '
                        'host (an NVR, or cameras on one machine): set '
                        '"Remote address" under Settings → Connection. '
                        'Every camera\'s stream URL is re-pointed at it '
                        'when the local address is unreachable — no '
                        'per-camera setup needed.'),
                    _Step(4, 'For a manual camera with its own unique '
                        'remote address: enter the "Remote URL" in the Add '
                        'camera dialog, or edit it later under Settings → '
                        'Connection → Camera remote URLs. It is used '
                        'exactly as entered.'),
                    SizedBox(height: Spacing.sm),
                    _UrlExample(
                      label: 'Example per-camera remote URL (Tailscale):',
                      url: 'rtsp://100.64.0.9:554/stream1',
                    ),
                    _Note('Set the app up while away from home? Enter the '
                        'VPN address first, then add the real local address '
                        'later in Settings → Connection once you are back '
                        'on your home network.'),
                    _Note('Streaming over a VPN adds latency and battery '
                        'cost compared to the local network — expect a '
                        'slightly delayed and less efficient stream while '
                        'remote.'),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const _HelpSection(
                  icon: Icons.alt_route_outlined,
                  title: 'How the app picks an address',
                  children: [
                    _Note('Every time a stream connects — at start, after a '
                        'drop, and on quality changes — the app tries up to '
                        'three addresses in order and plays the first one '
                        'that actually delivers data:'),
                    SizedBox(height: Spacing.sm),
                    _Step(1, 'Local address. For manual cameras this is the '
                        'URL you entered. For UniFi cameras the console '
                        'reports stream addresses that point at its own LAN '
                        'IP — the app re-points them at the console address '
                        'you connected with, so streaming works even when '
                        'you signed in via a VPN hostname.'),
                    _Step(2, 'Global remote address. The same stream URL '
                        're-pointed at the remote address from Settings → '
                        'Connection ("Console remote URL" for UniFi, '
                        '"Remote address" in manual mode). Ideal when one '
                        'host serves every stream — a UniFi console or any '
                        'NVR.'),
                    _Step(3, 'Per-camera Remote URL (manual cameras only). '
                        'Used exactly as entered — for cameras whose remote '
                        'address doesn\'t follow the global one, e.g. each '
                        'camera has its own VPN address.'),
                    SizedBox(height: Spacing.sm),
                    _Note('An address counts as connected only once the '
                        'stream shows signs of life — a connection that is '
                        'refused or dies right after opening moves on to '
                        'the next address within seconds.'),
                    _Note('Addresses that are not set (or duplicates of an '
                        'earlier one) are skipped. A camera is marked as '
                        'failed only when every address fails — and the '
                        'app keeps retrying forever with increasing '
                        'backoff.'),
                    _Note('Reconnects always start from the local address '
                        'again, so when you come back home the stream '
                        'automatically returns to the fast LAN path.'),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const _HelpSection(
                  icon: Icons.tips_and_updates_outlined,
                  title: 'General RTSP tips',
                  children: [
                    _Note('Find the camera\'s IP address in its app or in '
                        'your router\'s client list, and give it a DHCP '
                        'reservation (static IP) so the stream URL keeps '
                        'working after the camera reboots.'),
                    _Note('To add a stream: on the Monitor tab, choose '
                        '"Add camera" and paste the rtsp:// URL. You can '
                        'test the same URL first in VLC ("Open Network '
                        'Stream") to confirm it plays.'),
                    _Note('If your password contains special characters, '
                        'URL-encode them in the stream URL — e.g. "@" '
                        'becomes "%40", "#" becomes "%23".'),
                    _Note('The phone and the cameras must be on the same '
                        'network (or routable VLANs). This app never sends '
                        'your streams or credentials to the cloud.'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A collapsible card (accordion) with an icon header and a list of
/// steps/notes inside. Sections start collapsed so the page stays scannable
/// as guides accumulate; tap a header to expand one topic at a time.
class _HelpSection extends StatelessWidget {
  const _HelpSection({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(title, style: theme.textTheme.titleMedium),
        // Kill the divider lines ExpansionTile draws when expanded — the
        // Card already provides the visual boundary.
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(
          Spacing.md,
          0,
          Spacing.md,
          Spacing.md,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Numbered instruction line.
class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$number.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

/// Secondary remark below the steps.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled, selectable monospace RTSP URL template the user can copy.
class _UrlExample extends StatelessWidget {
  const _UrlExample({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: Spacing.xs),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Spacing.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              url,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
