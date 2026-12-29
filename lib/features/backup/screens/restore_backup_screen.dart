import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/look_page.dart';
import '../../transfer/models/settings_bundle.dart';
import '../../transfer/services/settings_transfer.dart';
import '../../transfer/widgets/take_over_dialog.dart';
import '../models/google_backup_state.dart';
import '../providers/google_backup_provider.dart';
import '../services/drive_backups.dart';
import '../widgets/backup_password_dialog.dart';
import '../widgets/connect_google.dart';

/// The backups in the account. Closes with the [SettingsBundle] that was put
/// in place.
class RestoreBackupScreen extends ConsumerStatefulWidget {
  const RestoreBackupScreen({super.key});

  @override
  ConsumerState<RestoreBackupScreen> createState() =>
      _RestoreBackupScreenState();
}

class _RestoreBackupScreenState extends ConsumerState<RestoreBackupScreen> {
  List<StoredBackup>? _backups;
  BackupProblem? _problem;

  /// The one that is being fetched or deleted.
  String? _busy;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(googleBackupProvider).connected) unawaited(_look());
  }

  Future<void> _look() async {
    if (_asking || !mounted) return;
    _asking = true;
    if (_problem != null) setState(() => _problem = null);
    try {
      final backups = await ref.read(googleBackupProvider.notifier).list();
      if (mounted) setState(() => _backups = backups);
    } on BackupException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      _asking = false;
    }
  }

  Future<void> _restore(StoredBackup stored) async {
    setState(() {
      _busy = stored.id;
      _problem = null;
    });
    final backups = ref.read(googleBackupProvider.notifier);
    try {
      final backup = await backups.open(stored);
      if (!mounted) return;
      setState(() => _busy = null);
      final opened = backup.locked == null
          ? (bundle: backup.settings, key: null)
          : await unlockBackup(context, backup);
      if (opened == null || !mounted) return;
      final done = await takeOverSettings(context, ref, opened.bundle,
          sessions: backup.sessions);
      if (!done) return;
      if (opened.key case final key?) await backups.useKey(key);
      if (mounted) Navigator.of(context).pop<SettingsBundle>(opened.bundle);
    } on BackupException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _delete(StoredBackup stored, bool own) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete the backup of ${stored.device}?'),
        content: Text(own
            ? 'It is gone for good. This device makes a new one when something '
                'changes, until you disconnect it.'
            : 'It is gone for good.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: lookDangerStyle(context),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = stored.id;
      _problem = null;
    });
    try {
      await ref.read(googleBackupProvider.notifier).delete(stored);
      if (mounted) {
        setState(() => _backups = [
              for (final b in _backups ?? const <StoredBackup>[])
                if (b.id != stored.id) b,
            ]);
      }
    } on BackupException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(googleBackupProvider);
    final listening = watchListening(ref);
    // Connected here, or found out only now that it was.
    ref.listen(googleBackupProvider.select((s) => s.connected), (_, now) {
      if (now && _backups == null) unawaited(_look());
    });
    final backups = _backups, problem = _problem;
    return LookPage(
      title: 'Restore a backup',
      children: [
        if (problem != null) LookNotice(problem.words),
        if (!state.connected || problem == BackupProblem.signInNeeded) ...[
          const LookText('Connect the Google account your backups are in.'),
          ConnectGoogle(onConnected: () => unawaited(_look())),
        ] else if (backups == null)
          if (problem == null)
            const LookGroup(children: [LookLine.busy('Looking for backups…')])
          else
            LookInset(
              child: OutlinedButton(
                onPressed: _look,
                child: const Text('Try again'),
              ),
            )
        else if (backups.isEmpty)
          LookText('There is no backup of Roomtone in '
              '${state.account ?? 'this account'}.')
        else ...[
          LookText(listening
              ? 'Stop listening first: other settings would cut the sound off.'
              : 'You see what is in it before anything changes.'),
          LookGroup(children: [
            for (final b in backups)
              _row(context, b,
                  own: b.deviceId != null && b.deviceId == state.deviceId,
                  listening: listening),
          ]),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, StoredBackup b,
          {required bool own, required bool listening}) =>
      ListTile(
        enabled: !listening && _busy == null,
        leading: _busy == b.id
            ? const SizedBox.square(
                dimension: 24, child: Center(child: LookSpinner()))
            : const Icon(Icons.cloud_outlined),
        title: Text(own ? '${b.device} (this device)' : b.device),
        subtitle: Text(backupTime(context, b.at)),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline_rounded),
          tooltip: 'Delete the backup of ${b.device}',
          onPressed: _busy == null ? () => _delete(b, own) : null,
        ),
        onTap: () => _restore(b),
      );
}
