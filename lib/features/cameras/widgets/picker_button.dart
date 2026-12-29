import 'package:flutter/material.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/theme/toy_plate.dart';

/// The wide buttons of the idle Monitor tab. Words wrap instead of shrinking.
class PickerButton extends StatelessWidget {
  const PickerButton({
    super.key,
    required this.look,
    required this.label,
    required this.onPressed,
    this.primary = true,
  });

  final AppLook look;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  static const _height = Size(64, 60);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Already large, and on a small screen the list needs the space.
    final words = Text(
      label,
      textAlign: TextAlign.center,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5),
    );
    if (look == AppLook.toy) {
      final toy = context.toy;
      final style = toyKeyStyle(
        face: primary ? toy.accent : ToyColors.cream,
        edge: primary ? toy.accentEdge : ToyColors.creamEdge,
        ink: primary ? toy.onAccent : ToyColors.black,
        // Not a key: cream would look like one by day.
        offFace: Color.lerp(toy.ground, toy.ink, 0.12),
        offInk: toy.ink,
        minimumSize: _height,
        textStyle: theme.textTheme.titleMedium
            ?.copyWith(fontSize: 18, height: 1.2),
      );
      return SizedBox(
        width: double.infinity,
        child: FilledButton(style: style, onPressed: onPressed, child: words),
      );
    }
    final scheme = theme.colorScheme;
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 10);
    final text = theme.textTheme.titleMedium
        ?.copyWith(fontSize: 18, height: 1.2, fontWeight: FontWeight.w600);
    return SizedBox(
      width: double.infinity,
      child: primary
          ? FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: _height,
                padding: padding,
                shape: shape,
                textStyle: text,
                disabledBackgroundColor: scheme.surfaceContainerHighest,
                disabledForegroundColor: scheme.onSurface,
              ),
              onPressed: onPressed,
              child: words,
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: _height,
                padding: padding,
                shape: shape,
                textStyle: text,
                foregroundColor: scheme.onSurface,
              ),
              onPressed: onPressed,
              child: words,
            ),
    );
  }
}

/// Starts the session. Says how many rooms it starts, or why it cannot.
class StartButton extends StatefulWidget {
  const StartButton({
    super.key,
    required this.look,
    required this.chosen,
    required this.usable,
    required this.onStart,
  });

  final AppLook look;

  /// Rooms that would be started, out of those that could be.
  final int chosen;
  final int usable;
  final Future<void> Function() onStart;

  @override
  State<StartButton> createState() => _StartButtonState();
}

class _StartButtonState extends State<StartButton> {
  bool _starting = false;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await widget.onStart();
    } catch (e) {
      appLog('UI', 'Start failed: $e');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.chosen;
    final label = _starting
        ? 'Starting'
        : n > 0
            ? 'Start listening to $n ${n == 1 ? 'room' : 'rooms'}'
            : widget.usable > 0
                ? 'Switch on a room to start'
                : 'No room can be heard yet';
    return PickerButton(
      look: widget.look,
      label: label,
      onPressed: _starting || n == 0 ? null : _start,
    );
  }
}
