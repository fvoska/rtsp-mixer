import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../plain/widgets/plain_channel.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../../toy/screens/dress_up_screen.dart';
import '../../toy/widgets/room_sheets.dart';
import '../../toy/widgets/toy_channel.dart';
import '../services/sound_check.dart';
import 'setup_controls.dart';
import 'setup_frame.dart';
import 'setup_style.dart';

/// Step 6: the real channels, playing. Stopping the session when the person
/// goes back is up to the flow.
class SoundCheckStep extends ConsumerStatefulWidget {
  const SoundCheckStep({
    super.key,
    required this.place,
    required this.onBack,
    required this.onDone,
  });

  final SetupPlace place;
  final VoidCallback onBack;
  final VoidCallback onDone;

  @override
  ConsumerState<SoundCheckStep> createState() => _SoundCheckStepState();
}

class _SoundCheckStepState extends ConsumerState<SoundCheckStep> {
  /// Null while the rooms are being brought up.
  bool? _started;

  @override
  void initState() {
    super.initState();
    // Starting changes providers, which a build may not do.
    Future.microtask(_start);
  }

  Future<void> _start() async {
    if (!mounted) return;
    setState(() => _started = null);
    final started = await ref.read(soundCheckProvider).begin();
    if (mounted) setState(() => _started = started);
  }

  void _onRoom(String id, void Function(AudioPlayerNotifier, int) action) {
    try {
      final cameras =
          ref.read(audioPlayerProvider).value?.cameras ?? const [];
      final index = cameras.indexWhere((c) => c.cameraId == id);
      if (index >= 0) action(ref.read(audioPlayerProvider.notifier), index);
    } catch (e) {
      appLog('SETUP', 'Room $id did not follow: $e');
    }
  }

  Future<void> _remove(CameraAudioState room) async {
    if (!await confirmRemoveRoom(context, room) || !mounted) return;
    try {
      await ref.read(audioPlayerProvider.notifier).removeCamera(room.cameraId);
    } catch (e) {
      appLog('SETUP', 'Could not remove room ${room.cameraId}: $e');
    }
  }

  RoomActions _actions(CameraAudioState room, int index) {
    final id = room.cameraId;
    return RoomActions(
      onVolume: (v) {
        if (!v.isFinite) return;
        _onRoom(id, (player, i) => player.setVolume(i, v.clamp(0.0, 100.0)));
      },
      onToggleMute: () => _onRoom(id, (player, i) => player.toggleMute(i)),
      // Pictures come with the monitor.
      onToggleVideo: null,
      onDressUp: () => Navigator.of(context)
          .push(DressUpScreen.route(cameraId: id, index: index)),
      onQuality: room.availableQualities.length < 2
          ? null
          : () => showRoomQuality(
                context,
                cameraId: id,
                onPick: (q) =>
                    _onRoom(id, (player, i) => player.switchQuality(i, q)),
              ),
      onDetails: () => showRoomDetails(context, cameraId: id, pictureOn: false),
      onRemove: () => _remove(room),
    );
  }

  /// The rooms of the session, or stand-ins while they connect.
  List<CameraAudioState> _rooms() {
    final session = ref.watch(audioPlayerProvider).value?.cameras ?? const [];
    if (session.isNotEmpty || _started != null) return session;
    final chosen = ref.watch(cameraNotifierProvider
        .select((s) => s.value?.selectedCameras ?? const []));
    return [
      for (final camera in chosen)
        CameraAudioState(
          cameraId: camera.id,
          cameraName: camera.name ?? 'Camera',
          source: camera.source,
          connectionStatus: CameraConnectionStatus.connecting,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final style = SetupStyle.watch(context, ref);
    final (threshold, saver) = ref.watch(settingsProvider
        .select((s) => (s.levelThreshold, s.batterySaverMode)));
    final dresses = ref.watchDresses();
    final rooms = _rooms();

    Widget channel(int i) {
      final room = rooms[i];
      return style.isToy
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SizedBox(
                height: kRowChannelHeight,
                child: ToyChannel(
                  camera: room,
                  form: ChannelForm.row,
                  dress: dresses[room.cameraId] ?? ChannelDress.defaultFor(i),
                  actions: _actions(room, i),
                  levelThreshold: threshold,
                  batterySaver: saver,
                ),
              ),
            )
          : SizedBox(
              height: rooms.length > 2 ? kRowChannelHeight : 200,
              child: PlainChannel(
                camera: room,
                form: ChannelForm.row,
                actions: _actions(room, i),
                levelThreshold: threshold,
                batterySaver: saver,
              ),
            );
    }

    return SetupFrame(
      style: style,
      place: widget.place,
      onBack: widget.onBack,
      // An unbreakable space: no single word on the last line.
      title: 'Make some noise in each\u00a0room',
      lead: 'You should see it here and hear it from this phone.',
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SetupCta(
            style: style,
            label: 'Start listening',
            onPressed: widget.onDone,
          ),
          const SizedBox(height: 4),
          SetupLink(
            label: 'I can’t hear a room',
            onPressed: () => context.push('/help'),
            textStyle: style.label(16),
          ),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: style.rowInset),
        child: rooms.isEmpty
            ? _nothing(style)
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: style.isToy
                      ? null
                      : Border(top: BorderSide(color: style.line)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < rooms.length; i++)
                      KeyedSubtree(
                        key: ValueKey(rooms[i].cameraId),
                        child: channel(i),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _nothing(SetupStyle style) => Padding(
        padding: EdgeInsets.symmetric(
            horizontal: SetupStyle.gutter - style.rowInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('No room is playing.', style: style.label(18)),
            const SizedBox(height: 4),
            Text('Try again, or go back and choose other rooms.',
                style: style.body(15, color: style.soft)),
            const SizedBox(height: 8),
            SetupLink(
              label: 'Try again',
              flush: true,
              onPressed: () => unawaited(_start()),
              textStyle: style.label(16, color: style.link),
            ),
          ],
        ),
      );
}
