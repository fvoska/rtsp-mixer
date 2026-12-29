import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/widgets/zoom_surface.dart';

/// Fades keys out and back in. They take touches and the focus only once they
/// have been back for the length of a double-tap, so that neither tap of the
/// touch that woke them can press what was not to be seen.
class FadingKeys extends StatefulWidget {
  const FadingKeys({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  State<FadingKeys> createState() => _FadingKeysState();
}

class _FadingKeysState extends State<FadingKeys> {
  bool _ready = false;
  Timer? _getReady;

  @override
  void initState() {
    super.initState();
    if (widget.shown) _appear();
  }

  @override
  void didUpdateWidget(FadingKeys old) {
    super.didUpdateWidget(old);
    if (widget.shown == old.shown) return;
    if (widget.shown) {
      _appear();
    } else {
      _getReady?.cancel();
      _ready = false;
    }
  }

  void _appear() {
    _getReady?.cancel();
    _getReady = Timer(kDoubleTapTimeout, () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _getReady?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !_ready,
        child: ExcludeFocus(
          excluding: !_ready,
          child: AnimatedOpacity(
            opacity: widget.shown ? 1 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Duration(milliseconds: widget.shown ? 150 : 300),
            child: widget.child,
          ),
        ),
      );
}

/// Show all, -, 2.2×, +.
class ZoomKeys extends StatelessWidget {
  const ZoomKeys({super.key, required this.zoom});

  /// With "Show all" at the largest text.
  static const width = 284.0;

  final ZoomHandle zoom;

  @override
  Widget build(BuildContext context) {
    final times = zoomTimes(zoom.heading.scale);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (zoom.heading.isZoomed) ...[
          Flexible(
            child: PictureKey(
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
        PictureKey(
          label: 'Zoom out',
          onTap: zoom.canZoomOut ? zoom.stepOut : null,
          onHoldStart: zoom.startZoomOut,
          onHoldEnd: zoom.stopZoom,
          child: const Icon(Icons.remove_rounded, size: 28),
        ),
        const SizedBox(width: 6),
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: ToyColors.black,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Semantics(
            container: true,
            label: 'Zoom $times times',
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$times×',
                style: PictureKey.text.copyWith(
                  color: ToyColors.cream,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        PictureKey(
          label: 'Zoom in',
          onTap: zoom.canZoomIn ? zoom.stepIn : null,
          onHoldStart: zoom.startZoomIn,
          onHoldEnd: zoom.stopZoom,
          child: const Icon(Icons.add_rounded, size: 28),
        ),
      ],
    );
  }
}

/// A flat key lying on the picture. Can repeat while held down.
class PictureKey extends StatelessWidget {
  const PictureKey({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.color = ToyColors.cream,
    this.width = 48,
    this.onHoldStart,
    this.onHoldEnd,
  });

  static const text = TextStyle(
    fontFamily: ToyTheme.family,
    fontSize: 16,
    height: 1.1,
    fontWeight: FontWeight.w800,
  );

  final String label;
  final VoidCallback? onTap;
  final Color color;

  /// Null: as wide as its words.
  final double? width;
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = color == ToyColors.black;
    final ink = dark ? ToyColors.cream : ToyColors.black;
    final on = onTap != null;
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
          onLongPressStart: on && onHoldStart != null
              ? (_) => onHoldStart!()
              : null,
          onLongPressEnd: onHoldEnd == null ? null : (_) => onHoldEnd!(),
          onLongPressCancel: onHoldEnd,
          child: Material(
            color: on ? color : Color.lerp(color, ToyColors.black, 0.45),
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              focusColor: dark ? const Color(0xFF6B5D54) : context.toy.accent,
              splashColor: ink.withValues(alpha: 0.18),
              child: Container(
                width: width,
                height: 48,
                alignment: width == null ? null : Alignment.center,
                padding: width == null
                    ? const EdgeInsets.symmetric(horizontal: 14)
                    : null,
                child: IconTheme(
                  data: IconThemeData(color: ink),
                  child: DefaultTextStyle(
                    style: text.copyWith(color: ink),
                    child: width == null ? Center(widthFactor: 1, child: child) : child,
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
