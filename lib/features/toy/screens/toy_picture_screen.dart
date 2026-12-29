import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/toy_theme.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/models/video_view.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/video_views_provider.dart';
import '../../monitoring/widgets/camera_video.dart';
import '../../monitoring/widgets/picture_look.dart';
import '../../monitoring/widgets/zoom_surface.dart';
import '../helpers/phone_takeover.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';
import '../models/channel_mood.dart';
import '../models/channel_palette.dart';
import '../models/picture_layout.dart';
import '../providers/channel_dress_provider.dart';
import '../widgets/picture_keys.dart';
import '../widgets/room_sheets.dart';
import '../widgets/room_tag.dart';
import '../widgets/toy_channel.dart';
import '../widgets/toy_display.dart' show roomName;
import 'dress_up_screen.dart';

/// How long the keys over the picture stay after the last touch.
const _keysRest = Duration(seconds: 4);

const _waiting = 'Waiting for the picture…';

/// One camera's picture over the whole screen, beside its own fader. The tags
/// of the other rooms lead to theirs. For both looks; [look] draws the parts.
class ToyPictureScreen extends ConsumerStatefulWidget {
  const ToyPictureScreen({
    super.key,
    required this.cameraId,
    required this.picture,
    required this.onGoTo,
    this.look = const ToyPictureLook(),
  });

  /// The room it opens on.
  final String cameraId;
  final PictureLook look;

  /// Same function as `LiveDeskProps.picture`.
  final Widget? Function(String cameraId) picture;

  /// The screen goes to another room, whose picture may be off.
  final ValueChanged<String> onGoTo;

  static Route<void> route({
    required String cameraId,
    required Widget? Function(String cameraId) picture,
    required ValueChanged<String> onGoTo,
    PictureLook look = const ToyPictureLook(),
  }) =>
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ToyPictureScreen(
          cameraId: cameraId,
          picture: picture,
          onGoTo: onGoTo,
          look: look,
        ),
      );

  @override
  ConsumerState<ToyPictureScreen> createState() => _ToyPictureScreenState();
}

class _ToyPictureScreenState extends ConsumerState<ToyPictureScreen> {
  final _phone = PhoneTakeover();

  PictureLook get _look => widget.look;

  /// The room on screen. It changes in place: another route would turn the
  /// phone upright and back, and there would be more than one to close.
  late String _id = widget.cameraId;

  /// Runs while a second tap may still belong to the one that led here. The
  /// room just left has its tag where the finger is.
  Timer? _arriving;

  /// Kept so the screen has something to show while it closes itself.
  CameraAudioState? _camera;
  int _index = 0;

  /// Kept while the screen closes: a picture that was only on for this screen
  /// goes off as soon as that begins.
  Widget? _picture;
  bool _closing = false;

  /// Another screen is on top and has the phone as it was.
  bool _away = false;

  bool _awake = true;
  Timer? _rest;
  final Set<int> _fingers = {};

