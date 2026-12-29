import 'package:flutter/material.dart';

import '../../toy/models/channel_contract.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_mood.dart';
import '../../toy/widgets/room_tag.dart' show TaggedRoom;
import '../models/player_state.dart';
import 'zoom_surface.dart';

/// The parts of the full-screen picture that differ between the looks. Where
/// they go and what they do is up to the screen.
abstract class PictureLook {
  const PictureLook();

  /// What the screen and its channel are drawn with.
  ThemeData theme(BuildContext context) => Theme.of(context);

  /// Behind everything.
  Color surround(BuildContext context);

  /// Puts the picture into its place of [size], whose outer
  /// `PictureLayout.border` belongs to the frame.
  Widget frame(
    BuildContext context, {
    required Size size,
    required ChannelMood mood,
    required ChannelDress dress,
    required Widget child,
  });

  Widget channel({
    required CameraAudioState camera,
    required ChannelForm form,
    required ChannelDress dress,
    required RoomActions actions,
    required double levelThreshold,
    required bool batterySaver,
  });

  /// The other rooms. [upwards] starts at the bottom left.
  Widget tags(
      {required List<TaggedRoom> rooms,
      required bool shown,
      bool upwards = false});

  /// Screen of a picture that is missing.
  Color get darkScreen;

  /// Words on the screen.
  Widget note(String words, {Key? key, required ChannelMood mood});

  Widget backKey({required String label, required VoidCallback onTap});

  /// At most `ZoomKeys.width` wide.
  Widget zoomKeys(ZoomHandle zoom);

  /// Where the shown part lies in the whole picture.
  Widget map(ZoomHandle zoom, {required double width});
}
