import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/widgets/fluid_grid.dart';
import '../../auth/providers/auth_provider.dart';
import '../helpers/camera_ordering.dart';
import '../helpers/camera_subtitle.dart';
import '../models/camera_sort.dart';
import '../models/protect_camera.dart';
import '../providers/camera_provider.dart';
import '../providers/ordered_cameras_provider.dart';
import 'add_rtsp_camera_dialog.dart';
import 'camera_sort_sheet.dart';
import 'camera_source_badge.dart';

/// Width at which the picker switches from a list to a grid.
const double _wideFrom = 600;

enum _AddCameraKind { rtsp, phone }

/// Idle state: pick cameras to monitor + Start Monitoring.
class CameraPicker extends ConsumerWidget {
  const CameraPicker({super.key, required this.onStart});

  final Future<void> Function() onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cameraState = ref.watch(cameraNotifierProvider);
    // Manual-only setups have no Unifi console to refresh against.
    final isManualMode =
        ref.watch(authNotifierProvider).value?.isManualMode ?? false;
    final canRefresh = !isManualMode;
    final cameras = ref.watch(orderedCamerasProvider);
    final (sort, sortDays) = ref.watch(
        settingsProvider.select((s) => (s.cameraSort, s.cameraSortDays)));

    void refresh() {
      final host = ref.read(authNotifierProvider).value?.host;
      if (host != null) {
        ref.read(cameraNotifierProvider.notifier).loadCameras(host);
      }
    }

