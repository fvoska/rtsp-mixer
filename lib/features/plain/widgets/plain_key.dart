import 'package:flutter/material.dart';

/// A flat key. Tints while pressed; fills the room it is given.
class PlainKey extends StatefulWidget {
  const PlainKey({
    super.key,
    required this.label,
    required this.onTap,
    required this.ink,
    required this.child,
    this.fill,
    this.line,
    this.ring,
    this.radius = 8,
    this.expanded,
    this.toggled,
  });

  /// Read out by a screen reader instead of the [child].
  final String label;
  final VoidCallback onTap;

  /// Colour of what is on the key, and of its tint.
  final Color ink;
  final Color? fill;

  /// A hairline around the key.
  final Color? line;

  /// Focus ring around the key; inside it, in [ink], when left out.
  final Color? ring;
  final double radius;

  /// For a key that opens something: whether it is open.
  final bool? expanded;

  /// For a key that switches something: whether it is on.
  final bool? toggled;
  final Widget child;

  @override
  State<PlainKey> createState() => _PlainKeyState();
}

class _PlainKeyState extends State<PlainKey> {
  bool _pressed = false;
  bool _focused = false;

  void _press(bool down) {
    if (mounted && _pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(widget.radius);
    final line = widget.line, fill = widget.fill;
    final tint = widget.ink.withValues(alpha: _pressed ? 0.18 : 0);
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      expanded: widget.expanded,
      toggled: widget.toggled,
      onTap: widget.onTap,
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
          excludeFromSemantics: true,
          onTap: widget.onTap,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          child: CustomPaint(
            foregroundPainter: _focused
                ? _RingPainter(
                    color: widget.ring ?? widget.ink,
                    outside: widget.ring != null,
                    radius: widget.radius,
                  )
                : null,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: radius,
                border: line == null ? null : Border.all(color: line),
              ),
              child: AnimatedContainer(
                duration:
                    still ? Duration.zero : const Duration(milliseconds: 120),
                decoration: BoxDecoration(color: tint, borderRadius: radius),
                child: ExcludeSemantics(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.color,
    required this.outside,
    required this.radius,
  });

  final Color color;
  final bool outside;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final by = outside ? 3.0 : -3.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          (Offset.zero & size).inflate(by), Radius.circular(radius + by)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      color != old.color || outside != old.outside || radius != old.radius;
}

enum PlainGlyph { sound, muted, more, close, video, videoOn }

/// Line drawings on the keys.
class PlainGlyphView extends StatelessWidget {
  const PlainGlyphView(this.glyph, {super.key, required this.color});

  final PlainGlyph glyph;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
        child: CustomPaint(
          size: const Size.square(24),
          painter: _GlyphPainter(glyph, color),
        ),
      );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);

  final PlainGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    if (glyph == PlainGlyph.more) {
      final fill = Paint()..color = color;
      for (final x in const [5.5, 12.0, 18.5]) {
        canvas.drawCircle(Offset(x, 12), 1.9, fill);
      }
      return;
    }
    final path = Path();
    if (glyph == PlainGlyph.video || glyph == PlainGlyph.videoOn) {
      path
        ..addRRect(RRect.fromLTRBR(3, 7, 15, 17, const Radius.circular(2)))
        ..moveTo(17.5, 11)
        ..lineTo(21, 8.5)
        ..lineTo(21, 15.5)
        ..lineTo(17.5, 13)
        ..close();
      if (glyph == PlainGlyph.videoOn) {
        canvas.drawPath(path, Paint()..color = color);
      }
    } else if (glyph == PlainGlyph.close) {
      path
        ..moveTo(6.5, 6.5)
        ..lineTo(17.5, 17.5)
        ..moveTo(17.5, 6.5)
        ..lineTo(6.5, 17.5);
    } else {
      path
        ..moveTo(4, 9.5)
        ..lineTo(4, 14.5)
        ..lineTo(7.5, 14.5)
        ..lineTo(12, 18.5)
        ..lineTo(12, 5.5)
        ..lineTo(7.5, 9.5)
        ..close();
      if (glyph == PlainGlyph.muted) {
        path
          ..moveTo(16, 9.5)
          ..lineTo(21, 14.5)
          ..moveTo(21, 9.5)
          ..lineTo(16, 14.5);
      } else {
        path
          ..moveTo(15.5, 9)
          ..quadraticBezierTo(18.1, 12, 15.5, 15)
          ..moveTo(18.5, 6.5)
          ..quadraticBezierTo(23.1, 12, 18.5, 17.5);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      glyph != old.glyph || color != old.color;
}
