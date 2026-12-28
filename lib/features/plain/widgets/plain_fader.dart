import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/plain_geometry.dart';
import '../models/plain_palette.dart';
import 'plain_text.dart';

/// The volume fader. Lies in the coordinates of its channel, so it has to be
/// given the channel's whole area.
///
/// A drag moves the cap by the finger's travel from where the cap was; where
/// the finger lands does not matter, and a tap does nothing. A sleepy thumb
/// must not be able to jump the volume.
class PlainFader extends StatefulWidget {
  const PlainFader({
    super.key,
    required this.geometry,
    required this.palette,
    required this.volume,
    required this.muted,
    required this.onVolume,
    required this.label,
  });

  final PlainGeometry geometry;
  final PlainPalette palette;

  /// 0..100.
  final double volume;

  /// Shows "Off" instead of the percentage until a finger takes hold.
  final bool muted;
  final ValueChanged<double> onVolume;

  /// Read out by a screen reader, for example "Nursery volume".
  final String label;

  static TextStyle valueStyle(Color color) =>
      plainText(16, color: color, height: 1, weight: FontWeight.w700);

  @override
  State<PlainFader> createState() => _PlainFaderState();
}

class _PlainFaderState extends State<PlainFader> {
  static const _step = 5.0;

  /// A two-finger scroll on a trackpad is meant for the page, not the volume.
  static const _devices = {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  /// What the finger asks for while it is down; the state behind
  /// [PlainFader.volume] may lag a frame or more behind.
  double? _held;

  /// The finger's own position, never past the ends, so that turning back
  /// answers at once.
  double _finger = 0;

  /// Where the finger landed, and how far it went before the cap started to
  /// follow: the gesture may start on touch, and a tap is never perfectly
  /// still.
  Offset _down = Offset.zero;
  double _lead = 0;
  static const _tapWobble = 6.0;
  bool _focused = false;

  double get _volume =>
      _held ??
      (widget.volume.isFinite ? widget.volume.clamp(0.0, 100.0) : 0.0);

  bool get _standing => widget.geometry.standing;

  double _along(Offset travel) => _standing ? -travel.dy : travel.dx;

  void _touch(DragDownDetails details) => _down = details.localPosition;

  void _grab(DragStartDetails details) {
    _finger = _volume;
    _lead = _along(details.localPosition - _down);
    setState(() => _held = _volume);
  }

  void _drag(DragUpdateDetails details) {
    final moved = _along(details.delta);
    if (!moved.isFinite || _held == null) return;
    if (_lead.abs() < _tapWobble) {
      _lead += moved;
      return;
    }
    _finger = (_finger + moved / widget.geometry.travel * 100)
        .clamp(0.0, 100.0);
    final next = _finger.roundToDouble();
    if (next == _held) return;
    setState(() => _held = next);
    widget.onVolume(next);
  }

  void _release() {
    if (mounted && _held != null) setState(() => _held = null);
  }

  double _stepped(double by) =>
      (_volume + by).clamp(0.0, 100.0).roundToDouble();

  void _nudge(double by) {
    final next = _stepped(by);
    if (next != _volume) widget.onVolume(next);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // With a remote control the arrows across the fader leave it.
    final remote = MediaQuery.maybeNavigationModeOf(context) ==
        NavigationMode.directional;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => (by: _step, along: _standing),
      LogicalKeyboardKey.arrowDown => (by: -_step, along: _standing),
      LogicalKeyboardKey.arrowRight => (by: _step, along: !_standing),
      LogicalKeyboardKey.arrowLeft => (by: -_step, along: !_standing),
      _ => null,
    };
    if (step == null || (remote && !step.along)) return KeyEventResult.ignored;
    _nudge(step.by);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.geometry, c = widget.palette;
    final volume = _volume, cap = g.capAt(volume);
    final percent = '${volume.round()}%';
    return Stack(
      children: [
        Positioned.fill(
          // Only the grip takes hold of it. The rest belongs to the channel.
          child: IgnorePointer(
            child: CustomPaint(
            painter: PlainFaderPainter(
              geometry: g,
              palette: c,
              cap: cap,
              focused: _focused,
            ),
          )),
        ),
        Positioned.fromRect(
          rect: g.valueBox ??
              Rect.fromCenter(
                center: cap,
                width: g.capSize.width - 6,
                height: g.capSize.height,
              ),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment:
                    _standing ? Alignment.center : Alignment.centerRight,
                child: Text(
                  widget.muted && _held == null ? 'Off' : percent,
                  maxLines: 1,
                  style: PlainFader.valueStyle(_standing ? c.capInk : c.ink),
                ),
              ),
            ),
          ),
        ),
        Positioned.fromRect(
          rect: g.grip,
          child: Semantics(
            container: true,
            slider: true,
            label: widget.label,
            value: percent,
            increasedValue: '${_stepped(_step).round()}%',
            decreasedValue: '${_stepped(-_step).round()}%',
            onIncrease: () => _nudge(_step),
            onDecrease: () => _nudge(-_step),
            child: Focus(
              onFocusChange: (on) => setState(() => _focused = on),
              onKeyEvent: _onKey,
              child: MouseRegion(
                key: const ValueKey('plain-fader-grip'),
                cursor: _held == null
                    ? SystemMouseCursors.grab
                    : SystemMouseCursors.grabbing,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  supportedDevices: _devices,
                  onVerticalDragDown: _standing ? _touch : null,
                  onVerticalDragStart: _standing ? _grab : null,
                  onVerticalDragUpdate: _standing ? _drag : null,
                  onVerticalDragEnd: _standing ? (_) => _release() : null,
                  onVerticalDragCancel: _standing ? _release : null,
                  onHorizontalDragDown: _standing ? null : _touch,
                  onHorizontalDragStart: _standing ? null : _grab,
                  onHorizontalDragUpdate: _standing ? null : _drag,
                  onHorizontalDragEnd: _standing ? null : (_) => _release(),
                  onHorizontalDragCancel: _standing ? null : _release,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tick marks, slot, filling, cap and focus ring.
class PlainFaderPainter extends CustomPainter {
  const PlainFaderPainter({
    required this.geometry,
    required this.palette,
    required this.cap,
    required this.focused,
  });

  final PlainGeometry geometry;
  final PlainPalette palette;
  final Offset cap;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry, slot = g.slot;
    if (slot.isEmpty) return;
    if (g.standing) _paintTicks(canvas);

    const round = Radius.circular(3);
    final paint = Paint();
    canvas.drawRRect(
        RRect.fromRectAndRadius(slot, round), paint..color = palette.line);
    final filled = g.standing
        ? Rect.fromLTRB(
            slot.left, math.min(cap.dy, slot.bottom), slot.right, slot.bottom)
        : Rect.fromLTRB(
            slot.left, slot.top, math.max(cap.dx, slot.left), slot.bottom);
    canvas.drawRRect(
        RRect.fromRectAndRadius(filled, round), paint..color = palette.fill);

    final ring = Paint()
      ..color = palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (!g.standing) {
      if (focused) canvas.drawCircle(cap, 15, ring);
      canvas.drawCircle(cap, g.capSize.width / 2, paint);
      return;
    }
    final box = Rect.fromCenter(
        center: cap, width: g.capSize.width, height: g.capSize.height);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(7)),
        paint..color = palette.cap);
    if (focused) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(box.inflate(5), const Radius.circular(10)),
          ring);
    }
  }

  void _paintTicks(Canvas canvas) {
    final paint = Paint()
      ..color = palette.line
      ..strokeWidth = 2;
    final length = geometry.capSize.width < 72 ? 6.0 : 14.0;
    for (var volume = 0; volume <= 100; volume += 25) {
      final from = geometry
          .capAt(volume.toDouble())
          .translate(geometry.capSize.width / 2 + 8, 0);
      canvas.drawLine(from, from.translate(length, 0), paint);
    }
  }

  @override
  bool shouldRepaint(PlainFaderPainter old) =>
      geometry != old.geometry ||
      palette != old.palette ||
      cap != old.cap ||
      focused != old.focused;
}
