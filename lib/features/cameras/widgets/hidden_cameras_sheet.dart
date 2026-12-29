import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/widgets/look_page.dart';
import '../helpers/camera_ordering.dart';
import '../helpers/camera_subtitle.dart';
import '../providers/hidden_cameras_provider.dart';

/// "3 cameras hidden", for every way to the sheet.
String hiddenCamerasLabel(int count) =>
    '$count ${count == 1 ? 'camera' : 'cameras'} hidden';

/// Which cameras of the console are worth listing. Choices apply at once.
Future<void> showHiddenCamerasSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const HiddenCamerasSheet(),
    );

class HiddenCamerasSheet extends ConsumerWidget {
  const HiddenCamerasSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cameras = ref.watch(consoleCamerasProvider);
    final hidden = ref.watch(settingsProvider.select((s) => s.hiddenCameras));
    final inUse = ref.watch(roomsInUseProvider);
    final edge = context.isToy ? 16.0 : 20.0;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 0, edge, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Cameras to show',
                      style:
                          theme.textTheme.titleLarge?.copyWith(fontSize: 20),
                    ),
                  ),
                  Text(
                    'The others are left out wherever you choose rooms. '
                    'Nothing changes in UniFi Protect.',
                    style: lookSoft(context)
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            for (final camera in cameras)
              if (isHiddenCamera(camera, hidden) case final off)
                SwitchListTile(
                  key: ValueKey('show-${camera.id}'),
                  title: Text(cameraName(camera),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: !off && inUse.contains(camera.id)
                      ? const Text('In this session. Stop it to hide the room.')
                      : null,
                  value: !off,
                  // Showing one is always fine.
                  onChanged: !off && inUse.contains(camera.id)
                      ? null
                      : (show) => ref
                          .read(settingsProvider.notifier)
                          .setCameraHidden(camera.id, !show),
                ),
          ],
        ),
      ),
    );
  }
}

/// The quiet line below the rooms that leads to the sheet. Nothing without a
/// console, as other cameras are removed instead.
class HiddenCamerasLine extends ConsumerWidget {
  const HiddenCamerasLine({super.key, required this.nothingLeft});

  /// Every room is hidden, so this line is all there is.
  final bool nothingLeft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(consoleCamerasProvider).isEmpty) {
      return const SizedBox.shrink();
    }
    final count = ref.watch(hiddenCameraCountProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          if (nothingLeft)
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 4),
              child: Text(
                'Every camera is hidden.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          TextButton.icon(
            onPressed: () => showHiddenCamerasSheet(context),
            icon: Icon(
              count == 0
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 20,
            ),
            label: Text(
              nothingLeft
                  ? 'Choose what to show'
                  : count == 0
                      ? 'Hide cameras you don\'t use'
                      : '${hiddenCamerasLabel(count)} · Change',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
