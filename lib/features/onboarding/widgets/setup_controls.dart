import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'setup_style.dart';

/// A surface: moulded plastic on an [edge], or flat when there is none. As
/// high as its child, but never below [minHeight].
class SetupBlock extends StatelessWidget {
  const SetupBlock({
    super.key,
    required this.color,
    required this.child,
    this.edge,
    this.radius = 0,
    this.border,
    this.minHeight = 0,
  });

  static const lip = 6.0;

  final Color color;
  final Color? edge;
  final double radius;
  final BorderSide? border;
  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final under = edge;
    final face = Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: border ?? BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.max(0, minHeight - (under == null ? 0 : lip)),
        ),
        child: child,
      ),
    );
    if (under == null) return face;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: under,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(padding: const EdgeInsets.only(bottom: lip), child: face),
    );
  }
}

/// A [SetupBlock] to press.
class SetupPressable extends StatelessWidget {
  const SetupPressable({
    super.key,
    required this.onPressed,
    required this.color,
    required this.child,
    this.edge,
    this.radius = 0,
    this.border,
    this.minHeight = 48,
    this.padding = EdgeInsets.zero,
    this.toggled,
    this.focusColor,
  });

  final VoidCallback? onPressed;
  final Color color;
  final Color? edge;
  final double radius;
  final BorderSide? border;
  final double minHeight;
  final EdgeInsets padding;

  /// Not null for a switch rather than a button.
  final bool? toggled;
  final Color? focusColor;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          button: toggled == null ? true : null,
          toggled: toggled,
          enabled: onPressed != null,
          child: SetupBlock(
            color: color,
            edge: edge,
            radius: radius,
            border: border,
            minHeight: minHeight,
            child: InkWell(
              onTap: onPressed,
              focusColor: focusColor,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      );
}

/// The one big button of a step.
class SetupCta extends StatelessWidget {
  const SetupCta({
    super.key,
    required this.style,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final SetupStyle style;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onPressed == null && !busy ? 0.55 : 1,
        child: SetupPressable(
          onPressed: busy ? null : onPressed,
          color: style.cta,
          edge: style.ctaEdge,
          radius: style.blockRadius,
          minHeight: 60,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          focusColor: style.ctaInk.withValues(alpha: 0.2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy) ...[
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: style.ctaInk,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: style.label(18, color: style.ctaInk),
                ),
              ),
            ],
          ),
        ),
      );
}

/// An underlined way out of the ordinary path.
class SetupLink extends StatelessWidget {
  const SetupLink({
    super.key,
    required this.label,
    required this.onPressed,
    required this.textStyle,
    this.icon,
    this.flush = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final TextStyle textStyle;
  final IconData? icon;

  /// Starts exactly where the text above it does.
  final bool flush;

  @override
  Widget build(BuildContext context) => SetupPressable(
        onPressed: onPressed,
        color: Colors.transparent,
        radius: 12,
        padding: EdgeInsets.symmetric(horizontal: flush ? 0 : 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 22, color: textStyle.color),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: textStyle.copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: textStyle.color,
                ),
              ),
            ),
          ],
        ),
      );
}

/// A row of a step: a coloured block (Playful), or a line of a list (Plain).
class SetupRow extends StatelessWidget {
  const SetupRow({
    super.key,
    required this.style,
    required this.child,
    this.color,
    this.edge,
    this.onPressed,
    this.toggled,
    this.minHeight = 78,
  });

  final SetupStyle style;
  final Widget child;

  /// The plastic of the block; not used by the Plain look.
  final Color? color;
  final Color? edge;

  /// Null for a row that only holds something to press.
  final VoidCallback? onPressed;
  final bool? toggled;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final toy = style.isToy;
    const padding = EdgeInsets.symmetric(horizontal: 18, vertical: 10);
    final face = toy ? color ?? style.panel : Colors.transparent;
    final under = toy ? edge ?? style.panelEdge : null;
    final radius = toy ? style.blockRadius : 0.0;
    final row = onPressed == null
        ? SetupBlock(
            color: face,
            edge: under,
            radius: radius,
            minHeight: minHeight,
            child: Padding(padding: padding, child: child),
          )
        : SetupPressable(
            onPressed: onPressed,
            toggled: toggled,
            color: face,
            edge: under,
            radius: radius,
            minHeight: minHeight,
            padding: padding,
            child: child,
          );
    if (toy) {
      return Padding(
        padding: EdgeInsets.only(bottom: style.rowGap),
        child: row,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: style.line)),
      ),
      child: row,
    );
  }
}