    return cameraState.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('Error: $e',
            style: TextStyle(color: theme.colorScheme.error)),
      ),
      data: (state) {
        if (state.cameras.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.videocam_off_outlined,
                      size: 64,
                      color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(height: Spacing.lg),
                  Text('No cameras yet',
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    isManualMode
                        ? 'Add a camera by entering its RTSP stream URL, or '
                            'pair a spare phone as a camera.'
                        : 'Add an RTSP URL manually, pair a spare phone as a '
                            'camera, or enable RTSP on a Protect camera and '
                            'refresh.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  FilledButton.icon(
                    onPressed: () =>
                        showAddRtspCameraDialog(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('Add RTSP camera'),
                  ),
                  const SizedBox(height: Spacing.sm),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/pair'),
                    icon: const Icon(Icons.phone_android),
                    label: const Text('Add phone camera'),
                  ),
                  if (canRefresh) ...[
                    const SizedBox(height: Spacing.sm),
                    TextButton.icon(
                      onPressed: refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Refresh'),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.lg, Spacing.lg, Spacing.lg, Spacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose cameras to monitor',
                          style: theme.textTheme.bodyLarge,
                        ),
                        if (cameras.length > 1)
                          Text(
                            cameraSortLabel(sort, sortDays),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (cameras.length > 1)
                    IconButton(
                      icon: const Icon(Icons.sort),
                      tooltip: 'Sort cameras',
                      onPressed: () => showCameraSortSheet(context),
                    ),
                  PopupMenuButton<_AddCameraKind>(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add camera',
                    onSelected: (kind) => switch (kind) {
                      _AddCameraKind.rtsp =>
                        showAddRtspCameraDialog(context, ref),
                      _AddCameraKind.phone => context.push('/pair'),
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: _AddCameraKind.rtsp,
                        child: ListTile(
                          leading: Icon(Icons.link),
                          title: Text('Add RTSP camera'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: _AddCameraKind.phone,
                        child: ListTile(
                          leading: Icon(Icons.phone_android),
                          title: Text('Add phone camera'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                  if (canRefresh)
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh cameras',
                      onPressed: refresh,
                    ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide =
                      constraints.maxWidth >= _wideFrom;
                  if (sort == CameraSort.custom && cameras.length > 1) {
                    // Dragging needs a single column, so the wide layout
                    // shows a list too while the order is the user's own.
                    return Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: ReorderableListView.builder(
                          buildDefaultDragHandles: false,
                          itemCount: cameras.length,
                          onReorderItem: (from, to) => ref
                              .read(settingsProvider.notifier)
                              .setCameraOrder(reorderedIds(
                                [for (final c in cameras) c.id],
                                from: from,
                                to: to,
                                saved: ref.read(settingsProvider).cameraOrder,
                              )),
                          itemBuilder: (_, i) => Row(
                            key: ValueKey(cameras[i].id),
                            children: [
                              ReorderableDragStartListener(
                                index: i,
                                child: SizedBox.square(
                                  dimension: Touch.target,
                                  child: Icon(
                                    Icons.drag_indicator,
                                    semanticLabel:
                                        'Move ${cameras[i].name ?? 'camera'}',
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _CameraPickerRow(
                                  camera: cameras[i],
                                  selected:
                                      state.selectedIds.contains(cameras[i].id),
                                  showSource: state.hasMixedSources,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  if (!isWide) {
                    return ListView.builder(
                      itemCount: cameras.length,
                      itemBuilder: (_, i) => _CameraPickerRow(
                        camera: cameras[i],
                        selected: state.selectedIds.contains(cameras[i].id),
                        showSource: state.hasMixedSources,
                      ),
                    );
                  }
                  final available = constraints.maxWidth - Spacing.lg * 2;
                  final grid = fluidGrid(
                    available: available,
                    targetMax: 280,
                    floor: 220,
                    spacing: Spacing.md,
                  );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                        Spacing.lg, 0, Spacing.lg, Spacing.lg),
                    child: Wrap(
                      spacing: Spacing.md,
                      runSpacing: Spacing.md,
                      children: [
                        for (final cam in cameras)
                          SizedBox(
                            width: grid.itemWidth,
                            child: _CameraPickerTile(
                              camera: cam,
                              selected: state.selectedIds.contains(cam.id),
                              showSource: state.hasMixedSources,
                              onToggle: () => ref
                                  .read(cameraNotifierProvider.notifier)
                                  .toggleCamera(cam.id),
                              onDelete: cam.isLocallyManaged
                                  ? () => ref
                                      .read(cameraNotifierProvider.notifier)
                                      .removeLocalCamera(cam.id)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (state.hasPerformanceRisk)
              Container(
                width: double.infinity,
                color: theme.colorScheme.tertiaryContainer,
                padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg, vertical: Spacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.warning_amber_outlined,
                      size: 18,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(
                        'More than 2 cameras may degrade performance and battery life.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg, vertical: Spacing.md),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start monitoring'),
                    onPressed: state.canStartMonitoring ? () => onStart() : null,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One checkable row of the idle picker's list.
class _CameraPickerRow extends ConsumerWidget {
  const _CameraPickerRow({
    required this.camera,
    required this.selected,
    required this.showSource,
  });

  final ProtectCamera camera;
  final bool selected;
  final bool showSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cameraNotifierProvider.notifier);
    return CheckboxListTile(
      value: selected,
      onChanged: (_) => notifier.toggleCamera(camera.id),
      title: Row(
        children: [
          Flexible(
            child: Text(
              camera.name ?? 'Unnamed Camera',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (showSource) ...[
            const SizedBox(width: Spacing.sm),
            CameraSourceBadge(source: camera.source),
          ],
        ],
      ),
      subtitle: Text(
        cameraSubtitle(camera),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      secondary: camera.isLocallyManaged
          ? IconButton(
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              tooltip: 'Remove camera',
              onPressed: () => notifier.removeLocalCamera(camera.id),
            )
          : Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: camera.isConnected
                    ? context.statusColors.live
                    : context.statusColors.offline,
              ),
            ),
    );
  }
}

/// Wide-layout checkable camera tile used by the idle picker grid.
class _CameraPickerTile extends StatelessWidget {
  const _CameraPickerTile({
    required this.camera,
    required this.selected,
    required this.onToggle,
    this.showSource = false,
    this.onDelete,
  });

  final ProtectCamera camera;
  final bool selected;
  final bool showSource;
  final VoidCallback onToggle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;
    final subtitle = cameraSubtitle(camera);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.4)
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onToggle,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.all(Spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Checkbox(
                value: selected,
                onChanged: (_) => onToggle(),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            camera.name ?? 'Unnamed Camera',
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showSource) ...[
                          const SizedBox(width: Spacing.xs),
                          CameraSourceBadge(source: camera.source),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (camera.isUnifi) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: camera.isConnected
                                  ? context.statusColors.live
                                  : context.statusColors.offline,
                            ),
                          ),
                          const SizedBox(width: Spacing.xs),
                        ],
                        Flexible(
                          child: Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: theme.colorScheme.error,
                  ),
                  tooltip: 'Remove camera',
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
