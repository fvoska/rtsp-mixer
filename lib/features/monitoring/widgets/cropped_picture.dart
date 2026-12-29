import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/video_view.dart';
import 'zoom_surface.dart';

/// A live picture among others, filling the space it is given: two fingers
/// zoom, one finger moves a zoomed picture, a double tap zooms and resets, a
/// tap opens it. Shows the part this camera was last zoomed to.
///
/// The crop is stored for a 16:9 picture, so the picture gets that shape and
/// what does not fit is cut off evenly.
class CroppedPicture extends StatefulWidget {
  const CroppedPicture({
    super.key,
    required this.label,
    required this.view,
    required this.onViewChanged,
    required this.onTap,
    required this.focusColor,
    required this.child,
  });

  /// Read out for the button that this is as well.
  final String label;
  final VideoView view;
  final ValueChanged<VideoView> onViewChanged;
  final VoidCallback onTap;
  final Color focusColor;
  final Widget child;

  @override
  State<CroppedPicture> createState() => _CroppedPictureState();
}

class _CroppedPictureState extends State<CroppedPicture> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        label: widget.label,
        excludeSemantics: true,
        onTap: widget.onTap,
        child: FocusableActionDetector(
          onShowFocusHighlight: (on) => setState(() => _focused = on),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
              widget.onTap();
              return null;
            }),
          },
          child: GestureDetector(
            onTap: widget.onTap,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: _focused
                    ? Border.all(color: widget.focusColor, width: 4)
                    : null,
              ),
              child: ZoomSurface(
                view: widget.view,
                onViewChanged: widget.onViewChanged,
                // Around it are other pictures and faders. A finger there is
                // not half of a pinch here.
                reach: 0,
                builder: (_, _, surface) => LayoutBuilder(
                  builder: (context, box) {
                    final width = math.max(box.maxWidth, box.maxHeight * 16 / 9);
                    final height = width * 9 / 16;
                    return ClipRect(
                      child: OverflowBox(
                        minWidth: width,
                        maxWidth: width,
                        minHeight: height,
                        maxHeight: height,
                        child: surface,
                      ),
                    );
                  },
                ),
                child: IgnorePointer(child: widget.child),
              ),
            ),
          ),
        ),
      );
}
