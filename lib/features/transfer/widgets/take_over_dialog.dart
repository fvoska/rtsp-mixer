import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/spacing.dart';
import '../../monitoring/models/session.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../models/settings_bundle.dart';
import '../services/settings_transfer.dart';

/// What is in [bundle], in words.
List<String> describeSettings(SettingsBundle bundle, {int sessions = 0}) {
  final access = bundle.access, dressed = bundle.dresses.length;
  final byAddress = access?.cameras.length ?? 0;
  return [
    'Look, sound and listening settings',
    if (dressed > 0)
      dressed == 1 ? 'How 1 room is dressed up' : 'How $dressed rooms are dressed up',
    if (access != null && access.hasConsole)
      'Your UniFi console at ${access.host}, with its key',
    if (byAddress > 0)
      byAddress == 1
          ? '1 camera with its address'
          : '$byAddress cameras with their addresses',
    if (access != null && bundle.selected.isNotEmpty) 'Which rooms are on',
    if (sessions > 0)
      sessions == 1
          ? '1 past session, added to those here'
          : '$sessions past sessions, added to those here',
  ];
}

/// Says what [bundle] brings and puts it in place when the person agrees.
/// True when it did. A backup of one's own brings [sessions] as well.
Future<bool> takeOverSettings(
    BuildContext context, WidgetRef ref, SettingsBundle bundle,
    {List<Session> sessions = const []}) async {
  final transfer = ref.read(settingsTransferProvider);
  // The page may be gone before everything is in place.
  final history = ref.read(sessionHistoryProvider.notifier);
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String words) =>
      messenger?.showSnackBar(SnackBar(content: Text(words)));
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Use these settings?'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: Spacing.sm,
        children: [
          for (final line in describeSettings(bundle, sessions: sessions.length))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Spacing.sm,
              children: [
                const Icon(Icons.check_rounded, size: 20),
                Expanded(child: Text(line)),
              ],
            ),
          Text(
            transfer.replacesConsole(bundle)
                ? 'They replace the settings on this phone, and the console it '
                    'uses now.'
                : 'They replace the settings on this phone. Cameras you added '
                    'here stay.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Use them'),
        ),
      ],
    ),
  );
  if (sure != true) return false;
  try {
    if (await transfer.apply(bundle)) {
      await history.adoptPast(sessions);
      say('Settings copied to this phone');
      return true;
    }
    say('Stop listening first, then try again.');
  } catch (e) {
    appLog('SETTINGS', 'Could not take over settings: $e');
    say('That did not work. Logs has the details.');
  }
  return false;
}
