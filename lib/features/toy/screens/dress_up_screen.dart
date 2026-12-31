import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/toy_theme.dart';
import '../../monitoring/helpers/audio_level_meter.dart'
    show kLevelPollInterval;
import '../../monitoring/models/player_state.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../../core/logging/app_logger.dart';
import '../helpers/dress_preview.dart';
import '../helpers/sticker_picture.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';
import '../models/channel_geometry.dart';
import '../models/channel_palette.dart';
import '../providers/channel_dress_provider.dart';
import '../widgets/dress_icons.dart';
import '../widgets/dress_option.dart';
import '../widgets/color_sheet.dart';
import '../widgets/emoji_sheet.dart';
import '../widgets/sticker_picture_view.dart';
import 'picture_editor_screen.dart';
import 'sticker_place_screen.dart';
import '../widgets/toy_channel.dart';
import '../widgets/toy_key.dart';

/// How long the preview stays muted after picking a muffler.
const _mufflerShown = Duration(seconds: 3);

const _keyHeight = 56.0;

/// The least a finger needs.
const _thumb = 48.0;

CameraAudioState? _roomOf(AsyncValue<MonitoringState> state, String id) {
  for (final camera in state.value?.cameras ?? const <CameraAudioState>[]) {
    if (camera.cameraId == id) return camera;
  }
  return null;
}

/// Choose how one camera's channel looks, with a live preview. Every tap
/// applies at once; closing the screen only closes it.
class DressUpScreen extends ConsumerStatefulWidget {
  const DressUpScreen({
    super.key,
    required this.cameraId,
    required this.index,
  });

  final String cameraId;

  /// The camera's place in the mix, for `ChannelDress.defaultFor`.
  final int index;

  static Route<void> route({required String cameraId, required int index}) =>
      MaterialPageRoute<void>(
        builder: (_) => DressUpScreen(cameraId: cameraId, index: index),
      );

  @override
  ConsumerState<DressUpScreen> createState() => _DressUpScreenState();
}

class _DressUpScreenState extends ConsumerState<DressUpScreen> {
  /// Last known name: the room may leave the session while this is open.
  String _name = '';

  /// The preview's own fader and mute; null follows the room.
  double? _volume;
  bool? _muted;

  /// The preview's own plug. Pulling it does nothing to the room.
  bool _plugged = true;

  /// Running while the preview is muted just to show the muffler.
  Timer? _mufflerTimer;
  ChannelDress? _lastSurprise;

  @override
  void dispose() {
    _mufflerTimer?.cancel();
    super.dispose();
  }

  ChannelDress _worn(Map<String, ChannelDress> dresses) =>
      dresses[widget.cameraId] ?? ChannelDress.defaultFor(widget.index);

  void _wear(ChannelDress dress) =>
      ref.read(channelDressProvider.notifier).setDress(widget.cameraId, dress);

  /// Plugs the preview in as well: without its colour nothing can be judged.
  void _pick(ChannelDress Function(ChannelDress) change) {
    _wear(change(_worn(ref.readDresses())));
    if (!_plugged) setState(() => _plugged = true);
  }

  /// Muted plastic is dimmed and the speaker stuffed: wake the preview so the
  /// part that was just picked can be seen.
  void _pickAwake(ChannelDress Function(ChannelDress) change) {
    _pick(change);
    _setMuted(false);
  }

  Future<void> _pickEmoji(String? worn) async {
    final emoji = await showEmojiSheet(context, worn: worn);
    if (emoji != null && mounted) {
      _pickAwake((d) => d.copyWith(emoji: emoji));
    }
  }

  Future<void> _pickColor(ToyPlastic worn) async {
    final plastic = await showColorSheet(context, worn: worn);
    if (plastic != null && mounted) {
      _pickAwake((d) => d.copyWith(plastic: plastic));
    }
  }

  /// A picture from this device through [editor], which gives back what the
  /// dress keeps.
  Future<void> _fromPicture(
    Route<String> Function(ui.Image picture) editor,
    void Function(String made) wear,
  ) async {
    void refuse() => ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That picture could not be opened.')));
    ui.Image? picture;
    try {
      final bytes = await ref.read(stickerSourceProvider)();
      if (bytes == null) return;
      picture = await openPicture(bytes);
      if (!mounted) return;
      if (picture == null) return refuse();
      final made = await Navigator.of(context).push(editor(picture));
      if (made != null && mounted) wear(made);
    } catch (e) {
      appLog('LOOK', 'Could not take a picture: $e');
      if (mounted) refuse();
    } finally {
      // Not while the page that shows it is still sliding away.
      final done = picture;
      if (done != null) Timer(const Duration(seconds: 2), done.dispose);
    }
  }

