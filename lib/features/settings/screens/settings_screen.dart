import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/widgets/look_page.dart';
import '../../auth/models/auth_state.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_subtitle.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/hidden_cameras_provider.dart';
import '../../cameras/widgets/hidden_cameras_sheet.dart';
import '../../landing/models/start_page.dart';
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

  static const _startPages = [
    (StartPage.cameras, 'Home cameras', 'With the rooms of last time'),
    (StartPage.phones, 'Paired phones', 'To listen to a phone, also far away'),
    (StartPage.microphone, 'Microphone', 'To leave this phone in the room'),
    (StartPage.landing, 'Landing page', 'To choose each time'),
  ];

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
    final hiddenCount = ref.watch(hiddenCameraCountProvider);

    return LookPage(
      title: 'Settings',
      children: [
        LookGroup(
          title: 'Appearance',
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  LookPicker(look: settings.look, onPick: notifier.setLook),
                  // Labels only: with icons the three segments overflow on a
                  // ~320dp phone.
                  SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                          value: ThemeMode.system, label: Text('System')),
                      ButtonSegment(
                          value: ThemeMode.light, label: Text('Light')),
                      ButtonSegment(
                          value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      notifier.setThemeMode(selection.first);
                    },
                  ),
                ],
              ),
            ),
            SwitchListTile(
              title: const Text('OLED black'),
              subtitle:
                  Text(_oledSubtitle(theme.brightness, settings.oledDark)),
              value: settings.oledDark,
              onChanged: notifier.setOledDark,
            ),
            if (_onAndroid)
              SwitchListTile(
                title: const Text('App icon and splash match'),
                subtitle: Text(settings.matchLauncher
                    ? 'Both follow the look. The icon changes after you leave '
                        'the app, not while it is listening, and may move on '
                        'your home screen.'
                    : 'Always the Playful icon and splash.'),
                value: settings.matchLauncher,
                onChanged: notifier.setMatchLauncher,
              ),
          ],
        ),
        LookGroup(
          title: 'When Roomtone opens',
          note: 'It opens ready and waits for you to start. If it was '
              'listening or sharing when it closed, it goes on with that.',
          children: [
            RadioGroup<StartPage>(
              groupValue: settings.startPage,
              onChanged: (page) {
                if (page != null) notifier.setStartPage(page);
              },
              child: Column(
                children: [
                  for (final (page, title, line) in _startPages)
                    RadioListTile(
                      value: page,
                      title: Text(title),
                      subtitle: Text(line),
                    ),
                ],
              ),
            ),
          ],
        ),
        LookGroup(
          title: 'Listening',
          note: 'Changing the stream mode, a buffer or RTSP reconnects the '
              'rooms that are playing.',
          children: [
            if (_onAndroid)
              _Choice<OutputLoss>(
                title: 'When headphones or the car disconnect',
                explanation: switch (settings.outputLoss) {
                  OutputLoss.keepPlaying =>
                    'The rooms go on playing from the phone, at the volume '
                        'the phone itself is set to.',
                  OutputLoss.goQuiet =>
                    'Every room is muted until you press play. Roomtone keeps '
                        'listening and still tells you when a room drops.',
                },
                options: const {
                  OutputLoss.keepPlaying: 'Keep playing',
                  OutputLoss.goQuiet: 'Go quiet',
                },
                value: settings.outputLoss,
                onChanged: notifier.setOutputLoss,
              ),
            if (_onAndroid)
              SwitchListTile(
                title: const Text('Warn when the phone is turned down'),
                subtitle: const Text(
                    'When its media volume is below 20% while listening.'),
                value: settings.warnLowVolume,
                onChanged: notifier.setWarnLowVolume,
              ),
            SwitchListTile(
              title: const Text('Battery saver'),
              subtitle: Text(settings.batterySaverMode
                  ? 'Meters and stream details are off, and pictures on Auto are low quality. The audio streaming and auto-reconnect keep running.'
                  : 'Turns the meters off and keeps pictures on Auto at low '
                      'quality, so the phone does less at night.'),
              value: settings.batterySaverMode,
              onChanged: notifier.setBatterySaverMode,
            ),
            _Choice<StreamMode>(
              title: 'Stream mode',
              explanation: settings.streamMode == StreamMode.realtime
                  ? 'Realtime — lowest delay. Plays straight through WiFi '
                      'jitter and quietly speeds up to stay at the live edge.'
                  : 'Buffered — holds '
                      '${_delayLabel(settings.bufferedDelaySeconds)} of audio '
                      'so a flaky WiFi never interrupts; always that far '
                      'behind live.',
              options: const {
                StreamMode.realtime: 'Realtime',
                StreamMode.buffered: 'Buffered',
              },
              value: settings.streamMode,
              onChanged: notifier.setStreamMode,
            ),
            if (settings.streamMode == StreamMode.buffered)
              _Amount(
                title: 'Buffer delay',
                reading: _delayLabel(settings.bufferedDelaySeconds),
                explanation: 'How far behind live the rooms play, and how '
                    'much is refilled after a dropout.',
                value: settings.bufferedDelaySeconds,
                min: kMinBufferedDelaySeconds,
                max: kMaxBufferedDelaySeconds,
                // 0.5 s steps from 0.5 s to 5 s.
                divisions: 9,
                onChanged: (v) =>
                    notifier.setBufferedDelaySeconds((v * 2).round() / 2.0),
              ),
            _Amount(
              title: 'Audio buffer',
              reading: '${(settings.audioBufferSeconds * 1000).round()} ms',
              explanation: settings.audioBufferSeconds <= 0.2
                  ? 'Low latency. Choose more if the sound crackles.'
                  : settings.audioBufferSeconds <= 0.5
                      ? 'Balanced. Choose more if the sound crackles.'
                      : 'Smooth, and a little later than live.',
              value: settings.audioBufferSeconds,
              min: 0.1,
              max: 1.0,
              divisions: 9,
              onChanged: (v) =>
                  notifier.setAudioBufferSeconds((v * 100).round() / 100.0),
            ),
            SwitchListTile(
              title: const Text('Use plain RTSP'),
              subtitle: Text(settings.useRtsp
                  ? 'Not encrypted (port 7447). Less work for the phone, may '
                      'reduce crackling.'
                  : 'Encrypted RTSPS with SRTP (port 7441).'),
              value: settings.useRtsp,
              onChanged: notifier.setUseRtsp,
            ),
          ],
        ),
        LookGroup(
          title: 'Sound in a room',
          children: [
            _Amount(
              title: 'Activity trigger',
              reading: '${(settings.levelThreshold * 100).round()}%',
              explanation: _levelLabel(settings.levelThreshold),
              value: settings.levelThreshold
                  .clamp(kMinLevelThreshold, kMaxLevelThreshold),
              min: kMinLevelThreshold,
              max: kMaxLevelThreshold,
              divisions: 18,
              onChanged: notifier.setLevelThreshold,
            ),
          ],
        ),
        if (showConnectionSection)
          LookGroup(
            title: 'Connection',
            children: [
              if (isUnifiMode)
                LookLink(
                  icon: Icons.lan_outlined,
                  title: 'Console local address',
                  subtitle: authState.host ?? 'Not set',
                  trailing: Icons.edit_outlined,
                  onTap: () => _editLocalHost(context, ref, authState.host),
                ),
              if (ref.watch(consoleCamerasProvider).isNotEmpty)
                LookLink(
                  icon: Icons.visibility_outlined,
                  title: 'Cameras to show',
                  subtitle: hiddenCount == 0
                      ? 'All. Hide the ones you never listen to.'
                      : hiddenCamerasLabel(hiddenCount),
                  onTap: () => showHiddenCamerasSheet(context),
                ),
              // Global remote address: in Unifi mode it's the console's
              // remote URL; in manual mode it rehosts every camera's stream
              // URL as a fallback candidate (NVR-style setups).
              LookLink(
                icon: Icons.vpn_lock_outlined,
                title: isUnifiMode ? 'Console remote URL' : 'Remote address',
                subtitle: authState?.remoteHost ?? 'Not set',
                trailing: Icons.edit_outlined,
                onTap: () => _editRemoteHost(
                  context,
                  ref,
                  authState?.remoteHost,
                  isUnifiMode: isUnifiMode,
                ),
              ),
              for (final camera in manualCameras)
                LookLink(
                  icon: Icons.videocam_outlined,
                  title: '${cameraName(camera)} remote URL',
                  subtitle: _withoutLogin(camera.remoteUrl) ?? 'Not set',
                  trailing: Icons.edit_outlined,
                  onTap: () => _editCameraRemoteUrl(context, ref, camera),
                ),
            ],
          ),
        LookGroup(
          title: 'Phones',
          children: [
            LookLink(
              icon: Icons.mic_none_rounded,
              title: 'Use this phone as a camera',
              subtitle: hostState.isRunning
                  ? 'Sharing microphone as "${hostState.name}"'
                  : 'Share this phone\'s microphone with another phone.',
              onTap: () => context.push('/host'),
            ),
            LookLink(
              icon: Icons.phone_android_rounded,
              title: 'Pair a spare phone',
              subtitle:
                  'Find a phone sharing its microphone and add it as a camera.',
              onTap: () => context.push('/pair'),
            ),
          ],
        ),
        LookGroup(
          title: 'Roomtone',
          children: [
            LookLink(
              icon: Icons.sync_alt_rounded,
              title: 'Copy settings',
              subtitle: 'Give them to another phone with a QR code, or save '
                  'them to a file.',
              onTap: () => context.push('/copy'),
            ),
            LookLink(
              icon: Icons.replay_rounded,
              title: 'Run setup again',
              subtitle: 'Look, rooms, permissions and a sound check. Nothing '
                  'is signed out.',
              onTap: () => showSetupAgain(context),
            ),
            LookLink(
              icon: Icons.help_outline_rounded,
              title: 'Help & setup guides',
              subtitle: 'UniFi API keys, RTSP for Reolink, Tapo, phone '
                  'cameras, and more.',
              onTap: () => context.push('/help'),
            ),
            LookLink(
              icon: Icons.info_outline_rounded,
              title: 'About',
              subtitle: 'Version, changelog, licenses, and credits.',
              onTap: () => context.push('/about'),
            ),
            ListTile(
              leading: Icon(Icons.logout_rounded, color: theme.colorScheme.error),
              title: Text(
                isManualMode ? 'Reset setup' : 'Sign out',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              subtitle: Text(isManualMode
                  ? 'Remove manual cameras and return to setup.'
                  : 'Forget the saved Protect API key.'),
              onTap: () => _confirmSignOut(context, ref, isManualMode),
            ),
          ],
        ),
      ],
    );
  }

  /// A camera's address without the login many cameras want in it.
  static String? _withoutLogin(String? url) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !url.contains('@')) return url;
    // A login that breaks the address cannot be cut out of it for certain.
    return uri.userInfo.isEmpty ? 'Set' : uri.replace(userInfo: '').toString();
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

  String _delayLabel(double seconds) => '${seconds.toStringAsFixed(1)} s';

  /// The threshold is a fraction of the level meter, which measures sound
  /// relative to the room's own quiet level, so the copy talks about how far
  /// above quiet a room lights up, not about absolute loudness.
  String _levelLabel(double v) {
    if (v < 0.2) {
      return 'High sensitivity: a room lights up on small sounds above its '
          'quiet level.';
    }
    if (v < 0.4) {
      return 'Medium sensitivity: a room lights up on clear sounds like '
          'fussing or talking.';
    }
    // A cry can read as little as 0.7 where the meter has seen louder.
    if (v < 0.7) {
      return 'Low sensitivity: a room lights up only on loud sounds like '
          'crying.';
    }
    return 'Very low sensitivity: a room lights up only on its loudest sounds. '
        'Some crying may not be enough.';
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
            scrollable: true,
            title: Text(title),
            content: Form(
              key: formKey,
              child: TextFormField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: hint,
                  helperText: helperText,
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
          FilledButton(
            style: lookDangerStyle(ctx),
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

/// A setting with a few answers side by side, and what the chosen one means.
class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.explanation,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String explanation;
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => _Setting(
        title: title,
        explanation: explanation,
        control: SegmentedButton<T>(
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          segments: [
            for (final MapEntry(:key, :value) in options.entries)
              ButtonSegment(value: key, label: Text(value)),
          ],
          selected: {value},
          onSelectionChanged: (s) {
            if (s.isNotEmpty) onChanged(s.first);
          },
        ),
      );
}

/// A setting on a slider, with its [reading] beside the title.
class _Amount extends StatelessWidget {
  const _Amount({
    required this.title,
    required this.reading,
    required this.explanation,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String title;
  final String reading;
  final String explanation;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => _Setting(
        title: title,
        reading: reading,
        explanation: explanation,
        control: Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: reading,
          semanticFormatterCallback: (_) => reading,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          onChanged: onChanged,
        ),
      );
}

class _Setting extends StatelessWidget {
  const _Setting({
    required this.title,
    required this.explanation,
    required this.control,
    this.reading,
  });

  final String title;
  final String? reading;
  final String explanation;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final tile = ListTileTheme.of(context);
    return Padding(
      padding: (tile.contentPadding ?? EdgeInsets.zero)
          .add(const EdgeInsets.symmetric(vertical: 12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(child: Text(title, style: tile.titleTextStyle)),
              if (reading case final reading?)
                Text(reading, style: tile.titleTextStyle),
            ],
          ),
          Text(explanation, style: tile.subtitleTextStyle),
          const SizedBox(height: 10),
          control,
        ],
      ),
    );
  }
}
