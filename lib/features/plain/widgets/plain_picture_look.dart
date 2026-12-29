import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/widgets/picture_look.dart';
import '../../monitoring/widgets/zoom_surface.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_mood.dart';
import '../../toy/models/picture_layout.dart';
import '../../toy/widgets/room_tag.dart';
import 'plain_channel.dart';
import 'plain_label.dart';
import 'plain_picture_keys.dart';
import 'plain_room_tags.dart';

/// The full-screen picture without a frame, on a dark ground also by day: this
/// is for looking at a night picture.
class PlainPictureLook extends PictureLook {
  const PlainPictureLook();

  @override
  ThemeData theme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.dark ? theme : AppTheme.dark;
  }

  @override
  Color surround(BuildContext context) =>
      theme(context).scaffoldBackgroundColor;

  @override
  Widget frame(
    BuildContext context, {
    required Size size,
    required ChannelMood mood,
    required ChannelDress dress,
    required Widget child,
  }) =>
      Container(
        key: const ValueKey('picture-frame'),
        width: size.width,
        height: size.height,
        padding: const EdgeInsets.all(PictureLayout.border),
        child: ClipRect(child: child),
      );

  @override
  Widget channel({
    required CameraAudioState camera,
    required ChannelForm form,
    required ChannelDress dress,
    required RoomActions actions,
    required double levelThreshold,
    required bool batterySaver,
  }) =>
      ClipRect(
        clipper: _WithoutHairline(standing: form == ChannelForm.strip),
        child: PlainChannel(
          camera: camera,
          form: form,
          actions: actions,
          levelThreshold: levelThreshold,
          batterySaver: batterySaver,
          pictureOn: true,
        ),
      );

  @override
  Widget tags(
          {required List<TaggedRoom> rooms,
          required bool shown,
          bool upwards = false}) =>
      PlainRoomTags(rooms: rooms, shown: shown, upwards: upwards);

  @override
  Color get darkScreen => PlainOnPicture.screen;

  @override
  Widget note(String words, {Key? key, required ChannelMood mood}) =>
      PlainLabel(
        words,
        key: key,
        size: 18,
        maxLines: 2,
        tone: mood.isGone ? PlainTone.of(mood) : PlainTone.ordinary,
      );

  @override
  Widget backKey({required String label, required VoidCallback onTap}) =>
      PlainPictureKey(
        label: label,
        onTap: onTap,
        child: const Icon(Icons.close_fullscreen_rounded, size: 24),
      );

  @override
  Widget zoomKeys(ZoomHandle zoom) => PlainZoomKeys(zoom: zoom);

  @override
  Widget map(ZoomHandle zoom, {required double width}) => PictureMap(
        view: zoom.shown,
        width: width,
        background: PlainOnPicture.veil,
        stroke: 2,
      );
}

/// Cuts off the line a channel draws towards the next one: here it is alone.
/// Two pixels, because a centred channel may start on half a pixel.
class _WithoutHairline extends CustomClipper<Rect> {
  const _WithoutHairline({required this.standing});

  final bool standing;

  @override
  Rect getClip(Size size) => standing
      ? Rect.fromLTWH(0, 0, size.width - 2, size.height)
      : Rect.fromLTWH(0, 0, size.width, size.height - 2);

  @override
  bool shouldReclip(_WithoutHairline old) => old.standing != standing;
}