  Future<void> _pickPicture(ChannelDress worn) => _fromPicture(
        (picture) =>
            PictureEditorScreen.route(picture, worn, PictureUse.sticker),
        (made) => _pickAwake((d) => d.copyWith(picture: made)),
      );

  Future<void> _pickCover(ChannelDress worn) => _fromPicture(
        (picture) => 
            PictureEditorScreen.route(picture, worn, PictureUse.cover),
        (made) => _pickMuffled((d) => d.copyWith(cover: made)),
      );

  Future<void> _placeSticker(ChannelDress worn) async {
    final spot =
        await Navigator.of(context).push(StickerPlaceScreen.route(worn));
    if (spot != null && mounted) _pickAwake((d) => d.copyWith(spot: spot));
  }

  /// Mutes the preview for a moment, to show what is in the speaker then.
  void _pickMuffled(ChannelDress Function(ChannelDress) change) {
    _pick(change);
    _mufflerTimer?.cancel();
    setState(() {
      _mufflerTimer = Timer(_mufflerShown, () {
        if (mounted) setState(() => _mufflerTimer = null);
      });
    });
  }

  void _setMuted(bool muted) {
    _mufflerTimer?.cancel();
    setState(() {
      _mufflerTimer = null;
      _muted = muted;
    });
  }

  void _setVolume(double volume) {
    if (!volume.isFinite) return;
    setState(() => _volume = volume.clamp(0.0, 100.0).toDouble());
  }

