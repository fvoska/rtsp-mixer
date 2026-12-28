import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/spacing.dart';
import '../../auth/models/auth_state.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/models/output_loss.dart';
import '../../monitoring/helpers/session_starter.dart';
import '../../onboarding/helpers/setup_again.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../widgets/look_picker.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Only Android can change the launcher icon, and only there do media keys
  /// and audio devices reach the app.
  static bool get _onAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);
    final authState = ref.watch(authNotifierProvider).value;
    final isManualMode = authState?.isManualMode ?? false;
    final isUnifiMode = authState != null &&
        authState.isAuthenticated &&
        authState.mode == AuthMode.unifi;
    final manualCameras = (ref.watch(cameraNotifierProvider).value?.cameras ??
            const <ProtectCamera>[])
        .where((c) => c.isManual)
        .toList();
    final showConnectionSection = isUnifiMode || manualCameras.isNotEmpty;
    final hostState = ref.watch(peerHostProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.lg,
              0,
            ),
            child: Text(
              'Appearance',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.sm,
              Spacing.md,
              Spacing.sm,
            ),
            child: LookPicker(look: settings.look, onPick: notifier.setLook),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.sm,
              Spacing.lg,
              Spacing.md,
            ),
            child: SegmentedButton<ThemeMode>(
              // Labels only: with icons the three segments overflow on a
              // ~320dp phone, and this control has to survive the narrowest
              // screen the app supports.
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                notifier.setThemeMode(selection.first);
              },
            ),
          ),
          SwitchListTile(
            title: const Text('OLED black'),
            subtitle: Text(
              _oledSubtitle(theme.brightness, settings.oledDark),
              style: theme.textTheme.bodySmall,
            ),
            value: settings.oledDark,
            onChanged: notifier.setOledDark,
            secondary: const Icon(Icons.contrast),
          ),
          if (_onAndroid)
            SwitchListTile(
              title: const Text('App icon and splash match'),
              subtitle: Text(
                settings.matchLauncher
                    ? 'Both follow the look. The icon changes after you leave '
                        'the app, not while it is listening, and may move on '
                        'your home screen.'
                    : 'Always the Playful icon and splash.',
                style: theme.textTheme.bodySmall,
              ),
              value: settings.matchLauncher,
              onChanged: notifier.setMatchLauncher,
              secondary: const Icon(Icons.apps_outlined),
            ),
          const Divider(height: 1),
          if (_onAndroid) ...[
            _OutputLossTile(
              value: settings.outputLoss,
              onChanged: notifier.setOutputLoss,
            ),
            const Divider(height: 1),
          ],
          SwitchListTile(
            title: const Text('Use plain RTSP'),
            subtitle: Text(
              settings.useRtsp
                  ? 'Unencrypted (port 7447) — lower CPU, may reduce crackling'
                  : 'Encrypted RTSPS + SRTP (port 7441)',
              style: theme.textTheme.bodySmall,
            ),
            value: settings.useRtsp,
            onChanged: notifier.setUseRtsp,
          ),
          const Divider(height: 1),
          SwitchListTile(
            title: const Text('Battery saver'),
            subtitle: Text(
              settings.batterySaverMode
                  ? 'Level meter, activity highlight, and stream-info detail off — audio streaming and auto-reconnect keep running'
                  : 'Skip loudness/activity analysis to cut CPU wake-ups overnight',
              style: theme.textTheme.bodySmall,
            ),
            value: settings.batterySaverMode,
            onChanged: notifier.setBatterySaverMode,
            secondary: const Icon(Icons.battery_saver_outlined),
          ),
          const Divider(height: 1),
          ListTile(
            title: const Text('Stream mode'),
            subtitle: Text(
              settings.streamMode == StreamMode.realtime
                  ? 'Realtime — lowest delay. Plays straight through WiFi '
                      'jitter and quietly speeds up to stay at the live edge.'
                  : 'Buffered — holds ${_delayLabel(settings.bufferedDelaySeconds)} '
                      'of audio so a flaky WiFi never interrupts; always that '
                      'far behind live.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              0,
              Spacing.lg,
              Spacing.md,
            ),
            child: SegmentedButton<StreamMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: StreamMode.realtime,
                  label: Text('Realtime'),
                ),
                ButtonSegment(
                  value: StreamMode.buffered,
                  label: Text('Buffered'),
                ),
              ],
              selected: {settings.streamMode},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                notifier.setStreamMode(selection.first);
              },
            ),
          ),
          if (settings.streamMode == StreamMode.buffered) ...[
            ListTile(
              title: const Text('Buffer delay'),
              subtitle: Text(
                '${_delayLabel(settings.bufferedDelaySeconds)} behind live — '
                'the stream pauses to refill this much after a dropout',
                style: theme.textTheme.bodySmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: Slider(
                value: settings.bufferedDelaySeconds,
                min: kMinBufferedDelaySeconds,
                max: kMaxBufferedDelaySeconds,
                // 0.5 s steps from 0.5 s to 5 s.
                divisions: 9,
                label: _delayLabel(settings.bufferedDelaySeconds),
                onChanged: (v) => notifier.setBufferedDelaySeconds(
                  (v * 2).round() / 2.0,
                ),
              ),
            ),
          ],
          const Divider(height: 1),
          ListTile(
            title: const Text('Audio buffer'),
            subtitle: Text(
              '${(settings.audioBufferSeconds * 1000).round()} ms — '
              '${settings.audioBufferSeconds <= 0.2 ? 'low latency' : settings.audioBufferSeconds <= 0.5 ? 'balanced' : 'smooth'}',
              style: theme.textTheme.bodySmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: Slider(
              value: settings.audioBufferSeconds,
              min: 0.1,
              max: 1.0,
              divisions: 9,
              label: '${(settings.audioBufferSeconds * 1000).round()} ms',
              onChanged: (v) => notifier.setAudioBufferSeconds(
                (v * 100).round() / 100.0,
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            title: const Text('Activity trigger'),
            subtitle: Text(
              _levelLabel(settings.levelThreshold),
              style: theme.textTheme.bodySmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: Slider(
              value: settings.levelThreshold.clamp(0.05, 0.6),
              min: 0.05,
              max: 0.6,
              divisions: 11,
              label: '${(settings.levelThreshold * 100).round()}%',
              onChanged: notifier.setLevelThreshold,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.lg,
              Spacing.lg,
            ),
            child: Text(
              'RTSP and audio-buffer changes take effect on next stream start.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          if (showConnectionSection) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.md,
                Spacing.lg,
                0,
              ),
              child: Text(
                'Connection',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            if (isUnifiMode)
              ListTile(
                leading: const Icon(Icons.lan_outlined),
                title: const Text('Console local address'),
                subtitle: Text(
                  authState.host ?? 'Not set',
                  style: theme.textTheme.bodySmall,
                ),
                onTap: () => _editLocalHost(context, ref, authState.host),
              ),
            // Global remote address — in Unifi mode it's the console's
            // remote URL; in manual mode it rehosts every camera's stream
            // URL as a fallback candidate (NVR-style setups).
            ListTile(
              leading: const Icon(Icons.vpn_lock_outlined),
              title: Text(
                isUnifiMode ? 'Console remote URL' : 'Remote address',
              ),
              subtitle: Text(
                authState?.remoteHost ?? 'Not set',
                style: theme.textTheme.bodySmall,
              ),
              onTap: () => _editRemoteHost(
                context,
                ref,
                authState?.remoteHost,
                isUnifiMode: isUnifiMode,
              ),
            ),
            if (manualCameras.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.md,
                  Spacing.lg,
                  0,
                ),
                child: Text(
                  'Camera remote URLs',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final camera in manualCameras)
                ListTile(
                  leading: const Icon(Icons.videocam_outlined),
                  title: Text(camera.name ?? 'Unnamed Camera'),
                  subtitle: Text(
                    camera.remoteUrl ?? 'Not set',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  onTap: () => _editCameraRemoteUrl(context, ref, camera),
                ),
            ],
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.lg,
              0,
            ),
            child: Text(
              'Phone cameras',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: const Text('Use this phone as a camera'),
            subtitle: Text(
              hostState.isRunning
                  ? 'Sharing microphone as "${hostState.name}"'
                  : 'Share this phone\'s microphone with another phone.',
              style: theme.textTheme.bodySmall,
            ),
            onTap: () => context.push('/host'),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('Pair a spare phone'),
            subtitle: Text(
              'Find a phone sharing its microphone and add it as a camera.',
              style: theme.textTheme.bodySmall,
            ),
            onTap: () => context.push('/pair'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.replay),
            title: const Text('Run setup again'),
            subtitle: Text(
              'Look, rooms, permissions and a sound check. Nothing is signed '
              'out.',
              style: theme.textTheme.bodySmall,
            ),
            onTap: () => showSetupAgain(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Help & setup guides'),
            subtitle: const Text(
              'UniFi API keys, RTSP for Reolink, Tapo, phone cameras, and more.',
            ),
            onTap: () => context.push('/help'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About'),
            subtitle: const Text('Version, changelog, licenses, and credits.'),
            onTap: () => context.push('/about'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(Icons.logout, color: theme.colorScheme.error),
            title: Text(
              isManualMode ? 'Reset setup' : 'Sign out',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            subtitle: Text(
              isManualMode
                  ? 'Remove manual cameras and return to setup.'
                  : 'Forget the saved Protect API key.',
            ),
            onTap: () => _confirmSignOut(context, ref, isManualMode),
          ),
        ],
      ),
    );
  }

  /// Copy for the OLED switch.
  ///
  /// The toggle stays usable in light mode — it is a property of the dark
  /// theme, not a mode of its own — so when light is on screen the subtitle has
  /// to say the flip won't show yet. [brightness] is the *rendered* brightness,
  /// which is what makes this honest under System: it reads light or dark from
  /// the OS rather than guessing from the stored ThemeMode.
  String _oledSubtitle(Brightness brightness, bool enabled) {
    final base = enabled
        ? 'Pure-black backgrounds — a black pixel emits no light on OLED'
        : 'Dark mode uses the standard petrol backgrounds';
    if (brightness == Brightness.dark) return base;
    return '$base. Applies once dark mode is active.';
  }

  // The threshold gates the card-border highlight on recent VARIATION in
  // sound level (how much the level swung over the last few seconds), not
  // on absolute loudness.
  /// The threshold is a fraction of the level meter, which measures sound
  /// relative to the room's own quiet level — so the copy talks about how
  /// far above quiet a card lights, not about absolute loudness.
  String _delayLabel(double seconds) => '${seconds.toStringAsFixed(1)} s';

  String _levelLabel(double v) {
    final pct = (v * 100).round();
    if (v < 0.2) {
      return 'High sensitivity ($pct%) — lights up on small sounds above the room\'s quiet level';
    }
    if (v < 0.4) {
      return 'Medium sensitivity ($pct%) — lights up on clear sounds like fussing or talking';
    }
    return 'Low sensitivity ($pct%) — lights up only on loud sounds like crying';
  }

  Future<void> _editLocalHost(
      BuildContext context, WidgetRef ref, String? current) async {
    final result = await _showEditAddressDialog(
      context,
      title: 'Console local address',
      initialValue: current,
      hint: '192.168.1.1',
      helperText: 'IP or hostname of the console on your home network.',
      validator: (v) => v.trim().isEmpty ? 'Required' : null,
    );
    if (result == null || result.value == null) return;
    await ref.read(authNotifierProvider.notifier).updateLocalHost(result.value!);
  }

  Future<void> _editRemoteHost(
    BuildContext context,
    WidgetRef ref,
    String? current, {
    required bool isUnifiMode,
  }) async {
    final result = await _showEditAddressDialog(
      context,
      title: isUnifiMode ? 'Console remote URL' : 'Remote address',
      initialValue: current,
      hint: '100.64.0.9 or nvr.tailnet.ts.net',
      helperText: isUnifiMode
          ? 'VPN/Tailscale address tried when the local address is '
              'unreachable. Leave empty or Clear to remove.'
          : 'VPN/Tailscale address of the NVR/host serving your streams. '
              'Camera URLs are re-pointed at it when the local address is '
              'unreachable. Leave empty or Clear to remove.',
      allowClear: true,
    );
    if (result == null) return;
    await ref.read(authNotifierProvider.notifier).updateRemoteHost(result.value);
  }

  Future<void> _editCameraRemoteUrl(
      BuildContext context, WidgetRef ref, ProtectCamera camera) async {
    final result = await _showEditAddressDialog(
      context,
      title: '${camera.name ?? 'Camera'} remote URL',
      initialValue: camera.remoteUrl,
      hint: 'rtsp://100.64.0.9:554/stream',
      helperText: 'VPN/Tailscale stream URL tried when the primary URL is '
          'unreachable. Leave empty or Clear to remove.',
      allowClear: true,
      validator: (v) {
        final value = v.trim();
        if (value.isEmpty) return null; // empty = clear
        final uri = Uri.tryParse(value);
        if (uri == null ||
            (uri.scheme != 'rtsp' && uri.scheme != 'rtsps') ||
            uri.host.isEmpty) {
          return 'Enter a valid rtsp:// or rtsps:// URL';
        }
        return null;
      },
    );
    if (result == null) return;
    // Empty string clears remoteUrl (see updateManualCamera semantics).
    await ref
        .read(cameraNotifierProvider.notifier)
        .updateManualCamera(camera.id, remoteUrl: result.value ?? '');
  }

  /// Single-field edit dialog. Returns:
  /// - null when cancelled
  /// - (value: non-empty string) when saved
  /// - (value: null) when cleared (or saved empty with [allowClear])
  Future<({String? value})?> _showEditAddressDialog(
    BuildContext context, {
    required String title,
    String? initialValue,
    String? hint,
    String? helperText,
    bool allowClear = false,
    String? Function(String value)? validator,
  }) async {
    final controller = TextEditingController(text: initialValue ?? '');
    final formKey = GlobalKey<FormState>();
    try {
      return await showDialog<({String? value})>(
        context: context,
        builder: (ctx) {
          void save() {
            if (formKey.currentState!.validate()) {
              final text = controller.text.trim();
              Navigator.of(ctx).pop((value: text.isEmpty ? null : text));
            }
          }

          return AlertDialog(
            title: Text(title),
            content: Form(
              key: formKey,
              child: TextFormField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: hint,
                  helperText: helperText,
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
                autocorrect: false,
                validator:
                    validator == null ? null : (v) => validator(v ?? ''),
                onFieldSubmitted: (_) => save(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              if (allowClear)
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop((value: null)),
                  child: const Text('Clear'),
                ),
              FilledButton(
                onPressed: save,
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _confirmSignOut(
      BuildContext context, WidgetRef ref, bool isManualMode) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isManualMode ? 'Reset setup?' : 'Sign out?'),
        content: Text(
          isManualMode
              ? 'Active monitoring will be stopped and your manually-added '
                  'cameras will be removed. You will return to the setup screen.'
              : 'Active monitoring will be stopped. You will need to re-enter '
                  'your Protect API key to sign back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isManualMode ? 'Reset' : 'Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // Stop monitoring before logout so the user doesn't end up logged out
    // with the foreground service + audio still running.
    await ref.read(sessionStarterProvider).stop();
    await ref.read(authNotifierProvider.notifier).logout();
  }
}

/// "When headphones or the car disconnect": play on, or go quiet.
class _OutputLossTile extends StatelessWidget {
  const _OutputLossTile({required this.value, required this.onChanged});

  final OutputLoss value;
  final ValueChanged<OutputLoss> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Icons.bluetooth_disabled),
        title: const Text('When headphones or the car disconnect'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              switch (value) {
                OutputLoss.keepPlaying =>
                  'The rooms go on playing from the phone, at the volume the '
                      'phone itself is set to.',
                OutputLoss.goQuiet =>
                  'Every room is muted until you press play. Roomtone keeps '
                      'listening and still tells you when a room drops.',
              },
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Spacing.sm),
            SegmentedButton<OutputLoss>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: OutputLoss.keepPlaying,
                  label: Text('Keep playing'),
                ),
                ButtonSegment(
                  value: OutputLoss.goQuiet,
                  label: Text('Go quiet'),
                ),
              ],
              selected: {value},
              onSelectionChanged: (s) {
                if (s.isNotEmpty) onChanged(s.first);
              },
            ),
            const SizedBox(height: Spacing.xs),
          ],
        ),
      );
}
