import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../../monitoring/helpers/desk_reading.dart';
import '../../monitoring/helpers/session_status.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/widgets/fitted_line.dart';
import '../../monitoring/widgets/volume_tap.dart';
import '../../monitoring/widgets/session_uptime.dart';
import '../models/plain_palette.dart';
import '../models/plain_words.dart';
import 'plain_key.dart';
import 'plain_text.dart';

/// How the header is built for the space there is.
enum PlainDeskHeaderSize {
  /// Two lines, keys without words except Stop.
  phone(height: 60, keys: 48, title: 23, line: 15),

  /// One line, for a phone held sideways.
  low(height: 52, keys: 44, title: 20, line: 15),

  /// Keys with words, for a tablet or a computer.
  roomy(height: 72, keys: 48, title: 26, line: 16);

  const PlainDeskHeaderSize({
    required this.height,
    required this.keys,
    required this.title,
    required this.line,
  });

  final double height;
  final double keys;
  final double title;
  final double line;

  /// [size] is the whole monitor, header included.
  static PlainDeskHeaderSize of(Size size) {
    if (size.width >= 548 && size.height < 480) return low;
    if (size.width >= 760 && size.height >= 560) return roomy;
    return phone;
  }
}

/// Header of the live monitor: how the rooms are, the add key and Stop. The
/// title takes the colour of what is wrong.
class PlainDeskHeader extends StatelessWidget {
  const PlainDeskHeader({
    super.key,
    required this.size,
    required this.palette,
    required this.cameras,
    required this.status,
    required this.startedAt,
    required this.onAddRoom,
    required this.onHidePictures,
    required this.onStop,
    this.lowVolume,
    this.onVolume,
  });

  final PlainDeskHeaderSize size;
  final PlainPalette palette;
  final List<CameraAudioState> cameras;
  final SessionStatus status;

  /// Start of the session, or null when unknown.
  final DateTime? startedAt;
  final VoidCallback onAddRoom;

  /// Null while fewer than two pictures are on.
  final VoidCallback? onHidePictures;
  final VoidCallback onStop;

  /// The volume of the phone while it is too low, and how to get at it.
  final double? lowVolume;
  final VoidCallback? onVolume;

  @override
  Widget build(BuildContext context) {
    final roomy = size == PlainDeskHeaderSize.roomy;
    final hide = onHidePictures;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.paper,
        border: Border(bottom: BorderSide(color: palette.line)),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LayoutBuilder(builder: (context, box) {
          final narrow = box.maxWidth < 360;
          return Padding(
            padding: EdgeInsets.only(
                left: narrow ? 16 : 20, right: narrow ? 8 : 12),
            child: Row(
              children: [
                Expanded(
                  child: SessionUptime(
                    startedAt: startedAt,
                    builder: (context, uptime) => _words(
                      context,
                      DeskReading.of(
                        cameras: cameras,
                        status: status,
                        uptime: uptime,
                        nameOf: (c) => plainRoomName(c.cameraName),
                        lowVolume: lowVolume,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                if (hide != null)
                  _key('Hide all pictures', Icons.videocam_off_outlined, hide),
                if (hide == null || roomy)
                  _key('Add a room', Icons.add_rounded, onAddRoom,
                      words: roomy),
                const SizedBox(width: 4),
                SizedBox(
                  height: size.keys,
                  child: PlainKey(
                    label: 'Stop',
                    onTap: onStop,
                    ink: palette.paper,
                    fill: palette.ink,
                    ring: palette.ink,
                    radius: 10,
                    child: Padding(
                      padding: EdgeInsets.only(
                          left: narrow ? 14 : 16, right: narrow ? 14 : 20),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!narrow) ...[
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: palette.paper,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text('Stop',
                              style: plainText(16,
                                  color: palette.paper, height: 1.1)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _key(String label, IconData icon, VoidCallback onTap,
      {bool words = false}) {
    final glyph = Icon(icon, size: 26, color: palette.ink);
    return Tooltip(
      message: words ? '' : label,
      excludeFromSemantics: true,
      child: SizedBox(
        width: words ? null : 48,
        height: size.keys,
        child: PlainKey(
          label: label,
          onTap: onTap,
          ink: palette.ink,
          child: words
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      glyph,
                      const SizedBox(width: 6),
                      Text(label,
                          style:
                              plainText(16, color: palette.ink, height: 1.1)),
                    ],
                  ),
                )
              : glyph,
        ),
      ),
    );
  }

  Widget _words(BuildContext context, DeskReading reading) {
    final status = context.statusColors;
    final title = FittedLine(
      reading.title,
      plainText(
        size.title,
        color: reading.grave
            ? status.offline
            : reading.alert
                ? status.reconnecting
                : palette.ink,
        height: 1.15,
        family: AppTypography.display,
      ),
    );
    final line = FittedLine(
        reading.line, plainText(size.line, color: palette.ink, height: 1.3));
    final words = Semantics(
      container: true,
      header: true,
      liveRegion: reading.alert,
      label: '${reading.title}. ${reading.line}',
      excludeSemantics: true,
      child: size == PlainDeskHeaderSize.low
          ? Row(
              children: [
                Flexible(child: title),
                const SizedBox(width: 14),
                Flexible(flex: 2, child: line),
              ],
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Flexible(child: title), Flexible(child: line)],
            ),
    );
    return VolumeTap(
        onTap: reading.turnedDown ? onVolume : null, child: words);
  }
}
