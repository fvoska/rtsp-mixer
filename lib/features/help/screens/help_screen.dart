import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';

/// Topics another page leads to.
enum HelpTopic { away }

/// Setup instructions reachable from both the setup (before any credentials
/// exist) and the Settings tab (after it). Static content
/// only — no providers, so it renders regardless of auth state.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, this.topic});

  /// Opened from the start, and brought into view.
  final HelpTopic? topic;

  @override
  Widget build(BuildContext context) {
    return LookPage(
      title: 'Help and setup',
      children: [
        const LookText(
          'Roomtone plays the sound, and if you like the picture, of cameras '
          'on your own network. Connect a UniFi Protect console with an API '
          'key, add rtsp:// addresses of any other camera, or use a spare '
          'phone. You can mix all three.',
        ),
        const _HelpSection(
          icon: Icons.vpn_key_outlined,
          title: 'UniFi Protect — create an API key',
          children: [
            _Step(1, 'Open the UniFi Protect web app: browse to your '
                'console\'s IP address (e.g. https://192.168.1.1) and '
                'sign in, or use unifi.ui.com.'),
            _Step(2, 'Go to Settings > Integrations (on some versions: '
                'Settings > Control Plane > Integrations).'),
            _Step(3, 'Ensure the API is enabled, then choose '
                '"Generate API Key". Give it a name like '
                '"Roomtone".'),
            _Step(4, 'Copy the key immediately — Protect shows it '
                'only once. If you lose it, generate a new one.'),
            _Step(5, 'In this app, enter the console\'s IP address '
                'and paste the API key, then tap "Connect".'),
            SizedBox(height: Spacing.sm),
            _Note('Streaming also requires RTSP to be enabled per '
                'camera: in Protect, select the camera > Settings > '
                'Advanced > enable RTSP for at least one quality '
                '(High/Medium/Low). The app picks up the stream '
                'automatically once enabled.'),
            _Note('Your console has cameras you never listen to? Tap '
                '"Hide cameras you don\'t use" below the rooms, or '
                'Settings > Connection > Cameras to show. Nothing '
                'changes in Protect.'),
            _Note('The API key only works on your local network — '
                'this app connects directly to the console, not '
                'through UniFi\'s cloud.'),
          ],
        ),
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
                '"Use this phone as a camera" in Settings > Phone '
                'cameras. Give it a name, then tap "Start sharing '
                'microphone" and allow the '
                'microphone and notification prompts.'),
            _Step(2, 'It shows a 6-digit pairing code and a QR '
                'code. Leave that screen open for a moment.'),
            _Step(3, 'On the phone you listen from: Monitor tab > "+" > '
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
        const _HelpSection(
          icon: Icons.videocam_outlined,
          title: 'Reolink — enable RTSP',
          children: [
            _Step(1, 'In the Reolink app or web interface, open the '
                'camera\'s Settings > Network > Advanced > Port '
                'Settings (in the app: tap the camera > gear icon > '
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
        const _HelpSection(
          icon: Icons.videocam_outlined,
          title: 'TP-Link Tapo — enable RTSP',
          children: [
            _Step(1, 'In the Tapo app, open the camera and tap the '
                'gear icon to open its settings.'),
            _Step(2, 'Go to Advanced Settings > Camera Account and '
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
        _HelpSection(
          icon: Icons.luggage_outlined,
          title: 'Two phones away from home',
          open: topic == HelpTopic.away,
          children: const [
            _Note('On holiday two phones are enough, also when both only have '
                'mobile data. Mobile networks let no phone reach another, so '
                'the two need a private network of their own: a VPN. These '
                'steps are for Tailscale, which is free for personal use. '
                'WireGuard and others work the same way.'),
            SizedBox(height: Spacing.sm),
            _Step(1, 'Install Tailscale from the Play Store on both phones and '
                'sign in with the same account. Switch it on: each phone '
                'should list the other as connected.'),
            _Step(2, 'In Android\'s settings let Tailscale run in the '
                'background without battery restrictions, on both phones. '
                'Otherwise Android may end it at night, and the sound with '
                'it. Under Network > VPN you can also set it to "Always-on".'),
            _Step(3, 'On the phone that stays with your child: on the '
                'Home tab tap "Use this phone as the microphone" and start '
                'sharing. One address under the QR code is marked '
                '"VPN".'),
            _Step(4, 'On the other phone: tap "Paired phones" on the Home '
                'tab and scan the QR code. Then start listening.'),
            SizedBox(height: Spacing.sm),
            _Note('Paired at home already? Then there is nothing to pair. '
                'Listen once at home while Tailscale is on, and the phones '
                'know each other\'s VPN address from then on.'),
            _Note('Try it before you rely on it: switch off the Wi‑Fi on both '
                'phones and listen for a while with the screens off.'),
            _Note('As soon as one of the phones is on mobile data Roomtone '
                'sends the sound in a smaller format. Count on about 100 MB an '
                'hour, or 0.8 GB a night, on each phone.'),
            _Note('No sound? Check that Tailscale is on on both phones, that '
                'no other VPN took its place (Android runs one at a time), '
                'and that you are still signed in: Tailscale asks for that '
                'again every few months.'),
            _Note('In a hotel both phones on the same Wi‑Fi may still not '
                'find each other, as many of them keep guests apart. '
                'Tailscale helps there as well.'),
          ],
        ),
        const _HelpSection(
          icon: Icons.vpn_lock_outlined,
          title: 'Cameras through a VPN (Tailscale)',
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
            _Step(2, 'For a UniFi console: open Settings > '
                'Connection and set "Console remote URL" to the '
                'console\'s VPN address (e.g. 100.64.0.9 or '
                'nvr.tailnet.ts.net).'),
            _Step(3, 'For manually-added cameras served from one '
                'host (an NVR, or cameras on one machine): set '
                '"Remote address" under Settings > Connection. '
                'Every camera\'s stream URL is re-pointed at it '
                'when the local address is unreachable — no '
                'per-camera setup needed.'),
            _Step(4, 'For a manual camera with its own unique '
                'remote address: enter the "Remote URL" in the Add '
                'camera dialog, or edit it later under Settings > '
                'Connection > Camera remote URLs. It is used '
                'exactly as entered.'),
            SizedBox(height: Spacing.sm),
            _UrlExample(
              label: 'Example per-camera remote URL (Tailscale):',
              url: 'rtsp://100.64.0.9:554/stream1',
            ),
            _Note('Set the app up while away from home? Enter the '
                'VPN address first, then add the real local address '
                'later in Settings > Connection once you are back '
                'on your home network.'),
            _Note('Streaming over a VPN adds latency and battery '
                'cost compared to the local network — expect a '
                'slightly delayed and less efficient stream while '
                'remote.'),
          ],
        ),
        const _HelpSection(
          icon: Icons.alt_route_outlined,
          title: 'How the app picks an address',
          children: [
            _Note('Every time a stream connects — at start and after a '
                'drop — the app tries up to three addresses in order '
                'and plays the first one that actually delivers '
                'data:'),
            SizedBox(height: Spacing.sm),
            _Step(1, 'Local address. For manual cameras this is the '
                'URL you entered. For UniFi cameras the console '
                'reports stream addresses that point at its own LAN '
                'IP — the app re-points them at the console address '
                'you connected with, so streaming works even when '
                'you signed in via a VPN hostname.'),
            _Step(2, 'Global remote address. The same stream URL '
                're-pointed at the remote address from Settings > '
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
    );
  }
}

/// A topic that opens when tapped. All start closed, so the page stays easy
/// to scan as guides accumulate.
class _HelpSection extends StatefulWidget {
  const _HelpSection({
    required this.icon,
    required this.title,
    required this.children,
    this.open = false,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  /// Someone came for this one.
  final bool open;

  @override
  State<_HelpSection> createState() => _HelpSectionState();
}

class _HelpSectionState extends State<_HelpSection> {
  @override
  void initState() {
    super.initState();
    if (!widget.open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = context.isToy;
    final tile = ExpansionTile(
      initiallyExpanded: widget.open,
      leading: Icon(widget.icon),
      iconColor: theme.colorScheme.onSurface,
      textColor: theme.colorScheme.onSurface,
      collapsedIconColor: theme.colorScheme.onSurface,
      title: Text(widget.title),
      tilePadding: EdgeInsets.symmetric(
          horizontal: toy ? 16 : 20, vertical: toy ? 4 : 2),
      // The panel or the hairline is the boundary already.
      shape: const Border(),
      collapsedShape: const Border(),
      childrenPadding:
          EdgeInsets.fromLTRB(toy ? 16 : 20, 0, toy ? 16 : 20, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: widget.children,
    );
    if (toy) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: LookPanel(child: tile),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Material(type: MaterialType.transparency, child: tile),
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
    final toy = context.isToy;
    final size = MediaQuery.textScalerOf(context).scale(26);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: toy
                  ? ToyColors.black
                  : theme.colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 15,
                height: 1,
                color: toy
                    ? ToyColors.cream
                    : theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(text, style: _reading(context)),
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle? _reading(BuildContext context) => Theme.of(context)
    .textTheme
    .bodyLarge
    ?.copyWith(fontSize: 15, height: 1.45);

/// Secondary remark below the steps.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = lookSoft(context)?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(26),
            child: Icon(Icons.info_outline_rounded,
                size: 20, color: style?.color),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

/// A labelled RTSP address to copy.
class _UrlExample extends StatelessWidget {
  const _UrlExample({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    final toy = context.isToy;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(label, style: _reading(context)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: LookDisplay.ground(context),
              borderRadius: BorderRadius.circular(toy ? 14 : 10),
            ),
            child: SelectableText(
              url,
              style: TextStyle(
                fontFamily: AppTypography.mono,
                fontWeight: FontWeight.w400,
                fontSize: 14,
                height: 1.4,
                color: toy
                    ? context.toy.displaySoft
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
