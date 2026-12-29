import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../cameras/providers/camera_provider.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../models/setup_gate_state.dart';
import 'setup_controls.dart';
import 'setup_frame.dart';
import 'setup_style.dart';

/// Step 2: where the sound comes from.
class SourceStep extends ConsumerWidget {
  const SourceStep({
    super.key,
    required this.place,
    required this.onBack,
    required this.onPick,
    required this.onRooms,
    required this.onCopy,
    this.onRestore,
  });

  final SetupPlace place;
  final VoidCallback onBack;
  final ValueChanged<SoundSource> onPick;

  /// On with the rooms there already are.
  final VoidCallback onRooms;

  /// Take everything over from a phone that is set up already.
  final VoidCallback onCopy;

  /// Get everything back from Google; null where there is no such backup.
  final VoidCallback? onRestore;

  static const _icons = {
    SoundSource.unifi: Icons.dns_outlined,
    SoundSource.rtsp: Icons.videocam_outlined,
    SoundSource.phone: Icons.smartphone_outlined,
    SoundSource.microphone: Icons.mic_none_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = SetupStyle.watch(context, ref);
    final host = ref.watch(peerHostProvider
        .select((h) => (sharing: h.isRunning, name: h.name)));
    final hasRooms = ref.watch(cameraNotifierProvider
        .select((s) => s.value?.cameras.isNotEmpty ?? false));
    (String, String) words(SoundSource source) => switch (source) {
          SoundSource.unifi => ('UniFi Protect', 'Cameras on your UniFi console'),
          SoundSource.rtsp => (
              'Another camera',
              'Reolink, Tapo, or any RTSP address'
            ),
          SoundSource.phone => (
              'A spare phone',
              'Put it in the room and pair the two'
            ),
          SoundSource.microphone => (
              'This phone is the microphone',
              host.sharing
                  ? 'Sharing now as “${host.name}”'
                  : 'Leave it here and listen from another'
            ),
        };

    return SetupFrame(
      style: style,
      place: place,
      onBack: onBack,
      title: 'Where is the sound?',
      lead: 'Start with one. You can mix them later.',
      footer: hasRooms
          ? SetupCta(
              style: style,
              label: 'Continue without adding',
              onPressed: onRooms,
            )
          : null,
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: style.rowInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final source in SoundSource.values)
              _row(context, style, source, words(source)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: SetupLink(
                label: 'Copy from a phone that has Roomtone',
                icon: Icons.qr_code_scanner_rounded,
                onPressed: onCopy,
                textStyle: style.label(16),
              ),
            ),
            if (onRestore case final onRestore?)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: SetupLink(
                  label: 'Restore from Google',
                  icon: Icons.settings_backup_restore_rounded,
                  onPressed: onRestore,
                  textStyle: style.label(16),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, SetupStyle style, SoundSource source,
      (String, String) words) {
    final plastic = ChannelPalette.of(
      ChannelDress.defaultFor(source.index).plastic,
      ToyMode.of(context),
    );
    final ink = style.isToy ? plastic.ink : style.ink;
    return SetupRow(
      style: style,
      color: plastic.base,
      edge: plastic.dark,
      minHeight: 92,
      onPressed: () => onPick(source),
      child: Row(
        children: [
          Icon(_icons[source], size: 34, color: ink),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(words.$1, style: style.label(18, color: ink)),
                const SizedBox(height: 2),
                Text(words.$2,
                    style: style.body(15, color: ink, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
