import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';

/// A moulded key: plastic standing on a darker edge, that sinks when pressed.
/// Fills the size it is given.
class ToyKey extends StatefulWidget {
  const ToyKey({
    super.key,
    required this.label,
    required this.onPressed,
    required this.color,
    required this.edge,
    required this.ink,
    required this.child,
    this.tooltip = false,
    this.lip = 6,
    this.radius = 16,
  });

  /// The cream key: the plain, always readable one.
  const ToyKey.cream({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.tooltip = false,
    this.lip = 6,
    this.radius = 16,
  })  : color = ToyColors.cream,
        edge = ToyColors.creamEdge,
        ink = ToyColors.black;

  /// What it does, for screen readers and as [tooltip].
  final String label;
  final VoidCallback onPressed;
  final Color color;
  final Color edge;
  final Color ink;

  /// Shows [label] on hover or long press; for keys without words on them.
  final bool tooltip;

  /// Height of the edge under the key.
  final double lip;
  final double radius;
  final Widget child;

  @override
  State<ToyKey> createState() => _ToyKeyState();
}

class _ToyKeyState extends State<ToyKey> {
  bool _down = false;
  bool _focused = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final sink = _down ? widget.lip * 0.6 : 0.0;
    final radius = BorderRadius.circular(widget.radius);
    Widget key = Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.onPressed,
          child: AnimatedPadding(
            duration: still ? Duration.zero : const Duration(milliseconds: 80),
            padding: EdgeInsets.only(top: sink),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.edge,
                borderRadius: radius,
              ),
              child: Padding(
                padding: EdgeInsets.only(bottom: widget.lip - sink),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: radius,
                    border: _focused
                        ? Border.all(color: widget.ink, width: 3)
                        : null,
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      fontFamily: ToyTheme.family,
                      fontSize: 17,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: widget.ink,
                    ),
                    maxLines: 1,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip) {
      key = Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: key,
      );
    }
    return key;
  }
}
