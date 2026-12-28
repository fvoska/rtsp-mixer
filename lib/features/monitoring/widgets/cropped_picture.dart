import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../models/video_view.dart';

/// The part of the picture this camera was last zoomed to, filling the space
/// it is given. The crop is stored for a 16:9 picture, so the picture gets
/// that shape and what does not fit is cut off evenly.
class CroppedPicture extends StatelessWidget {
  const CroppedPicture({super.key, required this.view, required this.child});

  final VideoView view;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: LayoutBuilder(builder: (context, box) {
            final width = math.max(box.maxWidth, box.maxHeight * 16 / 9);
            final size = Size(width, width * 9 / 16);
            return ClipRect(
              child: OverflowBox(
                minWidth: size.width,
                maxWidth: size.width,
                minHeight: size.height,
                maxHeight: size.height,
                child: Transform(
                  transform: view.toMatrix(size),
                  child: child,
                ),
              ),
            );
          }),
        ),
      );
}
