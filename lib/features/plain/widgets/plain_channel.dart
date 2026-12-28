import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../monitoring/models/player_state.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/models/channel_mood.dart';
import '../models/plain_geometry.dart';
import '../models/plain_palette.dart';
import '../models/plain_words.dart';
import 'plain_chart.dart';
import 'plain_fader.dart';
import 'plain_header.dart';
import 'plain_key.dart';
import 'plain_menu.dart';
import 'plain_text.dart';

/// One room of the Plain look: the controls of the toy channel in the same
/// places, and nothing that moves by itself. Fills the size it is given.
///
/// Draws its own background and the hairline to the next room, on the right
/// of a strip and under a lying channel.
class PlainChannel extends StatefulWidget {
  const PlainChannel({
    super.key,
    required this.camera,
    required this.form,
    required this.actions,
    this.levelThreshold = 0.25,
    this.batterySaver = false,
    this.pictureOn = false,
    this.besidePicture = false,
    this.lift,
  });

  final CameraAudioState camera;
  final ChannelForm form;
  final RoomActions actions;

  /// Level from which a room counts as active; the dashed line in the chart.
  final double levelThreshold;
  final bool batterySaver;

  /// The room's picture is on screen: the chart gives way to the fader first,
  /// and the key for it is filled in.
  final bool pictureOn;

  /// A neighbour's picture is on: the same shape as with one's own, so that
  /// the faders stay level.
  final bool besidePicture;

  /// Makes the channel itself, without keys and fader, the handle to move it
  /// by.
  final Widget Function(Widget body)? lift;

  @override
  State<PlainChannel> createState() => _PlainChannelState();
}

class _PlainChannelState extends State<PlainChannel> {
  bool get _short => widget.pictureOn || widget.besidePicture;

  bool _open = false;

  /// Levels arrive four times a second, wordings hardly ever: what was fitted
  /// is kept until something about it changes.
  Object? _fitKey;
  late _Fit _fit;

  @override
  void didUpdateWidget(PlainChannel old) {
    super.didUpdateWidget(old);
    if (old.camera.cameraId != widget.camera.cameraId) _open = false;
  }

  void _toggleMenu() => setState(() => _open = !_open);

