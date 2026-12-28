import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/toy_theme.dart';
import '../../cameras/models/protect_camera.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/widgets/camera_audio_card.dart'
    show RemoveCameraDialog;
import '../../monitoring/widgets/stream_info_panel.dart';
import '../../peer/helpers/peer_urls.dart';
import '../models/channel_mood.dart';
import 'toy_display.dart' show roomName;

/// The camera with [cameraId] as it is now, or null when it left the session.
CameraAudioState? _roomOf(AsyncValue<MonitoringState> session, String cameraId) {
  for (final c in session.value?.cameras ?? const <CameraAudioState>[]) {
    if (c.cameraId == cameraId) return c;
  }
  return null;
}

/// Closes the sheet or dialog it is in as soon as the room leaves the session.
/// A restart (nothing known yet) does not count as leaving.
class ClosesWithRoom extends ConsumerStatefulWidget {
  const ClosesWithRoom({super.key, required this.cameraId, required this.child});

  final String cameraId;
  final Widget child;

  @override
  ConsumerState<ClosesWithRoom> createState() => _ClosesWithRoomState();
}

class _ClosesWithRoomState extends ConsumerState<ClosesWithRoom> {
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    // The room can be gone before the sheet is up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check(ref.read(audioPlayerProvider));
    });
  }

  void _check(AsyncValue<MonitoringState> session) {
    if (_closed || session.value == null) return;
    if (_roomOf(session, widget.cameraId) != null) return;
    _closed = true;
    try {
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      final navigator = Navigator.of(context);
      if (route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
    } catch (e) {
      appLog('UI', 'Could not close the sheet of a removed room: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(audioPlayerProvider, (_, next) => _check(next));
    return widget.child;
  }
}

/// Same question as the Plain look asks. False when the room is already gone.
Future<bool> confirmRemoveRoom(
    BuildContext context, CameraAudioState room) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => ClosesWithRoom(
      cameraId: room.cameraId,
      child: RemoveCameraDialog(cameraName: roomName(room)),
    ),
  );
  return confirmed ?? false;
}

Future<void> _showRoomSheet(
  BuildContext context, {
  required String cameraId,
  required Widget Function(BuildContext, WidgetRef, CameraAudioState) builder,
}) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => ClosesWithRoom(
        cameraId: cameraId,
        child: Consumer(
          builder: (context, ref, _) {
            final room = _roomOf(ref.watch(audioPlayerProvider), cameraId);
            // For the frames in which a sheet of a removed room slides away.
            if (room == null) {
              return const SizedBox(width: double.infinity, height: 160);
            }
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    Spacing.lg, 0, Spacing.lg, Spacing.lg),
                child: builder(context, ref, room),
              ),
            );
          },
        ),
      ),
    );

/// Everything technical about one room, following it live.
Future<void> showRoomDetails(
  BuildContext context, {
  required String cameraId,
  required bool pictureOn,
}) =>
    _showRoomSheet(
      context,
      cameraId: cameraId,
      builder: (context, ref, room) {
        final (threshold, saver) = ref.watch(settingsProvider
            .select((s) => (s.levelThreshold, s.batterySaverMode)));
        return _RoomDetails(
          room: room,
          mood: ChannelMood.of(room, threshold: threshold, batterySaver: saver),
          pictureOn: pictureOn,
        );
      },
    );

class _RoomDetails extends StatelessWidget {
  const _RoomDetails({
    required this.room,
    required this.mood,
    required this.pictureOn,
  });

  final CameraAudioState room;
  final ChannelMood mood;
  final bool pictureOn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = context.toy;
    var error = room.errorMessage?.trim() ?? '';
    if (room.isPeer) {
      // A paired phone's address carries its access token.
      error = error.replaceAllMapped(
          RegExp(r'https?://\S+'), (m) => peerAddressLabel(m[0]));
    }
    final (icon, source) = switch (room.source) {
      CameraSource.unifi => (Icons.videocam_outlined, 'UniFi Protect camera'),
      CameraSource.manual => (Icons.link, 'RTSP camera'),
      CameraSource.peer => (Icons.phone_android, 'Paired phone'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${roomName(room)} details', style: theme.textTheme.titleLarge),
        const SizedBox(height: Spacing.xs),
        Text(
          mood.isHushed ? 'Muted. ${mood.words}' : mood.words,
          style: theme.textTheme.bodyLarge?.copyWith(color: toy.soft),
        ),
        const SizedBox(height: Spacing.sm),
        Row(
          children: [
            Icon(icon, size: 20, color: toy.soft),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(source, style: theme.textTheme.bodyMedium),
            ),
          ],
        ),
        if (error.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          DecoratedBox(
            decoration: BoxDecoration(
              color: ToyColors.yellow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Spacing.md - 4),
              child: Text(
                error,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: ToyColors.black),
              ),
            ),
          ),
        ],
        const SizedBox(height: Spacing.md),
        // On the black display, where the dim rows of the panel stay readable
        // in every mode.
        Theme(
          data: theme.copyWith(
            colorScheme:
                theme.colorScheme.copyWith(onSurface: const Color(0xFFFFFFFF)),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: toy.display,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Spacing.md),
              child: StreamInfoPanel(
                streamInfo: room.streamInfo,
                cameraState: room,
                showVideoInfo: pictureOn,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Choose the quality of one room's stream. [onPick] gets the new quality,
/// never the one that is already on.
Future<void> showRoomQuality(
  BuildContext context, {
  required String cameraId,
  required ValueChanged<String> onPick,
}) =>
    _showRoomSheet(
      context,
      cameraId: cameraId,
      builder: (context, _, room) => _RoomQuality(
        room: room,
        onPick: (quality) {
          Navigator.of(context).pop();
          if (quality != room.activeQuality) onPick(quality);
        },
      ),
    );

class _RoomQuality extends StatelessWidget {
  const _RoomQuality({required this.room, required this.onPick});

  final CameraAudioState room;
  final ValueChanged<String> onPick;

  static String _word(String quality) {
    final q = quality.trim();
    return q.isEmpty ? 'Standard' : q[0].toUpperCase() + q.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = roomName(room);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$name quality', style: theme.textTheme.titleLarge),
        const SizedBox(height: Spacing.xs),
        Text(
          room.isLive
              ? 'Changing it reconnects the camera: $name goes quiet for a '
                  'moment. Other rooms keep playing.'
              : 'You can change it once $name is live again.',
          style: theme.textTheme.bodyMedium?.copyWith(color: context.toy.soft),
        ),
        const SizedBox(height: Spacing.sm),
        for (final quality in room.availableQualities.keys)
          MergeSemantics(
            child: Semantics(
              inMutuallyExclusiveGroup: true,
              checked: quality == room.activeQuality,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                minTileHeight: 56,
                enabled: room.isLive,
                leading: Icon(quality == room.activeQuality
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked),
                title: Text(_word(quality)),
                onTap: () => onPick(quality),
              ),
            ),
          ),
      ],
    );
  }
}
