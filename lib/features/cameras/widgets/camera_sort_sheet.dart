import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/spacing.dart';
import '../models/camera_sort.dart';

/// Bottom sheet that picks how the camera selection list is ordered. Choices
/// apply immediately, so the list behind the sheet shows the result.
Future<void> showCameraSortSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CameraSortSheet(),
    );

class _CameraSortSheet extends ConsumerWidget {
  const _CameraSortSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: Spacing.md),
        child: RadioGroup<CameraSort>(
          groupValue: settings.cameraSort,
          onChanged: (sort) {
            if (sort != null) notifier.setCameraSort(sort);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                child: Text('Sort cameras', style: theme.textTheme.titleMedium),
              ),
              const SizedBox(height: Spacing.sm),
              const RadioListTile(
                value: CameraSort.custom,
                title: Text('Your order'),
                subtitle: Text('Drag rooms by their handle'),
              ),
              const RadioListTile(
                value: CameraSort.alphabetical,
                title: Text('A to Z'),
              ),
              const RadioListTile(
                value: CameraSort.recentlyUsed,
                title: Text('Recently used'),
              ),
              RadioListTile(
                value: CameraSort.mostUsed,
                title: const Text('Most used'),
                subtitle: Text(
                    'By sessions in the last ${settings.cameraSortDays} days'),
              ),
              if (settings.cameraSort == CameraSort.mostUsed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      Spacing.lg, 0, Spacing.lg, Spacing.sm),
                  child: Wrap(
                    spacing: Spacing.sm,
                    children: [
                      for (final days in kCameraSortDayChoices)
                        ChoiceChip(
                          label: Text('$days days'),
                          selectedColor: scheme.primaryContainer,
                          checkmarkColor: scheme.onPrimaryContainer,
                          labelStyle: days == settings.cameraSortDays
                              ? theme.textTheme.labelLarge
                                  ?.copyWith(color: scheme.onPrimaryContainer)
                              : null,
                          selected: days == settings.cameraSortDays,
                          onSelected: (_) => notifier.setCameraSortDays(days),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