  void _surprise() {
    final dresses = ref.readDresses();
    final rooms = ref.read(audioPlayerProvider).value?.cameras ?? const [];
    final next = surpriseDress(
      current: _worn(dresses),
      previous: _lastSurprise,
      taken: {
        for (final (i, room) in rooms.indexed)
          if (room.cameraId != widget.cameraId)
            (dresses[room.cameraId] ?? ChannelDress.defaultFor(i)).plastic,
      },
      random: ref.read(dressRandomProvider),
    );
    _lastSurprise = next;
    _pickAwake((_) => next);
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(audioPlayerProvider
        .select((s) => _roomOf(s, widget.cameraId)?.cameraName.trim()));
    if (name != null && name.isNotEmpty) _name = name;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _close,
          icon: const Icon(Icons.chevron_left_rounded, size: 36),
        ),
        title: Text(
          _name.isEmpty ? 'Dress up' : 'Dress up $_name',
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
            return box.maxWidth >= 560 && box.maxHeight < 480
                ? _lying(box.biggest, scale)
                : _standing(box.biggest, scale);
          },
        ),
      ),
    );
  }

  Widget _standing(Size size, double scale) {
    final wide = size.width >= 600;
    final pitch = size.width < 376 ? 50.0 : 52.0;
    final side = size.width < 376 ? 8.0 : 12.0;
    final gap = wide ? 36.0 : side;
    final previewWidth = wide
        ? 200.0
        : (size.width - side - gap - 4 * pitch - 6).clamp(40.0, 180.0);
    final contentWidth = previewWidth + gap + 4 * pitch;
    // The full height of the options, the note and the keys on the canvas.
    final roomForNote = size.height >= 680 * scale;
    return Column(
      children: [
        Expanded(
          child: Center(
            child: SizedBox(
              width: math.min(contentWidth, size.width),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: previewWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: _PreviewFrame(
                            above: 20,
                            builder: (channel, at, thumb) => _preview(
                              ChannelForm.strip,
                              channel,
                              at: at,
                              thumb: thumb,
                            ),
                          ),
                        ),
                        _SampleLine(plugged: _plugged),
                      ],
                    ),
                  ),
                  SizedBox(width: gap),
                  Expanded(
                    child: _options(
                      pitch: pitch,
                      columns: 1,
                      note: !roomForNote,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide ? contentWidth : size.width - 24,
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 16),
            child: Column(
              children: [
                if (roomForNote) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      // Breaks into two even lines on a wide screen too.
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: const _Note(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _keys(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// A phone on its side is too short for a standing channel with a speaker,
  /// so the preview lies down and the keys move under it.
  Widget _lying(Size size, double scale) {
    const pitch = 52.0, side = 12.0, gap = 20.0;
    const top = 8.0, bottom = 12.0, between = 12.0;
    final columns = size.width >= 780 ? 2 : 1;
    final optionsWidth = columns * 4 * pitch + (columns - 1) * gap;
    final previewWidth =
        math.min(366.0, size.width - 2 * side - gap - optionsWidth);
    final roomForNote = size.height >= 320 * scale;
    final previewHeight = math.min(
      kRowChannelHeight,
      size.height -
          top -
          _SampleLine.heightIn(context) -
          between -
          _keyHeight -
          bottom,
    );
    return Center(
      child: SizedBox(
        width: side + previewWidth + gap + optionsWidth + side,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: top, bottom: bottom),
              child: SizedBox(
                width: side + previewWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: math.max(0, previewHeight),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          // The cable comes out on the left.
                          width: side + previewWidth,
                          height: kRowChannelHeight,
                          child: _preview(
                            ChannelForm.row,
                            Size(previewWidth, kRowChannelHeight),
                            at: const Offset(side, 0),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: side),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SampleLine(plugged: _plugged),
                            if (roomForNote) ...[
                              const SizedBox(height: between),
                              const _Note(),
                            ],
                            const Spacer(),
                            _keys(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _options(
                pitch: pitch,
                columns: columns,
                note: !roomForNote,
                top: 4,
              ),
            ),
            const SizedBox(width: side),
          ],
        ),
      ),
    );
  }

  Widget _keys() {
    final toy = context.toy;
    Widget key(String word, VoidCallback onPressed, Color color, Color edge,
            Color ink) =>
        Expanded(
          child: SizedBox(
            height: _keyHeight,
            child: ToyKey(
              label: word,
              onPressed: onPressed,
              color: color,
              edge: edge,
              ink: ink,
              radius: 18,
              child: Text(word),
            ),
          ),
        );
    // Larger words would shrink to fit, each key to another size.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Row(
        children: [
          key('Surprise me', _surprise, toy.key, toy.keyEdge, toy.keyInk),
          const SizedBox(width: 10),
          key('Done', _close, toy.accent, toy.accentEdge, toy.onAccent),
        ],
      ),
    );
  }

  /// A channel of the size [channel] placed [at] a spot of the room this is
  /// given, which has to have some left where the cable comes out.
  Widget _preview(
    ChannelForm form,
    Size channel, {
    required Offset at,
    double thumb = _thumb,
  }) {
    final name = _name.isEmpty ? 'Preview' : _name;
    final reach =
        ChannelGeometry.of(form, channel, menuKey: false).plugReach.shift(at);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Preview',
      // The channel keeps moving; the options beside it do not.
      child: RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: at & channel,
              child: Consumer(
                builder: (context, ref, _) {
                  final (volume, muted) =
                      ref.watch(audioPlayerProvider.select((s) {
                    final room = _roomOf(s, widget.cameraId);
                    return (room?.volume ?? 70.0, room?.isMuted ?? false);
                  }));
                  final (saver, trigger) = ref.watch(settingsProvider
                      .select((s) => (s.batterySaverMode, s.levelThreshold)));
                  final dress = _worn(ref.watchDresses());
                  return _SampleClock(
                    running: _plugged && !saver,
                    builder: (context, sample) {
                      final shown = previewRoom(
                        id: widget.cameraId,
                        name: name,
                        sample: sample,
                        volume: _volume ?? volume,
                        muted: _mufflerTimer != null || (_muted ?? muted),
                        plugged: _plugged,
                      );
                      return ToyChannel(
                        camera: shown,
                        form: form,
                        dress: dress,
                        levelThreshold: trigger,
                        batterySaver: saver,
                        showMenu: false,
                        actions: RoomActions(
                          onVolume: _setVolume,
                          onToggleMute: () => _setMuted(!shown.isMuted),
                          onToggleVideo: null,
                          onDressUp: () {},
                          onQuality: null,
                          onDetails: () {},
                          onRemove: () {},
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Positioned.fromRect(
              key: const ValueKey('preview plug'),
              // Over the speaker where it has to grow: that is no key.
              rect: Rect.fromLTWH(reach.left, reach.top,
                  math.max(thumb, reach.width), math.max(thumb, reach.height)),
              child: _PlugButton(
                label: _plugged ? 'Unplug $name' : 'Plug in $name',
                onTap: () => setState(() => _plugged = !_plugged),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _options({
    required double pitch,
    required int columns,
    required bool note,
    double top = 20,
  }) =>
      SingleChildScrollView(
        padding: EdgeInsets.only(top: top, bottom: 12),
        child: Consumer(
          builder: (context, ref, _) {
            final dress = _worn(ref.watchDresses());
            final groups = _groups(dress, pitch);
            Widget column(List<Widget> children) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 13,
                  children: children,
                );
            final hint = note
                ? Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: (pitch - kDressTile) / 2,
                    ),
                    child: const _Note(),
                  )
                : null;
            if (columns == 1) return column([...groups, ?hint]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                column(groups.take(3).toList()),
                SizedBox(
                  width: pitch * 4,
                  child: column([...groups.skip(3), ?hint]),
                ),
              ],
            );
          },
        ),
      );

  List<Widget> _groups(ChannelDress dress, double pitch) {
    DressOptionGroup group<T extends Enum>(
      String title,
      List<T> values, {
      required T? worn,
      required String Function(T) label,
      required void Function(T) onPick,
      DressGlyph Function(T)? glyph,
      List<Widget> more = const [],
    }) =>
        DressOptionGroup(
          title: title,
          pitch: pitch,
          children: [
            for (final value in values)
              DressOption(
                label: label(value),
                selected: value == worn,
                pitch: pitch,
                glyph: glyph?.call(value),
                onTap: () => onPick(value),
              ),
            ...more,
          ],
        );

    return [
      DressOptionGroup(
        title: 'Plastic',
        pitch: pitch,
        children: [
          for (final plastic in ToyPlastic.values)
            DressOption(
              label: '${_capital(plastic.name)} plastic',
              selected: plastic == dress.plastic,
              pitch: pitch,
              color: plasticSwatch(plastic),
              onTap: () => _pickAwake((d) => d.copyWith(plastic: plastic)),
            ),
          DressOption(
            label: dress.plastic.color == null
                ? 'Your own colour'
                : 'Your own colour ${dress.plastic.name}',
            selected: dress.plastic.color != null,
            pitch: pitch,
            color: dress.plastic.color == null
                ? null
                : plasticSwatch(dress.plastic),
            onTap: () => _pickColor(dress.plastic),
            child: dress.plastic.color == null
                ? const ColorWheel(size: 30)
                : Icon(Icons.palette_outlined,
                    size: 22,
                    color:
                        ChannelPalette.of(dress.plastic, ToyMode.night).ink),
          ),
        ],
      ),
      group(
        'Speaker',
        ToySpeaker.values,
        worn: dress.speaker,
        label: (v) => '${v == ToySpeaker.sun ? 'Sun rays' : _word(v)} speaker',
        glyph: speakerGlyph,
        onPick: (v) => _pickAwake((d) => d.copyWith(speaker: v)),
      ),
      group(
        'Fader',
        ToyKnob.values,
        worn: dress.knob,
        label: (v) => '${v == ToyKnob.car ? 'Toy car' : _word(v)} fader',
        glyph: knobGlyph,
        onPick: (v) => _pickAwake((d) => d.copyWith(knob: v)),
      ),
      DressOptionGroup(
        title: 'Sticker',
        pitch: pitch,
        children: [
          DressOption(
            label: 'No sticker',
            selected: dress.emoji == null && dress.picture == null,
            pitch: pitch,
            glyph: noStickerGlyph,
            onTap: () => _pickAwake((d) => d.copyWith(noSticker: true)),
          ),
          DressOption(
            label: dress.emoji == null
                ? 'Emoji sticker'
                : 'Emoji sticker ${dress.emoji}',
            selected: dress.emoji != null,
            pitch: pitch,
            onTap: () => _pickEmoji(dress.emoji),
            child: dress.emoji == null
                ? const Icon(Icons.add_reaction_outlined,
                    size: 26, color: ToyColors.black)
                : EmojiView(dress.emoji!, size: 26),
          ),
          DressOption(
            label: 'Picture sticker',
            selected: dress.picture != null,
            pitch: pitch,
            onTap: () => _pickPicture(dress),
            child: dress.picture == null
                ? const Icon(Icons.add_photo_alternate_outlined,
                    size: 26, color: ToyColors.black)
                : StickerPictureView(dress.picture!, size: 36),
          ),
          if (dress.lastPicture case final last?)
            DressOption(
              label: 'Last picture sticker',
              selected: false,
              pitch: pitch,
              onTap: () => _pickAwake((d) => d.copyWith(picture: last)),
              child: StickerPictureView(last, size: 36),
            ),
          if (dress.emoji != null || dress.picture != null)
            DressOption(
              label: 'Move, size and turn the sticker',
              selected: false,
              pitch: pitch,
              color: context.toy.key,
              onTap: () => _placeSticker(dress),
              child: Icon(Icons.open_with_rounded,
                  size: 24, color: context.toy.keyInk),
            ),
        ],
      ),
      group(
        'When muted',
        ToyMuffler.values,
        worn: dress.cover == null ? dress.muffler : null,
        label: (v) => switch (v) {
          ToyMuffler.hat => 'Woolly hat when muted',
          ToyMuffler.duck => 'Rubber duck when muted',
          _ => '${_word(v)} when muted',
        },
        glyph: mufflerGlyph,
        onPick: (v) => _pickMuffled((d) => d.copyWith(muffler: v)),
        more: [
          DressOption(
            label: 'Your own picture when muted',
            selected: dress.cover != null,
            pitch: pitch,
            onTap: () => _pickCover(dress),
            child: dress.cover == null
                ? const Icon(Icons.add_photo_alternate_outlined,
                    size: 26, color: ToyColors.black)
                : StickerPictureView.cover(dress.cover!, size: 38),
          ),
        ],
      ),
    ];
  }

  static String _word(Enum value) => _capital(value.name);
  static String _capital(String word) =>
      word[0].toUpperCase() + word.substring(1);
}

/// Gives a standing channel at least the size at which it shows every part
/// that can be picked, and scales the whole down where that does not fit.
class _PreviewFrame extends StatelessWidget {
  const _PreviewFrame({required this.above, required this.builder});

  static const _least = Size(148, 440);
  static const _tallest = 556.0;

  /// Room left over the channel, for its cable.
  final double above;

  /// Gets the size of the channel, where it goes and what a finger needs, all
  /// before the whole is scaled down.
  final Widget Function(Size channel, Offset at, double thumb) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final height = math.min(box.maxHeight - above, _tallest);
          final scale = math.min(
            1.0,
            math.min(width / _least.width, height / _least.height),
          );
          if (scale <= 0) return const SizedBox.shrink();
          final channel = Size(
            math.min(width / scale, 200),
            math.min(height / scale, _tallest),
          );
          return SizedBox(
            width: width,
            height: above + channel.height * scale,
            child: FittedBox(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: channel.width,
                height: above / scale + channel.height,
                child: builder(
                    channel, Offset(0, above / scale), _thumb / scale),
              ),
            ),
          );
        },
      );
}

/// Counts the samples of the made-up sound, as often as a real room is
/// measured. Stands still while it is not [running], with reduced motion and
/// while nobody can see it: the screen may be left open for the night.
class _SampleClock extends StatefulWidget {
  const _SampleClock({required this.running, required this.builder});

  final bool running;
  final Widget Function(BuildContext context, int sample) builder;

  @override
  State<_SampleClock> createState() => _SampleClockState();
}

class _SampleClockState extends State<_SampleClock>
    with WidgetsBindingObserver {
  int _sample = kSampleStart;
  bool _visible = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(_SampleClock old) {
    super.didUpdateWidget(old);
    _follow();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused;
    if (mounted) _follow();
  }

  void _follow() {
    final run = widget.running &&
        _visible &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (run == (_timer != null)) return;
    _timer?.cancel();
    _timer = run
        ? Timer.periodic(kLevelPollInterval, (_) => setState(() => _sample++))
        : null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _sample);
}

/// Lies unseen over the plug and its cable.
class _PlugButton extends StatefulWidget {
  const _PlugButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_PlugButton> createState() => _PlugButtonState();
}

class _PlugButtonState extends State<_PlugButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        label: widget.label,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (on) => setState(() => _focused = on),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            key: const ValueKey('plug face'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: _focused
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: context.toy.ink, width: 3),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  )
                : null,
          ),
        ),
      );
}

/// Admits that the preview is not the room: neither the sound it shows nor the
/// plug that was pulled.
class _SampleLine extends StatelessWidget {
  const _SampleLine({required this.plugged});

  static const _size = 13.0, _height = 1.3, _gap = 4.0;

  final bool plugged;

  /// Grows as far as the words inside the channel do.
  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

  static double heightIn(BuildContext context) =>
      _gap + (_scaler(context).scale(_size) * _height).ceilToDouble();

  @override
  Widget build(BuildContext context) => Container(
        height: heightIn(context),
        padding: const EdgeInsets.only(top: _gap),
        alignment: Alignment.topCenter,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            plugged ? 'Sample sound' : 'Just a preview',
            maxLines: 1,
            textScaler: _scaler(context),
            style: TextStyle(
              fontSize: _size,
              height: _height,
              fontWeight: FontWeight.w700,
              color: context.toy.soft,
            ),
          ),
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note();

  @override
  Widget build(BuildContext context) => Text(
        'Grey isn’t a choice. A grey channel always means the room is lost.',
        style: TextStyle(
          fontSize: 14,
          height: 1.4,
          fontWeight: FontWeight.w700,
          color: context.toy.ink,
        ),
      );
}
