import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../peer/helpers/peer_urls.dart';
import '../models/player_state.dart';

/// Technical details of one camera's stream: addresses, codecs, meter source.
class StreamInfoPanel extends StatelessWidget {
  final StreamInfo streamInfo;
  final CameraAudioState cameraState;
  final bool showVideoInfo;

  const StreamInfoPanel({
    super.key,
    required this.streamInfo,
    required this.cameraState,
    required this.showVideoInfo,
  });

  String _formatBitrate(int? bps) {
    if (bps == null || bps <= 0) return '?';
    if (bps > 1000000) return '${(bps / 1000000).toStringAsFixed(1)} Mbps';
    return '${(bps / 1000).toStringAsFixed(0)} kbps';
  }

  static String _describeMeter(CameraAudioState cs) {
    final db = cs.levelDb;
    final reading = db == null || !db.isFinite ? null : db.toStringAsFixed(1);
    switch (cs.levelSource) {
      case LevelSource.pcm:
        return 'PCM tap${reading == null ? '' : ' · $reading dBFS'}';
      case LevelSource.bitrate:
        return 'bitrate proxy${reading == null ? '' : ' · $reading dB'}';
      case LevelSource.host:
        return 'phone mic${reading == null ? '' : ' · $reading dBFS'}';
      case LevelSource.none:
        return 'no reading';
    }
  }

  String? _extractHost(String? url) {
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    return uri?.host;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Vendored Roboto Mono with tabular figures: these rows tick every poll,
    // and a proportional (or platform-default 'monospace') face made the
    // values shuffle sideways as digits changed.
    final dimStyle = AppTypography.numericSmall.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
    );
    final labelStyle = dimStyle.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
    );
    final si = streamInfo;

    final rows = <Widget>[];

    // Device info from Unifi API
    final nvrHost = _extractHost(cameraState.activeStreamUrl);
    if (nvrHost != null) {
      rows.add(_row('NVR', nvrHost, labelStyle, dimStyle));
    }
    final deviceParts = <String>[cameraState.cameraId];
    if (cameraState.modelKey != null) deviceParts.add(cameraState.modelKey!);
    if (cameraState.mac != null) deviceParts.add(cameraState.mac!);
    rows.add(_row('Device', deviceParts.join(' · '), labelStyle, dimStyle));
    if (cameraState.micVolume != null) {
      rows.add(_row('Mic Vol', '${cameraState.micVolume}%', labelStyle, dimStyle));
    }

    // Audio section
    final audioParts = <String>[];
    if (si.audioCodec != null) audioParts.add(si.audioCodec!);
    if (si.audioFormat != null) audioParts.add(si.audioFormat!);
    if (si.sampleRate != null) audioParts.add('${si.sampleRate} Hz');
    if (si.channels != null) audioParts.add(si.channels!);
    audioParts.add(_formatBitrate(si.audioBitrate));
    rows.add(_row('Audio', audioParts.join(' · '), labelStyle, dimStyle));

    // Level meter provenance: which signal the glow is built on right now.
    rows.add(_row('Meter', _describeMeter(cameraState), labelStyle, dimStyle));

    // Paired phone's battery, as it last reported it.
    final battery = cameraState.hostBattery;
    if (battery != null) {
      rows.add(_row('Battery', battery.label, labelStyle, dimStyle));
    }

    // Video section (only when video preview is active)
    if (showVideoInfo) {
      final videoParts = <String>[?cameraState.pictureQuality];
      if (si.videoCodec != null) videoParts.add(si.videoCodec!);
      if (si.width != null && si.height != null) videoParts.add('${si.width}x${si.height}');
      if (si.fps != null && si.fps! > 0) videoParts.add('${si.fps!.toStringAsFixed(1)} fps');
      videoParts.add(_formatBitrate(si.videoBitrate));
      if (videoParts.isNotEmpty) {
        rows.add(_row('Video', videoParts.join(' · '), labelStyle, dimStyle));
      }
    }

    // Stream URL. A paired phone's URL carries its bearer token, so only the
    // host:port is shown for peer cameras.
    final activeUrl = cameraState.activeStreamUrl;
    if (activeUrl != null) {
      rows.add(_row(
        'URL',
        cameraState.isPeer ? peerAddressLabel(activeUrl) : activeUrl,
        labelStyle,
        dimStyle,
      ));
    }

    if (rows.isEmpty) {
      return Text('Waiting for stream info...', style: dimStyle);
    }

    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  Widget _row(String label, String value, TextStyle? labelStyle, TextStyle? valueStyle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text('$label:', style: labelStyle),
          ),
          Expanded(
            child: Text(value, style: valueStyle, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
