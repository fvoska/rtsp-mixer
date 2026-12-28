import 'dart:ui' show Color;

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
