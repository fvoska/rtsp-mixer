import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/models/player_state.dart';
import '../helpers/cover_picture.dart' show openCover;
import '../helpers/sticker_picture.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';
import '../models/channel_geometry.dart';
import '../models/channel_mood.dart';
import '../models/channel_palette.dart';
import 'plug_button.dart';
import 'toy_channel_art.dart';
import 'toy_channel_key.dart';
import 'toy_channel_label.dart';
import 'toy_channel_menu.dart';
import 'toy_channel_motion.dart';
import 'toy_channel_painter.dart';
import 'toy_channel_tape.dart';
import 'toy_fader.dart';

/// One room of the toy mixing desk. Fills the size it is given.
///
/// Shows what [ChannelMood] says about [camera] and hands every wish to
/// [actions]; it never touches a stream itself. The plug's cable reaches about
/// 20 dp out of the channel: above a standing one, left of a lying one.
class ToyChannel extends StatefulWidget {
  const ToyChannel({
    super.key,
    required this.camera,
    required this.form,
    required this.dress,
    required this.actions,
    this.levelThreshold = 0.25,
    this.batterySaver = false,
    this.pictureOn = false,
    this.showMenu = true,
    this.lift,
    this.wired = false,
    this.unplugged = false,
  });

  final CameraAudioState camera;
  final ChannelForm form;
  final ChannelDress dress;
  final RoomActions actions;
  final double levelThreshold;
  final bool batterySaver;

  /// The room's picture is on screen: standing channels leave out the speaker
  /// so the fader keeps its length, and the video key is lit.
  final bool pictureOn;

  /// False leaves out the more key and its menu, and the plug cannot be pulled,
  /// for a channel that is only being looked at.
  final bool showMenu;

  /// Someone draws a cable from the edge of the channel to its picture. Without
  /// one the cable goes over the edge and down the back, so it never ends in
  /// the air or seems to lead into what is next to it.
  final bool wired;

  /// The room is on its way out of the session: its plug is pulled.
  final bool unplugged;

  /// Makes the plastic itself, without keys and fader, the handle to move the
  /// channel by.
  final Widget Function(Widget body)? lift;

  @override
  State<ToyChannel> createState() => _ToyChannelState();
}

