import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/look_page.dart';
import '../../transfer/services/settings_transfer.dart';
import '../models/google_backup_state.dart';
import '../providers/google_backup_provider.dart';
import '../widgets/backup_password_dialog.dart';
import '../widgets/connect_google.dart';

/// Settings and past sessions in the person's own Google account.
class GoogleBackupScreen extends ConsumerWidget {
  const GoogleBackupScreen({super.key});

  Future<void> _cameras(BuildContext context, WidgetRef ref, bool on) async {
    if (on) {
      await chooseBackupPassword(context);
    } else {
      await ref.read(googleBackupProvider.notifier).leaveCamerasOut();
    }
  }

  Future<void> _disconnect(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect Google?'),
        content: const Text(
          'This device makes no more backups. Those in your Google account '
          'stay there.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (sure == true) await ref.read(googleBackupProvider.notifier).disconnect();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(googleBackupProvider);
    final listening = watchListening(ref);
    final signIn = state.problem == BackupProblem.signInNeeded;
    return LookPage(
      title: 'Google backup',
      children: [
        const LookText(
          'A copy of your settings and past sessions in your own Google '
          'account, for the day this device is lost or replaced. It lies in a '
          'hidden folder that only Roomtone uses.',
        ),
        if (!state.connected)
          ConnectGoogle(
            // Without a password the cameras stay out of it.
            onConnected: () {
              if (context.mounted) unawaited(chooseBackupPassword(context));
            },
          )
        else ...[
          if (state.problem case final problem?) LookNotice(problem.words),
          if (signIn) const ConnectGoogle(label: 'Connect again'),
          LookGroup(
            title: 'Backup',
            note: 'Backups happen by themselves after a change and after a '
                'session, never while you listen. Paired phones, session logs '
                'and volumes are not included.',
            children: [
              LookLine(
                state.account ?? 'Connected to your Google account',
                icon: Icons.account_circle_outlined,
              ),
              if (state.saving)
                const LookLine.busy('Backing up…')
              else
                LookLine(
                  switch (state.lastAt) {
                    final at? => 'Last backup: ${backupTime(context, at)}',
                    null => 'No backup yet',
                  },
                  icon: Icons.cloud_done_outlined,
                ),
              SwitchListTile(
                title: const Text('Include your cameras'),
                subtitle: Text(state.withCameras
                    ? 'Addresses, the console’s API key and camera passwords '
                        'are locked with your password.'
                    : 'You would have to connect them again after restoring. '
                        'Including them takes a password.'),
                value: state.withCameras,
                onChanged: (on) => _cameras(context, ref, on),
              ),
              if (state.withCameras)
                LookLink(
                  icon: Icons.key_outlined,
                  title: 'Change the password',
                  subtitle: 'For the next backups of this device.',
                  onTap: () => chooseBackupPassword(context),
                ),
            ],
          ),
          if (!signIn)
            LookInset(
              child: FilledButton.icon(
                onPressed: state.saving || listening
                    ? null
                    : ref.read(googleBackupProvider.notifier).backUp,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Back up now'),
              ),
            ),
          LookGroup(
            title: 'In your account',
            children: [
              LookLink(
                icon: Icons.settings_backup_restore_rounded,
                title: 'Restore or delete a backup',
                subtitle: 'Every device has one of its own.',
                onTap: () => context.push('/backup/restore'),
              ),
            ],
          ),
          LookInset(
            child: OutlinedButton(
              onPressed: () => _disconnect(context, ref),
              child: const Text('Disconnect'),
            ),
          ),
        ],
      ],
    );
  }
}
