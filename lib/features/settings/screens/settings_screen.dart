import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/widgets/look_page.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/providers/hidden_cameras_provider.dart';
import '../../cameras/widgets/hidden_cameras_sheet.dart';
import '../../monitoring/helpers/session_starter.dart';
import '../../onboarding/helpers/setup_again.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../../toy/models/channel_dress.dart';
import '../widgets/settings_card.dart';
import 'start_settings_screen.dart';

/// The first level: a card for every page of settings, which says how things
/// are set right now, so that most visits need no second level.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);
    final authState = ref.watch(authNotifierProvider).value;
    final usesConsole = authState?.usesConsole ?? false;
    final isManualMode = authState?.isManualMode ?? false;
    final manualCount = ref.watch(manualCamerasProvider).length;
    final hiddenCount = ref.watch(hiddenCameraCountProvider);
    final hostState = ref.watch(peerHostProvider);
    void open(String page) => context.go('/settings/$page');

    return LookPage(
      title: 'Settings',
      children: [
        SettingsCards(
          children: [
            SettingsCard(
              icon: Icons.palette_outlined,
              plastic: ToyPlastic.grape,
              title: 'Appearance',
              subtitle: _appearance(settings),
              onTap: () => open('appearance'),
            ),
            SettingsCard(
              icon: Icons.graphic_eq_rounded,
              plastic: ToyPlastic.tomato,
              title: 'Listening',
              subtitle: [
                settings.streamMode == StreamMode.realtime
                    ? 'Realtime'
                    : 'Buffered',
                'lights up at ${(settings.levelThreshold * 100).round()}%',
                if (settings.batterySaverMode) 'battery saver on',
              ].join(', '),
              onTap: () => open('listening'),
            ),
            if (usesConsole || manualCount > 0)
              SettingsCard(
                icon: Icons.videocam_outlined,
                plastic: ToyPlastic.sky,
                title: 'Cameras',
                subtitle: [
                  if (usesConsole)
                    'Console at ${authState?.host ?? 'an unknown address'}'
                  else
                    manualCount == 1
                        ? '1 added by address'
                        : '$manualCount added by address',
                  if (hiddenCount > 0) hiddenCamerasLabel(hiddenCount),
                ].join(', '),
                onTap: () => open('cameras'),
              ),
            SettingsCard(
              icon: Icons.phone_android_rounded,
              plastic: ToyPlastic.leaf,
              title: 'Phones',
              subtitle: hostState.isRunning
                  ? 'Sharing microphone as "${hostState.name}"'
                  : 'Use as a camera, or pair one',
              onTap: () => open('phones'),
            ),
            SettingsCard(
              icon: Icons.login_rounded,
              plastic: ToyPlastic.sunflower,
              title: 'When Roomtone opens',
              subtitle: startPageTexts
                  .firstWhere((t) => t.$1 == settings.startPage)
                  .$2,
              onTap: () => open('start'),
            ),
          ],
        ),
        LookGroup(
          title: 'Roomtone',
          children: [
            LookLink(
              icon: Icons.sync_alt_rounded,
              title: 'Copy settings',
              subtitle: 'With a QR code or a file',
              onTap: () => context.push('/copy'),
            ),
            LookLink(
              icon: Icons.replay_rounded,
              title: 'Run setup again',
              subtitle: 'Nothing is signed out',
              onTap: () => showSetupAgain(context),
            ),
            LookLink(
              icon: Icons.help_outline_rounded,
              title: 'Help & setup guides',
              subtitle: 'UniFi, RTSP cameras, phones, VPN',
              onTap: () => context.push('/help'),
            ),
            LookLink(
              icon: Icons.notes_rounded,
              title: 'Logs',
              subtitle: 'To find out what went wrong',
              onTap: () => open('logs'),
            ),
            LookLink(
              icon: Icons.info_outline_rounded,
              title: 'About',
              subtitle: 'Version, changelog, licenses',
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

  static String _appearance(AppSettings s) => [
        appLookLabel(s.look),
        s.colors.isOwn ? 'own colours' : s.colors.theme.label,
        if (s.themeMode == ThemeMode.light) 'light',
        if (s.themeMode == ThemeMode.dark) s.oledDark ? 'OLED black' : 'dark',
      ].join(', ');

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
