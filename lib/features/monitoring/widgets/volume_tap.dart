import 'package:flutter/material.dart';

/// Makes what says that the phone is turned down bring up its slider.
class VolumeTap extends StatelessWidget {
  const VolumeTap({super.key, required this.onTap, required this.child});

  /// Null while there is nothing to turn up.
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    return Semantics(
      button: onTap != null,
      onTapHint: onTap == null ? null : 'show the volume of the phone',
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: child,
      ),
    );
  }
}