class _ToyChannelState extends State<ToyChannel>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final ChannelMotion _motion;
  SpeakerHoles? _holes;
  bool _open = false;

  /// The picture on the sticker, once it is open.
  ui.Image? _picture;

  /// And the one in the speaker while it is muted.
  ui.Image? _cover;
  bool _coverFailed = false;
  bool _visible = true;

  /// Layout of the last build, kept while nothing it depends on changed:
  /// the level changes four times a second, the words hardly ever.
  Object? _planKey;
  late ChannelGeometry _geometry;
  late ChannelLabelPlan _plan;

  @override
  void initState() {
    super.initState();
    _motion = ChannelMotion(this);
    WidgetsBinding.instance.addObserver(this);
    _openPicture();
    _openCover();
  }

  Future<void> _openCover() async {
    final data = widget.dress.cover;
    final cover = data == null ? null : await openCover(data);
    if (mounted && widget.dress.cover == data && data != null) {
      setState(() {
        _cover = cover;
        _coverFailed = cover == null;
      });
    }
  }

  Future<void> _openPicture() async {
    final data = widget.dress.picture;
    final picture = data == null ? null : await openSticker(data);
    // Another one may have been picked meanwhile.
    if (mounted && widget.dress.picture == data && picture != _picture) {
      setState(() => _picture = picture);
    }
  }

  @override
  void didUpdateWidget(ToyChannel old) {
    super.didUpdateWidget(old);
    if (old.dress.picture != widget.dress.picture) {
      _picture = null;
      _openPicture();
    }
    if (old.dress.cover != widget.dress.cover) {
      _cover = null;
      _coverFailed = false;
      _openCover();
    }
    if (old.camera.cameraId != widget.camera.cameraId || !widget.showMenu) {
      _open = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused;
    if (mounted && visible != _visible) setState(() => _visible = visible);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  bool get _hasVideoKey =>
      widget.showMenu && widget.actions.onToggleVideo != null;

  void _measure(Size size, String name, ChannelMood mood, TextScaler scaler) {
    final battery = mood.lowBattery != null;
    final key = (
      widget.form,
      size,
      widget.showMenu,
      _hasVideoKey,
      battery,
      name,
      mood.words,
      mood.isAlarm,
      scaler,
    );
    if (key == _planKey) return;
    ChannelGeometry layOut([double textHeight = 0]) => ChannelGeometry.of(
          widget.form,
          size,
          battery: battery,
          textHeight: textHeight,
          menuKey: widget.showMenu,
          videoKey: _hasVideoKey,
        );
    var geometry = layOut();
    ChannelLabelPlan fit([int? nameLines]) => ChannelLabelPlan.fit(
          geometry,
          name: name,
          mood: mood,
          scaler: scaler,
          nameLines: nameLines,
        );
    var plan = fit();
    if (plan.height > geometry.text.height) {
      geometry = layOut(plan.height);
      // Still too little room: the second line of the name goes first.
      if (geometry.standing && plan.height > geometry.text.height + 0.5) {
        plan = fit(1);
        geometry = layOut(plan.height);
      }
    }
    _geometry = geometry;
    _plan = plan;
    _planKey = key;
  }

  SpeakerHoles? _speakerHoles() {
    final speaker = _geometry.speaker;
    final radius = speaker.width / 2, holes = _holes;
    if (holes != null &&
        holes.radius == radius &&
        holes.pattern == widget.dress.speaker) {
      return holes;
    }
    return _holes = SpeakerHoles(widget.dress.speaker, radius);
  }

  void _choose(VoidCallback action) {
    if (mounted) setState(() => _open = false);
    action();
  }

  List<ToyMenuItem> _menuItems() {
    final a = widget.actions;
    final quality = a.onQuality, reorder = a.onReorder;
    ToyMenuItem item(String label, VoidCallback action,
            {bool bright = false}) =>
        (label: label, onTap: () => _choose(action), bright: bright);
    return [
      item('Dress up', a.onDressUp, bright: true),
      if (reorder != null) item('Reorder', reorder),
      if (quality != null) item('Quality', quality),
      item('Details', a.onDetails),
      item('Remove', a.onRemove),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final scaler =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final showing = _visible && TickerMode.valuesOf(context).enabled;
    final mode = ToyMode.of(context);
    final mood = ChannelMood.of(
      widget.camera,
      threshold: widget.levelThreshold,
      batterySaver: widget.batterySaver,
    );
    final name = toyRoomName(widget.camera.cameraName);
    final palette = ChannelPalette.of(
      widget.dress.plastic,
      mode,
      hushed: mood.isHushed,
      gone: mood.isGone,
      accent: context.toy.accent,
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = _sizeIn(constraints);
          _measure(size, name, mood, scaler);
          final holes = _speakerHoles();
          _motion.follow(
            mood,
            still: still,
            idle: showing && !widget.batterySaver,
            speaker: holes != null,
            unplugged: widget.unplugged,
          );
          // Inside the LayoutBuilder, which repaints with every rebuild: a
          // level change in one room rebuilds the channels of all rooms.
          return RepaintBoundary(
            child: SizedBox.fromSize(
              size: size,
              child: _Tilt(
                geometry: _geometry,
                lost: mood.state == ChannelState.lost,
                still: still,
                child: TweenAnimationBuilder<ChannelPalette>(
                  tween: ChannelPaletteTween(end: palette),
                  duration:
                      still ? Duration.zero : const Duration(milliseconds: 350),
                  builder: (context, palette, _) =>
                      _parts(palette, mood, name, holes, still),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Size _sizeIn(BoxConstraints box) {
    final width = box.hasBoundedWidth
        ? box.maxWidth
        : (widget.form == ChannelForm.strip ? 178.0 : 366.0);
    final height = switch (widget.form) {
      ChannelForm.row => kRowChannelHeight,
      ChannelForm.slim => kSlimChannelHeight,
      _ => box.hasBoundedHeight ? box.maxHeight : 620.0,
    };
    return Size(width, height);
  }

  /// The menu of a channel that is too small to have it on itself.
  void _openSheet(String name) => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child:
                      Text(name, style: Theme.of(sheet).textTheme.titleLarge),
                ),
                for (final item in _menuItems())
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(item.label),
                    onTap: () {
                      Navigator.of(sheet).pop();
                      item.onTap();
                    },
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      );

  static Widget _fixed(Widget body) => body;

  Widget _parts(
    ChannelPalette palette,
    ChannelMood mood,
    String name,
    SpeakerHoles? holes,
    bool still,
  ) {
    final g = _geometry, more = _geometry.more, video = _geometry.video;
    final on = widget.pictureOn;
    final threshold = widget.levelThreshold.isFinite
        ? widget.levelThreshold.clamp(0.0, 0.95)
        : 0.25;
    final mute = muteKeyColors(
      toy: context.toy,
      muted: mood.muted,
      dark: palette.dark,
      ink: palette.keyInk,
    );
    // Parts of the name peeking out around the menu only confuse.
    final covered = _open && g.menu.intersect(g.text).height > 16;
    // What the open menu lies on must not be reachable behind it.
    Widget unlessCovered(Rect part, Widget child) {
      final out = _open && g.menu.overlaps(part);
      return ExcludeFocus(
        excluding: out,
        child: ExcludeSemantics(excluding: out, child: child),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: (widget.lift ?? _fixed)(CustomPaint(
            painter: ToyChannelPainter(
              geometry: g,
              palette: palette,
              dress: widget.dress,
              mood: mood,
              bars: soundBars(
                mood.isLive ? widget.camera.levelHistory : const [],
                g.barCount,
                total: widget.camera.levelSamples,
              ),
              threshold: threshold,
              holes: holes,
              motion: _motion,
              covered: covered,
              picture: _picture,
              cover: _cover,
              coverFailed: _coverFailed,
              wired: widget.wired,
            ),
          )),
        ),
        if (!covered)
          Positioned.fromRect(
            rect: g.text,
            child: IgnorePointer(
              child: ToyChannelLabel(
                geometry: g,
                palette: palette,
                plan: _plan,
                name: name,
                alarm: mood.isAlarm,
              ),
            ),
          ),
        // Below fader and keys, which go first where they come close.
        if (widget.showMenu)
          Positioned.fromRect(
            rect: g.unplug,
            child: unlessCovered(
              g.unplug,
              // Held, the plug lifts the channel like the plastic around it.
              // Keyboards have the menu: with the focus, the plug would come
              // before the fader of every room.
              (widget.lift ?? _fixed)(ExcludeFocus(
                child: PlugButton(
                  label: 'Unplug $name to remove it',
                  onTap: () => _choose(widget.actions.onRemove),
                ),
              )),
            ),
          ),
        Positioned.fill(
          child: unlessCovered(
            g.grip,
            ToyFader(
              geometry: g,
              palette: palette,
              knob: widget.dress.knob,
              volume: widget.camera.volume,
              onVolume: widget.actions.onVolume,
              label: '$name volume',
              still: still,
            ),
          ),
        ),
        if (mood.isHushed)
          Positioned.fromRect(
            rect: g.tapeAt(widget.camera.volume),
            child: Transform.rotate(
              angle: g.tapeAngle,
              child: ToyChannelTape(motion: _motion),
            ),
          ),
        Positioned.fromRect(
          rect: g.mute,
          child: unlessCovered(
            g.mute,
            ToyChannelKey(
              label: mood.muted ? 'Unmute $name' : 'Mute $name',
              onTap: widget.actions.onToggleMute,
              color: mute.color,
              edge: mute.edge,
              ink: mute.ink,
              gap: g.muteGap,
              child: ToyKeyIconView(
                mood.muted ? ToyKeyIcon.muted : ToyKeyIcon.sound,
                color: mute.ink,
              ),
            ),
          ),
        ),
        if (video != null)
          Positioned.fromRect(
            rect: video,
            child: unlessCovered(
              video,
              ToyChannelKey(
                label: 'Picture of $name',
                toggled: on,
                onTap: () => widget.actions.onToggleVideo?.call(),
                color: on ? ToyColors.cream : palette.dark,
                edge: on ? ToyColors.creamEdge : null,
                ink: on ? ToyColors.black : palette.keyInk,
                gap: g.videoGap,
                child: ToyKeyIconView(
                  ToyKeyIcon.video,
                  color: on ? ToyColors.black : palette.keyInk,
                ),
              ),
            ),
          ),
        if (more != null)
          Positioned.fromRect(
            rect: more,
            child: ToyChannelKey(
              label: 'More options for $name',
              onTap: () => g.menuFits
                  ? setState(() => _open = !_open)
                  : _openSheet(name),
              expanded: _open,
              color: palette.dark,
              ink: palette.keyInk,
              gap: g.moreGap,
              child: ToyKeyIconView(ToyKeyIcon.more, color: palette.keyInk),
            ),
          ),
        if (_open)
          Positioned.fromRect(
            rect: g.menu,
            child: ToyChannelMenu(
              geometry: g,
              palette: palette,
              items: _menuItems(),
            ),
          ),
      ],
    );
  }
}

/// A lost channel hangs askew from its one remaining screw.
class _Tilt extends StatelessWidget {
  const _Tilt({
    required this.geometry,
    required this.lost,
    required this.still,
    required this.child,
  });

  final ChannelGeometry geometry;
  final bool lost;
  final bool still;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = geometry.size;
    if (size.isEmpty) return child;
    final hinge = geometry.standing
        ? const Offset(14, 14)
        : Offset(10, size.height / 2);
    // Never further than 10 dp, the space between two neighbours.
    final angle = math.min(
      (geometry.standing ? 1.6 : 0.8) * math.pi / 180,
      math.atan(10 / size.longestSide),
    );
    return AnimatedRotation(
      turns: lost ? angle / (2 * math.pi) : 0,
      alignment: Alignment(
        hinge.dx / size.width * 2 - 1,
        hinge.dy / size.height * 2 - 1,
      ),
      duration: still ? Duration.zero : const Duration(milliseconds: 500),
      curve: const Cubic(.4, 1.6, .5, 1),
      child: child,
    );
  }
}
