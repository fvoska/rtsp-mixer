import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../monitoring/models/player_state.dart';
import '../../monitoring/models/video_view.dart';
import '../../monitoring/widgets/camera_video.dart';
import '../../monitoring/widgets/cropped_picture.dart';
import '../../toy/models/channel_mood.dart';
import '../../toy/models/monitor_layout.dart';
import '../models/plain_words.dart';
import 'plain_key.dart';
import 'plain_label.dart';
import 'plain_text.dart';

/// One picture of the Plain look, without a frame. Fills the size it is
/// given; nothing in it moves but the picture.
class PlainPictureTile extends StatelessWidget {
  const PlainPictureTile({
    super.key,
    required this.camera,
    required this.kind,
    required this.mood,
    required this.onOpen,
    required this.onHide,
    required this.onShow,
    required this.onView,
    this.picture,
    this.view = VideoView.whole,
    this.named = true,
    this.moreLabel,
    this.onMore,
  });

  final CameraAudioState camera;
  final TileKind kind;
  final ChannelMood mood;

  /// The live picture, or null while there is none.
  final Widget? picture;

  /// The remembered crop.
  final VideoView view;

  /// Shows the room's name; left out right above the room's own channel.
  final bool named;

  /// "Show both" or "Show all", on the only picture of several.
  final String? moreLabel;
  final VoidCallback? onMore;

  final VoidCallback onOpen;
  final VoidCallback onHide;
  final VoidCallback onShow;

  /// Gets the crop after every zoom and move.
  final ValueChanged<VideoView> onView;

  bool get _isPicture => kind == TileKind.picture;

  /// The camera does not answer. One that only sends no sound still shows its
  /// room.
  bool get _isLost =>
      mood.state == ChannelState.reconnecting || mood.state == ChannelState.lost;

  /// What there is to see, if anything.
  Widget? get _live =>
      _isPicture && !_isLost && mood.state != ChannelState.connecting
          ? picture
          : null;

  String get _openLabel =>
      '${plainRoomName(camera.cameraName)}, full screen';

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          if (!size.isFinite || size.shortestSide < 12) {
            return const ColoredBox(color: PlainOnPicture.screen);
          }
          return ClipRect(child: Stack(children: _parts(size)));
        }),
      );

  List<Widget> _parts(Size size) {
    final name = plainRoomName(camera.cameraName);
    final big = size.width > kBigTileWidth;
    // Too low for two labels of ordinary size, or even for two at all.
    final low = size.height < 84, single = size.height < 50;
    final inset = low ? 4.0 : 8.0;
    final text = big ? 16.0 : (low ? 12.0 : 14.0);
    final widest = math.max(0.0, size.width - 2 * inset);
    final nameHeight = named && !single ? text * 2.1 : 0.0;
    final note = _note;
    final more = moreLabel, onMore = this.onMore;

    return [
      Positioned.fill(child: _screen()),
      // A live picture answers to taps itself, beside its other gestures.
      if (kind != TileKind.soundOnly && _live == null)
        Positioned.fill(
          child: PlainKey(
            label: _isPicture ? _openLabel : 'Show picture of $name',
            onTap: _isPicture ? onOpen : onShow,
            ink: PlainOnPicture.ink,
            radius: 0,
            child: const SizedBox.expand(),
          ),
        ),
      if (named && !(single && note != null))
        Positioned(
          left: inset,
          top: inset,
          child: IgnorePointer(
            child: PlainLabel(
              name,
              size: text,
              tone: _isPicture && PlainTone.of(mood) == PlainTone.loud
                  ? PlainTone.loud
                  : PlainTone.ordinary,
              maxWidth: math.max(0, widest - (_isPicture && big ? 40 : 0)),
            ),
          ),
        ),
      if (note case (final words, final tone))
        Positioned(
          left: inset,
          bottom: inset,
          child: IgnorePointer(
            child: tone == null
                ? SizedBox(
                    width: widest,
                    child: Text(
                      words,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: plainText(math.min(14, text),
                          color: const Color(0xFFAFC0BF)),
                    ),
                  )
                : PlainLabel(words,
                    size: math.min(14, text), tone: tone, maxWidth: widest),
          ),
        ),
      if (kind == TileKind.offer)
        Positioned(
          left: inset,
          right: inset,
          bottom: inset,
          height: math.max(
              12, math.min(44, size.height - 2 * inset - nameHeight)),
          // The whole tile answers; this only looks like the key.
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Center(
                child: Container(
                  width: math.min(widest, 240),
                  decoration: BoxDecoration(
                    color: PlainOnPicture.key,
                    borderRadius: BorderRadius.circular(low ? 4 : 8),
                  ),
                  child: _KeyText(size.width < 120 ? 'Show' : 'Show picture'),
                ),
              ),
            ),
          ),
        ),
      if (_isPicture && big)
        Positioned(
          right: 2,
          top: 2,
          width: 44,
          height: 44,
          child: PlainKey(
            label: 'Hide picture of $name',
            onTap: onHide,
            ink: PlainOnPicture.ink,
            fill: PlainOnPicture.dark.withValues(alpha: 0.6),
            radius: 6,
            child: const PlainGlyphView(PlainGlyph.close,
                color: PlainOnPicture.ink),
          ),
        ),
      if (_isPicture && !_isLost && big && more != null && onMore != null)
        Positioned(
          right: 8,
          bottom: 8,
          height: 44,
          child: PlainKey(
            label: more,
            onTap: onMore,
            ink: PlainOnPicture.ink,
            fill: PlainOnPicture.key,
            child: _KeyText(more),
          ),
        ),
    ];
  }

  Widget _screen() {
    if (!_isPicture || _isLost) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: _isPicture ? PlainOnPicture.screen : PlainOnPicture.panel,
          // Tells two dark screens side by side apart.
          border: const Border(
            right: BorderSide(color: PlainOnPicture.edge),
            bottom: BorderSide(color: PlainOnPicture.edge),
          ),
        ),
      );
    }
    return ColoredBox(
      color: PlainOnPicture.screen,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The player needs a moment to deliver its first frame.
          PictureOnItsWay(
            picture: _live,
            child: const _KeyText('Connecting…'),
          ),
          if (_live case final picture?)
            CroppedPicture(
              label: _openLabel,
              view: view,
              onViewChanged: onView,
              onTap: onOpen,
              focusColor: PlainOnPicture.ink,
              child: picture,
            ),
        ],
      ),
    );
  }

  /// The words at the bottom, if any; without a tone they need no attention.
  (String, PlainTone?)? get _note => switch (kind) {
        TileKind.offer => null,
        TileKind.soundOnly => ('Sound only', null),
        TileKind.picture when _isLost || mood.state == ChannelState.silent => (
            mood.words,
            PlainTone.of(mood)
          ),
        TileKind.picture when mood.isHushed => ('Muted', PlainTone.muted),
        TileKind.picture => null,
      };
}

class _KeyText extends StatelessWidget {
  const _KeyText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
        widthFactor: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              maxLines: 1,
              style: plainText(15, color: PlainOnPicture.ink, height: 1.1),
            ),
          ),
        ),
      );
}
