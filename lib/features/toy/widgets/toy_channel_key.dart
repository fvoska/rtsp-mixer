import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import 'toy_channel_art.dart';

/// A moulded key. Sinks a little while pressed; fills the room it is given.
class ToyChannelKey extends StatefulWidget {
  const ToyChannelKey({
    super.key,
    required this.label,
    required this.onTap,
    required this.color,
    required this.ink,
    required this.child,
    this.edge,
    this.radius = 16,
    this.gap = EdgeInsets.zero,
    this.expanded,
    this.toggled,
  });

  /// Read out by a screen reader instead of the [child].
  final String label;
  final VoidCallback onTap;
  final Color color;
  final Color ink;

  /// The darker lower rim of a raised key.
  final Color? edge;
  final double radius;

  /// Room around the visible key that still belongs to it when tapped.
  final EdgeInsets gap;

  /// For a key that opens something: whether it is open.
  final bool? expanded;

  /// For a key that switches something: whether it is on.
  final bool? toggled;
  final Widget child;

  @override
  State<ToyChannelKey> createState() => _ToyChannelKeyState();
}

class _ToyChannelKeyState extends State<ToyChannelKey> {
  bool _pressed = false;
  bool _focused = false;

  void _press(bool down) {
    if (mounted && _pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      expanded: widget.expanded,
      toggled: widget.toggled,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          child: Padding(
            padding: widget.gap,
            child: Transform.translate(
              offset: Offset(0, _pressed ? 3 : 0),
              child: CustomPaint(
                painter: _KeyPainter(
                  color: widget.color,
                  edge: widget.edge,
                  ring: _focused ? widget.ink : null,
                  radius: widget.radius,
                ),
                child: Center(child: ExcludeSemantics(child: widget.child)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyPainter extends CustomPainter {
  const _KeyPainter({
    required this.color,
    required this.edge,
    required this.ring,
    required this.radius,
  });

  final Color color;
  final Color? edge;
  final Color? ring;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final shape = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(radius));
    final edge = this.edge, ring = this.ring;
    canvas.drawRRect(shape, Paint()..color = edge ?? color);
    if (edge != null) {
      // The face is the same shape moved up, so the rim follows the corners.
      canvas
        ..save()
        ..clipRRect(shape)
        ..drawRRect(shape.shift(const Offset(0, -5)), Paint()..color = color)
        ..restore();
    }
    if (ring != null) {
      canvas.drawRRect(
        shape.deflate(1.5),
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_KeyPainter old) =>
      color != old.color ||
      edge != old.edge ||
      ring != old.ring ||
      radius != old.radius;
}

enum ToyKeyIcon { sound, muted, more, video }

class ToyKeyIconView extends StatelessWidget {
  const ToyKeyIconView(this.icon, {super.key, required this.color});

  final ToyKeyIcon icon;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size.square(26),
        painter: _KeyIconPainter(icon, color),
      );
}

class _KeyIconPainter extends CustomPainter {
  const _KeyIconPainter(this.icon, this.color);

  final ToyKeyIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final fill = Paint()..color = color;
    if (icon == ToyKeyIcon.more) {
      for (final x in const [5.0, 12.0, 19.0]) {
        canvas.drawCircle(Offset(x, 12), 2.5, fill);
      }
      return;
    }
    if (icon == ToyKeyIcon.video) {
      canvas
        ..drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(2, 6.5, 15.5, 17.5),
                const Radius.circular(3)),
            fill)
        ..drawPath(ToyArt.lensIcon, fill);
      return;
    }
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(ToyArt.speakerIcon, fill)
      ..drawPath(ToyArt.speakerIcon, line)
      ..drawPath(
          icon == ToyKeyIcon.muted ? ToyArt.crossIcon : ToyArt.wavesIcon, line);
  }

  @override
  bool shouldRepaint(_KeyIconPainter old) =>
      icon != old.icon || color != old.color;
}

/// The colours of the mute key: the main colour while muted, whatever the
/// plastic does.
({Color color, Color? edge, Color ink}) muteKeyColors({
  required ToyColors toy,
  required bool muted,
  required Color dark,
  required Color ink,
}) =>
    muted
        ? (
            color: toy.accent,
            edge: toy.accentEdge,
            ink: toy.onAccent
          )
        : (color: dark, edge: null, ink: ink);
