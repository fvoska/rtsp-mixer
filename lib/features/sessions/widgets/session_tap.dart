import 'package:flutter/material.dart';

/// Makes [child] one button that opens a session, or with no [onTap] just a
/// picture of one. Screen readers hear [label] instead of the drawing.
class SessionTap extends StatelessWidget {
  const SessionTap({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.radius = 0,
  });

  final String label;
  final VoidCallback? onTap;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: onTap == null ? null : true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Stack(
          children: [
            child,
            // On top, so that the answer to a touch shows over the painting.
            if (onTap != null) Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(radius),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Whether text is set so large that two columns no longer fit side by side.
bool hasBigText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;
