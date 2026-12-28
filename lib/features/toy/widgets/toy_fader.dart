import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';
import '../models/channel_geometry.dart';
import '../models/channel_palette.dart';
import 'toy_channel_art.dart';
import 'toy_channel_label.dart';

/// The volume fader. Lies in the coordinates of its channel, so it has to be
/// given the channel's whole area.
///
/// A drag moves the cap by the finger's travel from where the cap was; where
/// the finger lands does not matter, and a tap does nothing. A sleepy thumb
/// must not be able to jump the volume.
class ToyFader extends StatefulWidget {
  const ToyFader({
    super.key,
    required this.geometry,
    required this.palette,
    required this.knob,
    required this.volume,
    required this.onVolume,
    required this.label,
    this.still = false,
  });

  final ChannelGeometry geometry;
  final ChannelPalette palette;
  final ToyKnob knob;

  /// 0..100.
  final double volume;
  final ValueChanged<double> onVolume;

  /// Read out by a screen reader, for example "Nursery volume".
  final String label;

  /// Reduced motion: the cap does not squash while held.
  final bool still;

  @override
  State<ToyFader> createState() => _ToyFaderState();
}

class _ToyFaderState extends State<ToyFader>
    with SingleTickerProviderStateMixin {
  static const _step = 5.0;

  /// A two-finger scroll on a trackpad is meant for the page, not the volume.
  static const _devices = {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  late final AnimationController _squash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );

  /// What the finger asks for while it is down; the state behind
  /// [ToyFader.volume] may lag a frame or more behind.
  double? _held;

  /// The finger's own position, which may run past the ends.
  double _finger = 0;

  /// Where the finger landed, and how far it went before the cap started to
  /// follow. The gesture itself may start on touch, and a tap is never
  /// perfectly still.
  Offset _down = Offset.zero;
  double _lead = 0;
  static const _tapWobble = 6.0;

  /// Last value asked for by a key or a screen reader, until the state had a
  /// chance to follow: quick steps must add up.
  double? _asked;
  bool _focused = false;

  double get _volume =>
      _held ??
      _asked ??
      (widget.volume.isFinite ? widget.volume.clamp(0.0, 100.0) : 0.0);

  bool get _standing => widget.geometry.standing;

  @override
  void didUpdateWidget(ToyFader old) {
    super.didUpdateWidget(old);
    _asked = null;
  }

  double _along(Offset travel) => _standing ? -travel.dy : travel.dx;

  @override
  void dispose() {
    _squash.dispose();
    super.dispose();
  }

  void _touch(DragDownDetails details) => _down = details.localPosition;

  void _grab(DragStartDetails details) {
    _finger = _volume;
    _lead = _along(details.localPosition - _down);
    setState(() => _held = _volume);
    if (!widget.still) _squash.forward();
  }

  void _drag(DragUpdateDetails details) {
    final moved = _along(details.delta);
    if (!moved.isFinite) return;
    if (_lead.abs() < _tapWobble) {
      _lead += moved;
      return;
    }
    _finger += moved / widget.geometry.travel * 100;
    final next = _finger.clamp(0.0, 100.0).roundToDouble();
    if (next == _held) return;
    setState(() => _held = next);
    widget.onVolume(next);
  }

  void _release() {
    if (!mounted) return;
    setState(() => _held = null);
    _squash.reverse();
  }

  double _stepped(double by) =>
      (_volume + by).clamp(0.0, 100.0).roundToDouble();

  void _nudge(double by) {
    final next = _stepped(by);
    if (next == _volume) return;
    setState(() => _asked = next);
    widget.onVolume(next);
    // Whoever has not followed by the next frame did not take the value.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _asked != null) setState(() => _asked = null);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // With a remote control the arrows across the fader leave it.
    final remote = MediaQuery.maybeNavigationModeOf(context) ==
        NavigationMode.directional;
    final along = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => (by: _step, own: _standing),
      LogicalKeyboardKey.arrowDown => (by: -_step, own: _standing),
      LogicalKeyboardKey.arrowRight => (by: _step, own: !_standing),
      LogicalKeyboardKey.arrowLeft => (by: -_step, own: !_standing),
      _ => null,
    };
    if (along == null || (remote && !along.own)) return KeyEventResult.ignored;
    _nudge(along.by);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.geometry;
    final volume = _volume;
    final cap = g.capAt(volume);
    final label = ToyArt.capLabel(widget.knob, _standing);
    final number = Rect.fromCenter(
      center: cap + label.at * g.capScale - const Offset(0, 1),
      width: math.min(label.room, g.capWidth) * g.capScale,
      height: 32 * g.capScale,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          // Only the grip takes hold of it. The rest belongs to the channel.
          child: IgnorePointer(
            child: CustomPaint(
            painter: _FaderPainter(
              geometry: g,
              palette: widget.palette,
              knob: widget.knob,
              cap: cap,
              focused: _focused,
              squash: _squash,
            ),
          )),
        ),
        Positioned.fromRect(
          rect: number,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${volume.round()}%',
                  maxLines: 1,
                  style: toyText(16, color: widget.palette.capInk, height: 1)
                      .copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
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
            value: '${volume.round()}%',
            increasedValue: '${_stepped(_step).round()}%',
            decreasedValue: '${_stepped(-_step).round()}%',
            onIncrease: () => _nudge(_step),
            onDecrease: () => _nudge(-_step),
            child: Focus(
              onFocusChange: (on) => setState(() => _focused = on),
              onKeyEvent: _onKey,
              child: MouseRegion(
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

/// Scale marks, slot, filling and cap.
class _FaderPainter extends CustomPainter {
  _FaderPainter({
    required this.geometry,
    required this.palette,
    required this.knob,
    required this.cap,
    required this.focused,
    required this.squash,
  }) : super(repaint: squash);

  final ChannelGeometry geometry;
  final ChannelPalette palette;
  final ToyKnob knob;
  final Offset cap;
  final bool focused;
  final Animation<double> squash;

  static const _spring = Cubic(.3, 1.8, .5, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final slot = geometry.slot;
    if (slot.isEmpty) return;
    _paintMarks(canvas);
    final paint = Paint();
    canvas.drawRRect(
      RRect.fromRectAndRadius(slot, const Radius.circular(8)),
      paint..color = ToyColors.black,
    );
    final filled = geometry.standing
        ? Rect.fromLTRB(slot.left + 4, math.min(cap.dy, slot.bottom - 4),
            slot.right - 4, slot.bottom - 4)
        : Rect.fromLTRB(slot.left + 4, slot.top + 4,
            math.max(cap.dx, slot.left + 4), slot.bottom - 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(filled, const Radius.circular(4)),
      paint..color = palette.fill,
    );

    canvas.save();
    canvas.translate(cap.dx, cap.dy);
    canvas.scale(geometry.capScale);
    final t = _spring.transform(squash.value.clamp(0.0, 1.0));
    canvas.save();
    canvas.scale(1 + 0.1 * t, 1 - 0.08 * t);
    ToyArt.paintCap(
      canvas,
      knob,
      color: palette.cap,
      width: geometry.capWidth,
      standing: geometry.standing,
    );
    canvas.restore();
    if (focused) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 92, height: 60),
          const Radius.circular(16),
        ),
        Paint()
          ..color = palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    canvas.restore();
  }

  void _paintMarks(Canvas canvas) {
    // The radio's fader stands at the edge, without room for marks.
    if (geometry.form == ChannelForm.radio) return;
    final paint = Paint()
      ..color = palette.dark
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i <= 5; i++) {
      final at = geometry.capAt(i * 20);
      if (!geometry.standing) {
        canvas.drawLine(at.translate(0, 15), at.translate(0, 19), paint);
      } else {
        final from = geometry.capWidth / 2 + (geometry.tight ? 5 : 11);
        final length = geometry.tight ? 5.0 : 12.0;
        for (final side in const [-1, 1]) {
          canvas.drawLine(at.translate(side * from, 0),
              at.translate(side * (from + length), 0), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_FaderPainter old) =>
      geometry != old.geometry ||
      palette != old.palette ||
      knob != old.knob ||
      cap != old.cap ||
      focused != old.focused ||
      squash != old.squash;
}
