import 'package:flutter/widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// The live picture of a camera, without controls, for both looks.
///
/// `Video` pauses its player when the app goes to the background unless told
/// otherwise, and this player is also the sound of the room.
Video cameraVideo(VideoController controller,
        {Color fill = const Color(0xFF000000)}) =>
    Video(
      controller: controller,
      controls: NoVideoControls,
      fill: fill,
      pauseUponEnteringBackgroundMode: false,
    );

/// [cameraVideo] for the monitor: see-through where the camera has no picture,
/// as beside an upright one, so that the screen below shows there.
class CameraPicture extends StatelessWidget {
  const CameraPicture(this.controller, {super.key});

  final VideoController controller;

  @override
  Widget build(BuildContext context) =>
      cameraVideo(controller, fill: const Color(0x00000000));
}

/// Says that [picture] is on its way, below it, and goes away once it is there.
/// It must not stay: the picture seldom covers all of the screen.
class PictureOnItsWay extends StatelessWidget {
  const PictureOnItsWay({
    super.key,
    required this.picture,
    required this.child,
  });

  final Widget? picture;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (picture) {
        CameraPicture(:final controller) => ValueListenableBuilder(
            valueListenable: controller.rect,
            // Unknown, or a single pixel, until there is a frame.
            builder: (_, size, child) => size != null && size.width > 1
                ? const SizedBox.shrink()
                : child!,
            child: child,
          ),
        _ => child,
      };
}
