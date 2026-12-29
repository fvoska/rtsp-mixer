import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/toy_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../helpers/camera_ordering.dart';
import '../helpers/camera_subtitle.dart';
import '../models/camera_sort.dart';
import '../models/protect_camera.dart';
import '../providers/camera_provider.dart';
import '../providers/camera_state.dart';
import '../providers/ordered_cameras_provider.dart';
import 'add_rtsp_camera_dialog.dart';
import 'delete_camera_dialog.dart';
import 'hidden_cameras_sheet.dart';
import 'nothing_plugged_in.dart';
import 'picker_button.dart';
import 'picker_header.dart';
import 'room_list.dart';
import 'room_row.dart';
import 'rooms_missing.dart';
import 'rtsp_off_sheet.dart';

/// The Monitor tab while nothing runs: choose rooms and start listening.
class CameraPicker extends ConsumerWidget {
  const CameraPicker({super.key, required this.onStart});

  final Future<void> Function() onStart;

  /// Asks for the list again. In a manual-only setup that is what this phone
  /// has stored; with a console it is also what the console says now.
  void _load(WidgetRef ref) {
    final auth = ref.read(authNotifierProvider).value;
    unawaited(ref
        .read(cameraNotifierProvider.notifier)
        .loadCameras(auth?.host, auth?.remoteHost)
        .catchError((Object e) => appLog('CAM', 'Loading cameras failed: $e')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(settingsProvider.select((s) => s.look));
    final manual = ref.watch(authNotifierProvider).value?.isManualMode ?? false;
    void load() => _load(ref);
    // Manual-only setups have no console to refresh against.
    final refresh = manual ? null : load;

    return ref.watch(cameraNotifierProvider).when(
          loading: () => RoomsLoading(look: look, onRetry: load),
          error: (e, _) => RoomsFailed(look: look, error: e, onRetry: load),
          data: (state) => state.cameras.isEmpty
              ? NothingPluggedIn(
                  look: look,
                  onAddCamera: () => showAddRtspCameraDialog(context, ref),
                  onPairPhone: () => context.push('/pair'),
                  onRefresh: refresh,
                )
              : _Rooms(
                  look: look,
                  state: state,
                  onRefresh: refresh,
                  onStart: onStart,
                ),
        );
  }
}

class _Rooms extends ConsumerWidget {
  const _Rooms({
    required this.look,
    required this.state,
    required this.onRefresh,
    required this.onStart,
  });

  final AppLook look;
  final CameraState state;
  final VoidCallback? onRefresh;
  final Future<void> Function() onStart;

  /// Could be on, but is not. One with a trouble says so by itself.
  bool _isOff(ProtectCamera camera) =>
      cameraTrouble(camera) == null && !state.selectedIds.contains(camera.id);

  RoomRowSkin Function(ProtectCamera) _skins(
      BuildContext context, WidgetRef ref) {
    if (look == AppLook.plain) {
      final theme = Theme.of(context);
      final on = RoomRowSkin.plain(theme);
      final off = RoomRowSkin.plain(theme, off: true);
      return (camera) => _isOff(camera) ? off : on;
    }
    final mode = ToyMode.of(context), toy = context.toy;
    final dresses = ref.watchDresses();
    return (camera) {
      final dress = dresses[camera.id] ?? const ChannelDress();
      return RoomRowSkin.toy(
        _isOff(camera)
            ? ChannelPalette.off(dress.plastic, mode, toy)
            : ChannelPalette.of(dress.plastic, mode,
                gone: cameraTrouble(camera) != null),
        mode,
        accent: toy.accent,
      );
    };
  }

  Future<void> _remove(
      BuildContext context, WidgetRef ref, ProtectCamera camera) async {
    final cameras = ref.read(cameraNotifierProvider.notifier);
    try {
      if (!await confirmDeleteCamera(context, camera)) return;
      await cameras.removeLocalCamera(camera.id);
    } catch (e) {
      appLog('CAM', 'Could not remove ${camera.id}: $e');
    }
  }

  void _fix(BuildContext context, ProtectCamera camera) {
    final refresh = onRefresh;
    if (refresh == null) return;
    if (cameraTrouble(camera) == CameraTrouble.offline) {
      refresh();
      return;
    }
    showRtspOffSheet(context,
        look: look, name: cameraName(camera), onCheck: refresh);
  }

  /// The button counts the rooms that can be heard, so a room that cannot must
  /// not come along and sound the alarm all night.
  Future<void> _start(WidgetRef ref) async {
    final cameras = ref.read(cameraNotifierProvider.notifier);
    for (final c in state.selectedCameras) {
      if (cameraTrouble(c) != null) cameras.toggleCamera(c.id);
    }
    await onStart();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(orderedCamerasProvider);
    final (sort, days) = ref.watch(
        settingsProvider.select((s) => (s.cameraSort, s.cameraSortDays)));
    final usable = [
      for (final c in rooms)
        if (cameraTrouble(c) == null) c.id,
    ];
    final chosen = usable.where(state.selectedIds.contains).length;
    final hungry = chosen > 2;
    final skinOf = _skins(context, ref);

    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        // By the button it is seen when the third room goes on. A short screen
        // needs that space for the rooms.
        final roomy = box.maxHeight >= 480 * scale;
        return Column(
          children: [
            Expanded(
              child: RoomList(
                look: look,
                header: PickerHeader(
                  look: look,
                  line: chosen == 0
                      ? 'No rooms chosen'
                      : '$chosen of ${rooms.length} '
                          '${rooms.length == 1 ? 'room' : 'rooms'} chosen',
                  sortLabel:
                      rooms.length > 1 ? cameraSortLabel(sort, days) : null,
                  onRefresh: onRefresh,
                  note: hungry && !roomy ? const PickerNote() : null,
                ),
                footer: HiddenCamerasLine(nothingLeft: rooms.isEmpty),
                rooms: rooms,
                skinOf: skinOf,
                selectedIds: state.selectedIds,
                showSource: state.hasMixedSources,
                onToggle: (c) => ref
                    .read(cameraNotifierProvider.notifier)
                    .toggleCamera(c.id),
                onFix: (c) => _fix(context, c),
                onRemove: (c) => _remove(context, ref, c),
                onReorder: sort == CameraSort.custom && rooms.length > 1
                    ? (from, to) => ref
                        .read(settingsProvider.notifier)
                        // Hidden rooms keep their places in it.
                        .setCameraOrder(rearrangedIds(
                          ref.read(roomOrderProvider),
                          reorderedIds([for (final c in rooms) c.id],
                              from: from, to: to),
                        ))
                    : null,
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(look == AppLook.toy ? 12 : 20, 10,
                    look == AppLook.toy ? 12 : 20, 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      if (hungry && roomy) const PickerNote(),
                      StartButton(
                        look: look,
                        chosen: chosen,
                        usable: usable.length,
                        onStart: () => _start(ref),
                      ),
                    ],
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
