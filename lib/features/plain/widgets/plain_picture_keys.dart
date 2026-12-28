import 'package:flutter/material.dart';

import '../../monitoring/widgets/zoom_surface.dart';
import 'plain_label.dart';
import 'plain_text.dart';

/// Show all, -, 2.2×, +.
class PlainZoomKeys extends StatelessWidget {
  const PlainZoomKeys({super.key, required this.zoom});

  final ZoomHandle zoom;

  @override
  Widget build(BuildContext context) {
    final times = zoomTimes(zoom.heading.scale);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (zoom.heading.isZoomed) ...[
          Flexible(
            child: PlainPictureKey(
              label: 'Show all',
              width: null,
              onTap: zoom.showAll,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Show all', maxLines: 1),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        PlainPictureKey(
          label: 'Zoom out',
          onTap: zoom.canZoomOut ? zoom.stepOut : null,
          onHoldStart: zoom.startZoomOut,
          onHoldEnd: zoom.stopZoom,
          child: const Icon(Icons.remove_rounded, size: 26),
        ),
        SizedBox(
          width: 56,
          child: Semantics(
            container: true,
            label: 'Zoom $times times',
            excludeSemantics: true,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: PlainLabel('$times×', size: 15),
              ),
            ),
          ),
        ),
        PlainPictureKey(
          label: 'Zoom in',
          onTap: zoom.canZoomIn ? zoom.stepIn : null,
          onHoldStart: zoom.startZoomIn,
          onHoldEnd: zoom.stopZoom,
          child: const Icon(Icons.add_rounded, size: 26),
        ),
      ],
    );
  }
}

/// A key lying on the picture. Can repeat while held down.
class PlainPictureKey extends StatelessWidget {
  const PlainPictureKey({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.width = 48,
    this.onHoldStart,
    this.onHoldEnd,
  });

  final String label;
  final VoidCallback? onTap;

  /// Null: as wide as its words.
  final double? width;
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    final ink = PlainOnPicture.ink.withValues(alpha: on ? 1 : 0.45);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      // Long-press belongs to holding; a mouse still gets the tooltip.
      triggerMode: TooltipTriggerMode.manual,
      child: Semantics(
        button: true,
        enabled: on,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          excludeFromSemantics: true,
          onLongPressStart:
              on && onHoldStart != null ? (_) => onHoldStart!() : null,
          onLongPressEnd: onHoldEnd == null ? null : (_) => onHoldEnd!(),
          onLongPressCancel: onHoldEnd,
          child: Material(
            color: PlainOnPicture.veil,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              focusColor: PlainOnPicture.ink.withValues(alpha: 0.3),
              splashColor: PlainOnPicture.ink.withValues(alpha: 0.2),
              child: Container(
                width: width,
                height: 48,
                padding: width == null
                    ? const EdgeInsets.symmetric(horizontal: 14)
                    : null,
                child: IconTheme(
                  data: IconThemeData(color: ink),
                  child: DefaultTextStyle(
                    style: plainText(16, color: ink, height: 1.1),
                    child: Center(
                      widthFactor: width == null ? 1 : null,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