  late final _actions = RoomActions(
    onVolume: (v) => _onRoom((audio, index) => audio.setVolume(index, v)),
    onToggleMute: () => _onRoom((audio, index) => audio.toggleMute(index)),
    // "Back to all rooms" leaves; the desk is where pictures are switched.
    onToggleVideo: null,
    onDressUp: _dressUp,
    onQuality: null,
    onDetails: _details,
    onRemove: _remove,
  );

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final window = MediaQuery.sizeOf(context);
    if (!_closing && !_away) _phone.take(window);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _rest?.cancel();
    _arriving?.cancel();
    _phone.giveBack();
    super.dispose();
  }

  // --- closing ---------------------------------------------------------------

  void _close() {
    if (_closing || !mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive || route.isFirst) return;
    _onClosed();
    final navigator = Navigator.of(context);
    // Something may lie on top, such as this room's details. Only this screen
    // has lost its reason to be there.
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }

  void _onClosed() {
    _closing = true;
    _phone.giveBack();
  }

  // --- going to another room ---------------------------------------------------

  void _goTo(String id) {
    if (_closing || (_arriving?.isActive ?? false)) return;
    final cameras = ref.read(audioPlayerProvider).value?.cameras ?? const [];
    if (!cameras.any((c) => c.cameraId == id)) return;
    _arriving = Timer(kDoubleTapTimeout, () {});
    try {
      widget.onGoTo(id);
    } catch (e) {
      appLog('UI', 'No picture for the room to go to: $e');
    }
    setState(() => _id = id);
  }

  // --- the room's own actions --------------------------------------------------

  /// Looks the room up at the moment of the action: indexes shift when a room
  /// is added or removed.
  void _onRoom(void Function(AudioPlayerNotifier audio, int index) act) {
    try {
      final cameras = ref.read(audioPlayerProvider).value?.cameras ?? const [];
      final index = cameras.indexWhere((c) => c.cameraId == _id);
      if (index >= 0) act(ref.read(audioPlayerProvider.notifier), index);
    } catch (e) {
      appLog('UI', 'Picture screen action failed: $e');
    }
  }

  Future<void> _dressUp() async {
    _away = true;
    _phone.giveBack();
    await Navigator.of(context).push(
      DressUpScreen.route(cameraId: _id, index: _index),
    );
    _away = false;
    if (!mounted || _closing) return;
    _phone.take(MediaQuery.sizeOf(context));
    _wake();
  }

  void _details() {
    showRoomDetails(context, cameraId: _id, pictureOn: true);
  }

  /// The screen closes by itself once the room is out of the session.
  Future<void> _remove() async {
    final camera = _camera;
    if (camera == null) return;
    try {
      final sure = await confirmRemoveRoom(context, camera);
      if (!sure || !mounted || _closing) return;
      await ref
          .read(audioPlayerProvider.notifier)
          .removeCamera(camera.cameraId);
    } catch (e) {
      appLog('UI', 'Could not remove the room: $e');
    }
  }

  // --- waking and resting ------------------------------------------------------

  void _wake() {
    _rest?.cancel();
    if (_fingers.isEmpty) {
      _rest = Timer(_keysRest, () {
        if (mounted) setState(() => _awake = false);
      });
    }
    if (!_awake) setState(() => _awake = true);
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyUpEvent) _wake();
    return false;
  }

  Widget _wakesOnTouch(Widget child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          _fingers.add(e.pointer);
          _wake();
        },
        onPointerUp: (e) {
          _fingers.remove(e.pointer);
          _wake();
        },
        onPointerCancel: (e) {
          _fingers.remove(e.pointer);
          _wake();
        },
        onPointerHover: (_) => _wake(),
        onPointerSignal: (_) => _wake(),
        onPointerPanZoomUpdate: (_) => _wake(),
        child: child,
      );

  // --- what it looks like ------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final cameras = ref.watch(audioPlayerProvider).value?.cameras;
    final dresses = ref.watchDresses();
    final (threshold, saver) = ref.watch(settingsProvider
        .select((s) => (s.levelThreshold, s.batterySaverMode)));
    final view = ref.watch(videoViewsProvider
        .select((views) => views[_id] ?? VideoView.whole));
    if (!_closing) _picture = widget.picture(_id);

    if (cameras != null) {
      final index = cameras.indexWhere((c) => c.cameraId == _id);
      if (index >= 0) {
        _index = index;
        _camera = cameras[index];
      } else if (!_closing) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _close());
      }
    }

    ChannelDress dressOf(String id, int index) =>
        dresses[id] ?? ChannelDress.defaultFor(index);
    ChannelMood moodOf(CameraAudioState camera) =>
        ChannelMood.of(camera, threshold: threshold, batterySaver: saver);

    final camera = _camera;
    final others = <TaggedRoom>[
      for (final (i, c) in (cameras ?? const <CameraAudioState>[]).indexed)
        if (c.cameraId != _id)
          (
            id: c.cameraId,
            name: roomName(c),
            plastic: dressOf(c.cameraId, i).plastic,
            mood: moodOf(c),
            onTap: c.isPeer ? null : () => _goTo(c.cameraId),
          ),
    ];

    return PopScope<void>(
      onPopInvokedWithResult: (gone, _) {
        if (gone) _onClosed();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Focus(
          autofocus: true,
          child: Theme(
            data: _look.theme(context),
            child: Scaffold(
              backgroundColor: _look.surround(context),
              resizeToAvoidBottomInset: false,
              body: camera == null
                  ? const SizedBox.expand()
                  : _wakesOnTouch(
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: SafeArea(
                          minimum: const EdgeInsets.all(PictureLayout.gap),
                          child: LayoutBuilder(
                            builder: (context, box) => _desk(
                              context,
                              PictureLayout.of(box.biggest, others.length),
                              camera,
                              moodOf(camera),
                              dressOf(camera.cameraId, _index),
                              others,
                              view: view,
                              threshold: threshold,
                              saver: saver,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _desk(
    BuildContext context,
    PictureLayout layout,
    CameraAudioState camera,
    ChannelMood mood,
    ChannelDress dress,
    List<TaggedRoom> others, {
    required VideoView view,
    required double threshold,
    required bool saver,
  }) {
    final awake = _awake ||
        roomNeedsHelp(mood) ||
        others.any((r) => roomNeedsHelp(r.mood)) ||
        MediaQuery.accessibleNavigationOf(context);
    final frame = _look.frame(
      context,
      size: layout.frame,
      mood: mood,
      dress: dress,
      child: _screen(
        camera,
        mood,
        view: view,
        awake: awake,
        tags: layout.tagsUnder > 0 || others.isEmpty
            ? null
            : _look.tags(rooms: others, upwards: true),
      ),
    );
    final channel = SizedBox.fromSize(
      size: layout.channel,
      key: ValueKey('channel-$_id'),
      child: _look.channel(
        camera: camera,
        form: layout.upright ? ChannelForm.slim : ChannelForm.strip,
        dress: dress,
        actions: _actions,
        levelThreshold: threshold,
        batterySaver: saver,
      ),
    );
    const gap = SizedBox.square(dimension: PictureLayout.gap);
    final tagsUnder = [
      if (layout.tagsUnder > 0) ...[
        const SizedBox(height: PictureLayout.tagGap),
        SizedBox(
          width: layout.frame.width,
          height: layout.tagsUnder,
          child: _look.tags(rooms: others),
        ),
      ],
    ];
    return Center(
      child: layout.upright
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [frame, gap, channel, ...tagsUnder],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [frame, ...tagsUnder],
                ),
                gap,
                channel,
              ],
            ),
    );
  }

  Widget _screen(
    CameraAudioState camera,
    ChannelMood mood, {
    required VideoView view,
    required bool awake,
    required Widget? tags,
  }) {
    // A room that only sends no sound keeps its picture: with a dead
    // microphone it is the one way left to look after the room.
    final silent = mood.state == ChannelState.silent;
    final picture = mood.isLive || silent ? _picture : null;
    Widget words(String words) => Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 64),
            child: _look.note(words, mood: mood),
          ),
        );
    if (picture == null) {
      // A last frame would pass for a sleeping child.
      return ColoredBox(
        color: _look.darkScreen,
        child: Stack(
          fit: StackFit.expand,
          children: [
            words(mood.isGone ? mood.words : _waiting),
            _overPicture(tags: tags, awake: awake),
          ],
        ),
      );
    }
    return ZoomSurface(
      key: ValueKey('zoom-$_id'),
      view: view,
      onViewChanged: (view) {
        try {
          ref
              .read(videoViewsProvider.notifier)
              .setView(camera.cameraId, view);
        } catch (e) {
          appLog('VIDEO', 'Could not remember picture zoom: $e');
        }
      },
      // The channel is closer than on a card. A finger on it is not a pinch.
      reach: PictureLayout.gap + PictureLayout.border,
      builder: (context, zoom, surface) => Stack(
        fit: StackFit.expand,
        children: [
          // The player needs a moment to deliver its first frame.
          PictureOnItsWay(
            picture: picture,
            child: ColoredBox(
              color: _look.darkScreen,
              child: ExcludeSemantics(child: words(_waiting)),
            ),
          ),
          surface,
          _overPicture(
            tags: tags,
            awake: awake,
            zoom: zoom,
            note: silent
                ? _look.note(mood.words,
                    key: const ValueKey('picture-note'), mood: mood)
                : null,
          ),
        ],
      ),
      child: Semantics(
        container: true,
        image: true,
        label: 'Live picture of ${roomName(camera)}',
        child: picture,
      ),
    );
  }

  Widget _overPicture({
    required Widget? tags,
    required bool awake,
    ZoomHandle? zoom,
    Widget? note,
  }) =>
      Stack(
        fit: StackFit.expand,
        children: [
          if (tags != null)
            Positioned(
              left: PictureLayout.gap,
              top: 64,
              right: ZoomKeys.width + 2 * PictureLayout.gap,
              bottom: PictureLayout.tagGap,
              child: tags,
            ),
          if (note != null)
            Positioned(
              // Between the map and the key in the corners.
              left: 88,
              top: PictureLayout.gap,
              right: 64,
              height: 48,
              child: IgnorePointer(
                child: Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: note),
                ),
              ),
            ),
          FadingKeys(
            shown: awake,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  right: PictureLayout.gap,
                  top: PictureLayout.gap,
                  child: _look.backKey(
                      label: 'Back to all rooms', onTap: _close),
                ),
                if (zoom != null)
                  Positioned(
                    left: PictureLayout.gap,
                    right: PictureLayout.gap,
                    bottom: PictureLayout.gap,
                    child: Align(
                      alignment: Alignment.bottomRight,
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: ZoomKeys.width),
                        child: _look.zoomKeys(zoom),
                      ),
                    ),
                  ),
                // Last, so that it coming and going does not replace the keys
                // above while one of them is held down.
                if (zoom != null && zoom.heading.isZoomed)
                  Positioned(
                    left: PictureLayout.gap,
                    top: PictureLayout.gap,
                    child: IgnorePointer(child: _look.map(zoom, width: 72)),
                  ),
              ],
            ),
          ),
        ],
      );
}

