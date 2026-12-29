import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/look_page.dart';
import '../models/google_backup_state.dart';
import '../providers/google_backup_provider.dart';

/// The button that leads to Google, and the way out while it takes long.
class ConnectGoogle extends ConsumerWidget {
  const ConnectGoogle({
    super.key,
    this.label = 'Connect Google',
    this.onConnected,
  });

  final String label;

  /// This button is gone by then, and the page may be too.
  final VoidCallback? onConnected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connecting =
        ref.watch(googleBackupProvider.select((s) => s.connecting));
    final backup = ref.read(googleBackupProvider.notifier);
    if (connecting) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LookGroup(children: [
            LookLine.busy('Waiting for Google. Choose your account there, then '
                'come back.'),
          ]),
          LookInset(
            child: OutlinedButton(
              onPressed: backup.cancelConnect,
              child: const Text('Cancel'),
            ),
          ),
        ],
      );
    }
    return LookInset(
      child: FilledButton.icon(
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          try {
            if (await backup.connect()) onConnected?.call();
          } on BackupException catch (e) {
            messenger
                .showSnackBar(SnackBar(content: Text(e.problem.words)));
          }
        },
        icon: const Icon(Icons.cloud_outlined),
        label: Text(label),
      ),
    );
  }
}

/// "Dec 29, 2026, 9:41 PM", as the phone writes it.
String backupTime(BuildContext context, DateTime at) {
  final words = MaterialLocalizations.of(context);
  final time = words.formatTimeOfDay(TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
  return '${words.formatMediumDate(at)}, ${at.year}, $time';
}
