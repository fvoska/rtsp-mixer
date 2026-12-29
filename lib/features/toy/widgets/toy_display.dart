import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/helpers/desk_reading.dart';
import '../../monitoring/helpers/session_status.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/widgets/fitted_line.dart';
import '../../monitoring/widgets/volume_tap.dart';
import '../../monitoring/widgets/session_uptime.dart';
import 'toy_key.dart';

export '../../monitoring/helpers/desk_reading.dart' show DeskReading, roomName;

/// How the header is built for the space there is.
enum ToyHeaderSize {
  /// Two lines on the display, keys without words except Stop.
  phone(height: 64, top: 4, keys: 56, lip: 6, radius: 16, title: 21, line: 14),

  /// One line, for a phone held sideways.
  low(height: 53, top: 4, keys: 44, lip: 4, radius: 13, title: 19, line: 14),

  /// One line and keys with words, for a tablet or a computer.
  roomy(height: 84, top: 20, keys: 64, lip: 6, radius: 18, title: 25, line: 17);

  const ToyHeaderSize({
    required this.height,
    required this.top,
    required this.keys,
    required this.lip,
    required this.radius,
    required this.title,
    required this.line,
  });

  final double height;
  final double top;
  final double keys;
  final double lip;
  final double radius;
  final double title;
  final double line;

  /// [size] is the whole monitor, header included.
  static ToyHeaderSize of(Size size) {
    if (size.width >= 548 && size.height < 480) return low;
    if (size.width >= 760 && size.height >= 560) return roomy;
    return phone;
  }
}

/// Header of the live desk: the display, the add key and Stop.
class ToyDisplay extends StatelessWidget {
  const ToyDisplay({
    super.key,
    required this.size,
    required this.sidePadding,
    required this.cameras,
    required this.status,
    required this.startedAt,
    required this.onAddRoom,
    required this.onHidePictures,
    required this.onStop,
    this.lowVolume,
    this.onVolume,
  });

  final ToyHeaderSize size;
  final double sidePadding;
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
  Widget build(BuildContext context) => SessionUptime(
        startedAt: startedAt,
        builder: (context, uptime) => _build(
          context,
          DeskReading.of(
              cameras: cameras,
              status: status,
              uptime: uptime,
              lowVolume: lowVolume),
        ),
      );

  Widget _build(BuildContext context, DeskReading reading) {
    final toy = context.toy;
    final roomy = size == ToyHeaderSize.roomy;
    final gap = roomy ? 10.0 : 8.0;
    final hide = onHidePictures;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Padding(
        padding: EdgeInsets.fromLTRB(sidePadding, size.top, sidePadding,
            size.height - size.top - size.keys),
        child: LayoutBuilder(builder: (context, box) {
          final narrow = box.maxWidth < 340;
          Widget key(double width, Widget key) => Padding(
                padding: EdgeInsets.only(left: narrow ? 6 : gap),
                child: SizedBox(width: width, height: size.keys, child: key),
              );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: VolumeTap(
                  onTap: reading.turnedDown ? onVolume : null,
                  child: _Screen(reading: reading, size: size),
                ),
              ),
              if (hide != null)
                key(
                  narrow ? 48 : 52,
                  ToyKey(
                    label: 'Hide all pictures',
                    tooltip: true,
                    onPressed: hide,
                    color: toy.key,
                    edge: toy.keyEdge,
                    ink: toy.keyInk,
                    lip: size.lip,
                    radius: size.radius,
                    child: CustomPaint(
                      size: const Size.square(26),
                      painter: _HidePictures(toy.keyInk),
                    ),
                  ),
                ),
              if (hide == null || roomy)
                key(
                  roomy ? 150 : (narrow ? 48 : 52),
                  ToyKey(
                    label: 'Add a room',
                    tooltip: !roomy,
                    onPressed: onAddRoom,
                    color: toy.key,
                    edge: toy.keyEdge,
                    ink: toy.keyInk,
                    lip: size.lip,
                    radius: size.radius,
                    child: roomy
                        ? const Text('Add a room')
                        : CustomPaint(
                            size: const Size.square(26),
                            painter: _Plus(toy.keyInk),
                          ),
                  ),
                ),
              key(
                roomy ? 120 : (narrow ? 70 : 92),
                ToyKey.cream(
                  label: 'Stop',
                  onPressed: onStop,
                  lip: size.lip,
                  radius: size.radius,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!narrow) ...[
                        const SizedBox.square(
                          dimension: 14,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: ToyColors.tomato,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(4)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      const Text('Stop'),
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _Screen extends StatelessWidget {
  const _Screen({required this.reading, required this.size});

  final DeskReading reading;
  final ToyHeaderSize size;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    final alert = reading.alert;
    TextStyle style(double fontSize, FontWeight weight, Color color) =>
        TextStyle(
          fontFamily: ToyTheme.family,
          fontSize: fontSize,
          height: 1.2,
          fontWeight: weight,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    final title = FittedLine(
      reading.title,
      style(size.title, FontWeight.w900,
          alert ? ToyColors.black : toy.displayInk),
    );
    final line = FittedLine(
      reading.line,
      style(size.line, FontWeight.w800,
          alert ? ToyColors.black : toy.displaySoft),
      end: size == ToyHeaderSize.roomy,
    );
    return Semantics(
      container: true,
      header: true,
      liveRegion: alert,
      label: '${reading.title}. ${reading.line}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        padding: EdgeInsets.symmetric(
            horizontal: size == ToyHeaderSize.roomy ? 20 : 14),
        decoration: BoxDecoration(
          color: alert ? ToyColors.yellow : toy.display,
          borderRadius: BorderRadius.circular(size.radius),
        ),
        child: size == ToyHeaderSize.phone
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [Flexible(child: title), Flexible(child: line)],
              )
            : Row(
                mainAxisAlignment: size == ToyHeaderSize.roomy
                    ? MainAxisAlignment.spaceBetween
                    : MainAxisAlignment.start,
                children: [
                  Flexible(child: title),
                  const SizedBox(width: 14),
                  Flexible(flex: 2, child: line),
                ],
              ),
      ),
    );
  }
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _Plus extends CustomPainter {
  const _Plus(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = _stroke(color, 3.2);
    canvas.drawLine(const Offset(12, 5), const Offset(12, 19), paint);
    canvas.drawLine(const Offset(5, 12), const Offset(19, 12), paint);
  }

  @override
  bool shouldRepaint(_Plus old) => old.color != color;
}

/// A television with a cross on its screen.
class _HidePictures extends CustomPainter {
  const _HidePictures(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = _stroke(color, 2.6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(3, 8, 18, 12), const Radius.circular(3)),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(8, 3)
        ..relativeLineTo(4, 4.5)
        ..relativeLineTo(4, -4.5)
        ..moveTo(8.5, 11.5)
        ..relativeLineTo(7, 5)
        ..moveTo(15.5, 11.5)
        ..relativeLineTo(-7, 5),
      paint,
    );
  }

  @override
  bool shouldRepaint(_HidePictures old) => old.color != color;
}