/// The toy desk around a picture: a frame in the plastic of the channel.
class ToyPictureLook extends PictureLook {
  const ToyPictureLook();

  /// Darker than the desk's own ground, also by day: this is for looking at a
  /// night picture.
  @override
  Color surround(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Color.lerp(context.toy.ground, Colors.black, 0.55)!
          : const Color(0xFF06191B);

  /// The same colours as this picture's frame on the wall.
  static Color _frame(
      BuildContext context, ChannelMood mood, ToyPlastic plastic) {
    if (mood.isGone) return const Color(0xFF6A7273);
    if (roomIsLoud(mood)) return ToyColors.cream;
    final mode = ToyMode.of(context);
    final palette = ChannelPalette.of(plastic, mode);
    if (mood.muted) return palette.dark;
    // OLED plastic is nearly black; its light edge is what tells rooms apart.
    return mode == ToyMode.oled ? palette.light : palette.base;
  }

  @override
  Widget frame(
    BuildContext context, {
    required Size size,
    required ChannelMood mood,
    required ChannelDress dress,
    required Widget child,
  }) =>
      AnimatedContainer(
        key: const ValueKey('picture-frame'),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        width: size.width,
        height: size.height,
        padding: const EdgeInsets.all(PictureLayout.border),
        decoration: BoxDecoration(
          color: _frame(context, mood, dress.plastic),
          borderRadius: BorderRadius.circular(24),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(18), child: child),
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
      ToyChannel(
        camera: camera,
        form: form,
        dress: dress,
        actions: actions,
        levelThreshold: levelThreshold,
        batterySaver: batterySaver,
        pictureOn: true,
      );

  @override
  Widget tags({required List<TaggedRoom> rooms, bool upwards = false}) =>
      RoomTags(rooms: rooms, upwards: upwards);

  @override
  Color get darkScreen => const Color(0xFF23292A);

  @override
  Widget note(String words, {Key? key, required ChannelMood mood}) =>
      _Note(words, key: key, alarm: mood.isGone);

  @override
  Widget backKey({required String label, required VoidCallback onTap}) =>
      PictureKey(
        label: label,
        color: ToyColors.black,
        onTap: onTap,
        child: const Icon(Icons.close_fullscreen_rounded, size: 26),
      );

  @override
  Widget zoomKeys(ZoomHandle zoom) => ZoomKeys(zoom: zoom);

  @override
  Widget map(ZoomHandle zoom, {required double width}) => Builder(
        builder: (context) => PictureMap(
          view: zoom.shown,
          width: width,
          background: const Color(0xCC1A1210),
          color: context.toy.accent,
          stroke: 2.5,
        ),
      );
}

/// Words on the screen, yellow when something needs attention.
class _Note extends StatelessWidget {
  const _Note(this.words, {super.key, required this.alarm});

  final String words;
  final bool alarm;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 7, 14, 9),
        decoration: BoxDecoration(
          color: alarm ? ToyColors.yellow : ToyColors.black,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          words,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: ToyTheme.family,
            fontSize: 20,
            height: 1.15,
            fontWeight: FontWeight.w800,
            color: alarm ? ToyColors.black : ToyColors.cream,
          ),
        ),
      );
}
