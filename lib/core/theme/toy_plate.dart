import 'package:flutter/material.dart';

/// Moulded plastic: a face standing on a darker edge. [sink] presses the face
/// down into the edge; [ring] marks keyboard focus.
class ToyPlatePainter extends CustomPainter {
  const ToyPlatePainter({
    required this.face,
    required this.edge,
    this.radius = 20,
    this.lip = 6,
    this.sink = 0,
    this.ring,
  });

  final Color face;
  final Color edge;
  final double radius;
  final double lip;
  final double sink;
  final Color? ring;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final corner = Radius.circular(radius);
    final top = sink.clamp(0.0, lip);
    canvas.drawRRect(
      RRect.fromLTRBR(0, top, size.width, size.height, corner),
      Paint()..color = edge,
    );
    final bottom = size.height - lip + top;
    if (bottom <= top) return;
    final plate = RRect.fromLTRBR(0, top, size.width, bottom, corner);
    canvas.drawRRect(plate, Paint()..color = face);
    final ring = this.ring;
    if (ring != null) {
      canvas.drawRRect(
        plate.deflate(3),
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(ToyPlatePainter old) =>
      face != old.face ||
      edge != old.edge ||
      radius != old.radius ||
      lip != old.lip ||
      sink != old.sink ||
      ring != old.ring;
}

/// A Material button drawn as a toy key, so it keeps Material's focus,
/// keyboard and screen reader behaviour.
ButtonStyle toyKeyStyle({
  required Color face,
  required Color edge,
  required Color ink,
  Color? offFace,
  Color? offInk,
  double lip = 6,
  double radius = 18,
  Size minimumSize = const Size(48, 48),
  EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  TextStyle? textStyle,
}) {
  double sink(Set<WidgetState> states) =>
      states.contains(WidgetState.pressed) ? lip * 0.6 : 0;
  final inks = WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.disabled) ? offInk ?? ink : ink);
  return ButtonStyle(
    minimumSize: WidgetStatePropertyAll(minimumSize),
    padding: WidgetStatePropertyAll(padding + EdgeInsets.only(bottom: lip)),
    textStyle: WidgetStatePropertyAll(textStyle),
    foregroundColor: inks,
    iconColor: inks,
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: const WidgetStatePropertyAll(BorderSide.none),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius))),
    backgroundBuilder: (_, states, child) {
      final off = states.contains(WidgetState.disabled);
      final hover = states.contains(WidgetState.hovered);
      final top = off ? offFace ?? face : face;
      return CustomPaint(
        painter: ToyPlatePainter(
          face: hover ? Color.lerp(top, ink, 0.08) ?? top : top,
          edge: off ? top : edge,
          radius: radius,
          lip: lip,
          sink: sink(states),
          ring: states.contains(WidgetState.focused) ? ink : null,
        ),
        child: child,
      );
    },
    foregroundBuilder: (_, states, child) => Transform.translate(
      // A key that is off has no edge under its face: back to the middle.
      offset: Offset(
          0, states.contains(WidgetState.disabled) ? lip / 2 : sink(states)),
      child: child,
    ),
  );
}