  PlainMenuItem _entry(String label, VoidCallback action) => (
        label: label,
        onTap: () {
          setState(() => _open = false);
          action();
        },
      );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_open ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    setState(() => _open = false);
    return KeyEventResult.handled;
  }

  _Fit _fitted(Size size, String name, ChannelMood mood, PlainMeasure measure) {
    final key = (
      size,
      widget.form,
      _short,
      widget.actions.onToggleVideo != null,
      name,
      plainSentence(mood),
      plainWords(mood).first,
      plainWords(mood, explained: true).first,
      plainStress(mood, explained: true),
      measure,
    );
    if (key != _fitKey) {
      _fit = _Fit.of(size, widget.form, name, mood, measure,
          pictureOn: _short,
          videoKey: widget.actions.onToggleVideo != null);
      _fitKey = key;
    }
    return _fit;
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LayoutBuilder(builder: (context, box) {
          final standing = widget.form == ChannelForm.strip ||
              widget.form == ChannelForm.radio;
          return _channel(
            context,
            Size(
              box.hasBoundedWidth ? box.maxWidth : 390,
              box.hasBoundedHeight
                  ? box.maxHeight
                  : standing
                      ? 600
                      : widget.form == ChannelForm.row
                          ? kRowChannelHeight
                          : kSlimChannelHeight,
            ),
          );
        }),
      );

  Widget _channel(BuildContext context, Size size) {
    final camera = widget.camera, actions = widget.actions;
    final mood = ChannelMood.of(camera,
        threshold: widget.levelThreshold, batterySaver: widget.batterySaver);
    final name = plainRoomName(camera.cameraName);
    final c = plainPalette(Theme.of(context), mood);
    final fit = _fitted(size, name, mood, PlainMeasure.of(context));
    final g = fit.geometry, sentence = fit.sentence;
    final metered = mood.isLive && !mood.resting;
    final small = plainText(13, color: c.muted, height: 1);

    final toggleVideo = actions.onToggleVideo, quality = actions.onQuality;
    final reorder = actions.onReorder, on = widget.pictureOn;
    final items = [
      if (toggleVideo != null && g.video == null)
        _entry(widget.pictureOn ? 'Hide video' : 'Video', toggleVideo),
      // A narrow lying channel has room for four; there it can be dragged.
      if (reorder != null && (g.standing || g.video != null || toggleVideo == null))
        _entry('Reorder', reorder),
      if (quality != null) _entry('Quality', quality),
      _entry('Details', actions.onDetails),
      _entry('Remove', actions.onRemove),
    ];
    final menu = g.menu(items.length);
    bool covered(Rect part) => _open && menu.rect.overlaps(part);

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: SizedBox.fromSize(
        size: size,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(child: PlainPaper(paper: c.paper, hatch: c.hatch)),
              if (g.chart case final chart? when metered && sentence == null)
                Positioned.fromRect(
                  rect: chart,
                  child: PlainChart(
                    history: camera.levelHistory,
                    total: camera.levelSamples,
                    threshold: widget.levelThreshold,
                    count: !g.standing ? 60 : (size.width < 150 ? 20 : 30),
                    palette: c,
                  ),
                ),
              if (g.axis case final axis? when metered && sentence == null)
                Positioned.fromRect(
                  rect: axis,
                  child: ExcludeSemantics(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Align(
                          alignment: Alignment.topLeft,
                          child: Text(g.standing ? '60 s' : '60 s ago',
                              maxLines: 1, style: small),
                        ),
                        if (!g.standing)
                          Align(
                            alignment: Alignment.topCenter,
                            child: Text('30 s', maxLines: 1, style: small),
                          ),
                        Align(
                          alignment: Alignment.topRight,
                          child: Text('Now', maxLines: 1, style: small),
                        ),
                      ],
                    ),
                  ),
                ),
              // An empty meter would read as silence, so a resting one is gone.
              if (g.meter case final meter? when !mood.resting)
                Positioned.fromRect(
                  rect: meter,
                  child: PlainMeter(
                    level: mood.level,
                    threshold: widget.levelThreshold.isFinite
                        ? widget.levelThreshold
                        : 0.25,
                    palette: c,
                  ),
                ),
              Positioned.fromRect(
                rect: g.header,
                child: Semantics(
                  container: true,
                  child: PlainHeader(
                    name: name,
                    plan: fit.header,
                    geometry: g,
                    palette: c,
                  ),
                ),
              ),
              if (sentence != null)
                Positioned.fromRect(
                  rect: g.sentence,
                  child: Text(sentence,
                      style: _Fit.sentenceStyle(c.ink, fit.sentenceSize)),
                ),
              // Over what only shows something, under what can be used.
              if (widget.lift case final lift?)
                Positioned.fill(child: lift(const SizedBox.expand())),
              Positioned.fill(
                child: _Covered(
                  covered: covered(g.grip),
                  child: PlainFader(
                    // A finger on one room must not carry over to the next.
                    key: ValueKey(camera.cameraId),
                    geometry: g,
                    palette: c,
                    volume: camera.volume,
                    muted: mood.muted,
                    onVolume: actions.onVolume,
                    label: '$name volume',
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: g.mute,
                child: _Covered(
                  covered: covered(g.mute),
                  child: PlainKey(
                    label: mood.muted ? 'Unmute $name' : 'Mute $name',
                    onTap: actions.onToggleMute,
                    ink: mood.muted ? c.paper : c.ink,
                    fill: mood.muted ? c.ink : null,
                    line: g.standing && !mood.muted ? c.line : null,
                    ring: c.ink,
                    child: PlainGlyphView(
                      mood.muted ? PlainGlyph.muted : PlainGlyph.sound,
                      color: mood.muted ? c.paper : c.ink,
                    ),
                  ),
                ),
              ),
              if (g.video case final video? when toggleVideo != null)
                Positioned.fromRect(
                  rect: video,
                  child: _Covered(
                    covered: covered(video),
                    child: PlainKey(
                      label: 'Picture of $name',
                      toggled: on,
                      onTap: toggleVideo,
                      ink: c.ink,
                      line: on ? c.ink : (g.standing ? c.line : null),
                      ring: c.ink,
                      child: PlainGlyphView(
                        on ? PlainGlyph.videoOn : PlainGlyph.video,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
              if (_open)
                Positioned.fromRect(
                  rect: menu.rect,
                  child: PlainMenu(
                    items: items,
                    columns: menu.columns,
                    pad: g.pad,
                    palette: c,
                  ),
                ),
              Positioned.fromRect(
                rect: g.more,
                child: PlainKey(
                  label: 'More options for $name',
                  onTap: _toggleMenu,
                  expanded: _open,
                  ink: g.standing ? c.ink : c.headerInk,
                  line: g.standing ? c.line : null,
                  ring: g.standing ? c.ink : null,
                  child: PlainGlyphView(
                    _open ? PlainGlyph.close : PlainGlyph.more,
                    color: g.standing ? c.ink : c.headerInk,
                  ),
                ),
              ),
              if (widget.form != ChannelForm.radio)
                Positioned(
                  left: g.standing ? null : 0,
                  top: g.standing ? 0 : null,
                  right: 0,
                  bottom: 0,
                  width: g.standing ? 1 : null,
                  height: g.standing ? null : 1,
                  child: IgnorePointer(child: ColoredBox(color: c.line)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Out of reach for fingers, keys and screen readers while the menu is on
/// top, without losing its state.
class _Covered extends StatelessWidget {
  const _Covered({required this.covered, required this.child});

  final bool covered;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        excluding: covered,
        child: ExcludeFocus(
          excluding: covered,
          child: IgnorePointer(ignoring: covered, child: child),
        ),
      );
}

/// Everything about a channel that depends on how long its texts are.
class _Fit {
  const _Fit._(this.geometry, this.header,
      [this.sentence, this.sentenceSize = 15]);

  final PlainGeometry geometry;
  final PlainHeaderPlan header;

  /// Null when there is nothing to explain or no room to.
  final String? sentence;
  final double sentenceSize;

  static TextStyle sentenceStyle(Color color, double size) =>
      plainText(size, color: color, height: 1.35);

  factory _Fit.of(
    Size size,
    ChannelForm form,
    String name,
    ChannelMood mood,
    PlainMeasure measure, {
    required bool pictureOn,
    required bool videoKey,
  }) {
    const black = Color(0xFF000000);
    (PlainHeaderPlan, PlainGeometry) plan({required bool explained}) {
      final header = PlainHeaderPlan.fit(
        form,
        size,
        name: name,
        words: plainWords(mood, explained: explained),
        stress: plainStress(mood, explained: explained),
        measure: measure,
      );
      return (
        header,
        PlainGeometry.of(
          form,
          size,
          headerHeight: header.height,
          headerReserve: header.reserve,
          valueWidth: math.max(
              40, measure('100%', PlainFader.valueStyle(black)).size.width),
          textScale: measure.scaler.scale(13) / 13,
          pictureOn: pictureOn,
          videoKey: videoKey,
        ),
      );
    }

    final sentence = plainSentence(mood);
    if (sentence != null) {
      final (header, geometry) = plan(explained: true);
      final room = geometry.sentence;
      // Rather in ordinary text than not at all.
      final least = math.min(15.0, 15 * 15 / measure.scaler.scale(15));
      for (final size in {15.0, (15 + least) / 2, least}) {
        final style = sentenceStyle(black, size);
        final needs =
            measure(sentence, style, width: room.width, maxLines: 20);
        if (!needs.cut &&
            needs.size.height <= room.height &&
            measure.longestWord(sentence, style) <= room.width) {
          return _Fit._(geometry, header, sentence, size);
        }
      }
    }
    final (header, geometry) = plan(explained: false);
    return _Fit._(geometry, header);
  }
}
