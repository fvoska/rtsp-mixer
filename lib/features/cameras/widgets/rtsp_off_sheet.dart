import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/spacing.dart';
import 'picker_button.dart';

/// How to make a console camera usable. [onCheck] asks the console again.
Future<void> showRtspOffSheet(
  BuildContext context, {
  required AppLook look,
  required String name,
  required VoidCallback onCheck,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => _RtspOffSheet(
        look: look,
        name: name,
        onCheck: () {
          Navigator.of(sheet).pop();
          onCheck();
        },
        onHelp: () {
          Navigator.of(sheet).pop();
          context.push('/help');
        },
      ),
    );

class _RtspOffSheet extends StatelessWidget {
  const _RtspOffSheet({
    required this.look,
    required this.name,
    required this.onCheck,
    required this.onHelp,
  });

  final AppLook look;
  final String name;
  final VoidCallback onCheck;
  final VoidCallback onHelp;

  static const _steps = [
    'Open UniFi Protect and pick this camera.',
    'Go to Settings, then Advanced.',
    'Turn RTSP on for one quality. Low is enough for sound.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Switch on RTSP for $name', style: text.titleLarge),
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              'Roomtone gets its sound over RTSP. Your console offers none for '
              'this camera.',
              style: text.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Spacing.md),
            for (final (i, step) in _steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: MergeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Spacing.sm,
                    children: [
                      Text('${i + 1}.', style: text.titleMedium),
                      Expanded(child: Text(step, style: text.bodyLarge)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: Spacing.xs),
            Text(
              'Already on? Then the console did not answer in time. Checking '
              'again usually helps.',
              style: text.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Spacing.md),
            PickerButton(look: look, label: 'Check again', onPressed: onCheck),
            const SizedBox(height: Spacing.xs),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onHelp,
              child: const Text('More help'),
            ),
          ],
        ),
      ),
    );
  }
}
