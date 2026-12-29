import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/models/video_view.dart';
import '../../monitoring/widgets/camera_video.dart';
import '../../monitoring/widgets/cropped_picture.dart';
import '../models/channel_dress.dart';
import '../models/channel_mood.dart';
import '../models/channel_palette.dart';
import '../models/monitor_layout.dart';
import 'toy_display.dart' show roomName;

/// One screen of the picture wall: a small television in the plastic of its
/// channel. White frame means loud, dark frame and tape mean muted, grey with
/// static means the camera is gone. Fills the size it is given.
class PictureTile extends StatelessWidget {
  const PictureTile({
    super.key,
    required this.camera,
    required this.kind,
    required this.dress,
    required this.mood,
    required this.onOpen,
    required this.onHide,
    required this.onShow,
    required this.onView,
    this.picture,
    this.view = VideoView.whole,
    this.named = true,
    this.still = false,
    this.moreLabel,
    this.onMore,
  });

  final CameraAudioState camera;
  final TileKind kind;
  final ChannelDress dress;
  final ChannelMood mood;

  /// The live picture, or null while there is none.
  final Widget? picture;

  /// The remembered crop.
  final VideoView view;

  /// Shows the room's name; left out right above the room's own channel.
  final bool named;

  /// Keeps the static still, to save battery.
  final bool still;

  /// "Show both" or "Show all", on the only picture of several.
  final String? moreLabel;
  final VoidCallback? onMore;

  final VoidCallback onOpen;
  final VoidCallback onHide;
  final VoidCallback onShow;

  /// Gets the crop after every zoom and move.
  final ValueChanged<VideoView> onView;

  static const _grey = Color(0xFF6A7273);
  static const _dark = Color(0xFF23292A);

  bool get _isPicture => kind == TileKind.picture;

  /// The camera does not answer.
  bool get _isLost =>
      mood.state == ChannelState.reconnecting || mood.state == ChannelState.lost;

  /// No picture can come from it. Not the same as [ChannelMood.isGone]: a
  /// camera that only sends no sound still shows its room, so the tile keeps
  /// its colour while the channel turns grey.
  bool get _isBlind => _isLost || mood.state == ChannelState.connecting;

  /// What there is to see, if anything.
  Widget? get _live => _isPicture && !_isBlind ? picture : null;

  String get _openLabel => '${roomName(camera)}, full screen';

  @override
  Widget build(BuildContext context) {
    final mode = ToyMode.of(context);
    final palette = ChannelPalette.of(dress.plastic, mode);
    final oled = mode == ToyMode.oled;
    final Color frame;
    if (_isBlind) {
      frame = _grey;
    } else if (mood.isHushed) {
      frame = palette.dark;
    } else if (_isPicture && mood.sound == SoundWord.loud) {
      frame = ToyColors.cream;
    } else {
      // OLED plastic is nearly black; its light edge is what tells rooms apart.
      frame = oled ? palette.light : palette.base;
    }
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        if (!size.isFinite || size.shortestSide < 12) {
          return ColoredBox(color: frame);
        }
        final fit = _TileFit(size);
        return AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 300),
          decoration: BoxDecoration(
            color: frame,
            borderRadius: BorderRadius.circular(fit.radius),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.all(fit.border),
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular(fit.radius - fit.border),
                    child: _screen(palette, context.toy.accent),
                  ),
                ),
              ),
              ..._overlays(fit, frame),
            ],
          ),
        );
      }),
    );
  }

  Widget _screen(ChannelPalette palette, Color accent) {
    switch (kind) {
      case TileKind.soundOnly:
        return CustomPaint(
          painter: _HolesPainter(
            plate: _isBlind ? _grey : palette.base,
            hole: _isBlind ? _dark : palette.dark,
          ),
          size: Size.infinite,
        );
      case TileKind.offer:
        return const ColoredBox(color: ToyColors.black, child: SizedBox.expand());
      case TileKind.picture:
        if (_isLost) return TvStatic(still: still);
        return ColoredBox(
          color: _dark,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The player needs a moment to deliver its first frame.
              PictureOnItsWay(
                picture: _live,
                child: const Center(
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Connecting…',
                        style: TextStyle(
                          fontFamily: ToyTheme.family,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: ToyColors.cream,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_live case final picture?)
                CroppedPicture(
                  label: _openLabel,
                  view: view,
                  onViewChanged: onView,
                  onTap: onOpen,
                  focusColor: accent,
                  child: picture,
                ),
            ],
          ),
        );
    }
  }

  List<Widget> _overlays(_TileFit fit, Color frame) {
    final name = roomName(camera);
    final hideable = _isPicture && fit.isBig;
    final showName = named && (fit.hasTwoLines || _note == null);
    return [
      // A live picture answers to taps itself, beside its other gestures.
      if (kind != TileKind.soundOnly && _live == null)
        Positioned.fill(
          child: _Press(
            label: _isPicture ? _openLabel : 'Show picture of $name',
            radius: fit.radius,
            onPressed: _isPicture ? onOpen : onShow,
          ),
        ),
      if (showName)
        Positioned(
          left: fit.inset,
          top: fit.inset,
          child: IgnorePointer(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(
                    0, fit.size.width - 2 * fit.inset - (hideable ? 44 : 0)),
              ),
              child: Transform.rotate(
                angle: -1.3 * math.pi / 180,
                child: _Label(name, fit: fit),
              ),
            ),
          ),
        ),
      if (_note case final note?)
        Positioned(
          left: fit.inset,
          bottom: fit.inset,
          child: IgnorePointer(child: note(fit)),
        ),
      if (hideable)
        Positioned(
          right: 0,
          top: 0,
          child: _FrameKey(
            label: 'Hide picture of $name',
            frame: frame,
            border: fit.border,
            radius: fit.radius,
            above: true,
            onPressed: onHide,
            child: const SizedBox(
              width: 44,
              child: Icon(Icons.close_rounded, size: 26),
            ),
          ),
        ),
      if (kind == TileKind.offer)
        Positioned(
          left: fit.inset,
          right: fit.inset,
          bottom: fit.inset,
          height: fit.offerKeyHeight(named: named),
          // The whole tile answers; this only looks like the key.
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ToyColors.cream,
                  borderRadius: BorderRadius.circular(fit.isBig ? 14 : 11),
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        fit.size.width < 120 ? 'Show' : 'Show picture',
                        style: const TextStyle(
                          fontFamily: ToyTheme.family,
                          fontSize: 15,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: ToyColors.black,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (_isPicture && !_isLost && fit.isBig && moreLabel != null && onMore != null)
        Positioned(
          right: 0,
          bottom: 0,
          child: _FrameKey(
            label: moreLabel!,
            frame: frame,
            border: fit.border,
            radius: fit.radius,
            above: false,
            onPressed: onMore!,
            child: Padding(
              padding: const EdgeInsets.only(left: 16, right: 12),
              child: Text(moreLabel!, maxLines: 1),
            ),
          ),
        ),
    ];
  }

  /// The words at the bottom of the screen, if any.
  Widget Function(_TileFit fit)? get _note {
    Widget Function(_TileFit) label(String text, {bool alert = false}) =>
        (fit) => _Label(text, fit: fit, alert: alert, small: true);
    if (kind == TileKind.offer) return null;
    if (kind == TileKind.soundOnly) return label('Sound only');
    if (_isLost || mood.state == ChannelState.silent) {
      return label(mood.words, alert: true);
    }
    if (mood.isHushed) return (fit) => _Tape(fit: fit);
    return null;
  }
}

/// Measures of a tile that follow from its size.
class _TileFit {
  _TileFit(this.size);

  final Size size;

  bool get isBig => size.width > kBigTileWidth;

  /// Too low for two labels of ordinary size.
  bool get isLow => size.height < 84;
  bool get hasTwoLines => size.height >= 50;

  double get border => isBig ? 6 : 5;
  double get radius => isBig ? 24 : (isLow ? 13 : 16);
  double get inset => border + (isBig ? 9 : (isLow ? 2 : 6));
  double get text => isBig ? 16 : (isLow ? 11.5 : 14);

  double offerKeyHeight({required bool named}) {
    final label = named && hasTwoLines ? text * 1.9 + 4 : 0;
    return math.max(12, math.min(46, size.height - 2 * inset - label));
  }
}

/// A black label, or a yellow one for something that needs attention.
class _Label extends StatelessWidget {
  const _Label(this.text,
      {required this.fit, this.alert = false, this.small = false});

  final String text;
  final _TileFit fit;
  final bool alert;

  /// The size of the notes, also on a big tile.
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(
            maxWidth: math.max(0, fit.size.width - 2 * fit.inset)),
        padding: fit.isLow
            ? const EdgeInsets.fromLTRB(5, 1, 5, 2)
            : small || !fit.isBig
                ? const EdgeInsets.fromLTRB(8, 3, 8, 4)
                : const EdgeInsets.fromLTRB(9, 5, 9, 6),
        decoration: BoxDecoration(
          color: alert ? ToyColors.yellow : ToyColors.black,
          borderRadius: BorderRadius.circular(small ? 6 : 5),
        ),
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: ToyTheme.family,
            fontSize: small ? math.min(14, fit.text) : fit.text,
            height: 1.15,
            fontWeight: FontWeight.w800,
            color: alert ? ToyColors.black : ToyColors.cream,
          ),
        ),
      );
}

/// Masking tape across the corner: muted, and nothing else.
class _Tape extends StatelessWidget {
  const _Tape({required this.fit});

  final _TileFit fit;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: (fit.isLow ? -2 : -4) * math.pi / 180,
        child: CustomPaint(
          painter: const _TapePainter(),
          child: Padding(
            padding: fit.isLow
                ? const EdgeInsets.fromLTRB(8, 2, 8, 3)
                : const EdgeInsets.fromLTRB(14, 6, 14, 7),
            child: Text(
              'Muted',
              style: TextStyle(
                fontFamily: ToyTheme.family,
                fontSize: fit.isBig ? 18 : (fit.isLow ? 11.5 : 15),
                height: 1,
                fontWeight: FontWeight.w900,
                color: ToyColors.black,
              ),
            ),
          ),
        ),
      );
}

class _TapePainter extends CustomPainter {
  const _TapePainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Torn ends: every other step reaches a little less far.
    final path = Path()..moveTo(0, 0);
    for (var i = 0; i <= 5; i++) {
      path.lineTo(size.width * (i.isEven ? 1 : 0.98), size.height * i / 5);
    }
    for (var i = 5; i >= 0; i--) {
      path.lineTo(size.width * (i.isEven ? 0 : 0.02), size.height * i / 5);
    }
    canvas.drawPath(path..close(), Paint()..color = ToyColors.tape);
  }

  @override
  bool shouldRepaint(_TapePainter old) => false;
}

/// A key that is part of the frame: the plastic widens in one corner and
/// makes room for it, so there is no gap and no second shape next to it.
class _FrameKey extends StatelessWidget {
  const _FrameKey({
    required this.label,
    required this.frame,
    required this.border,
    required this.radius,
    required this.above,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final Color frame;
  final double border;
  final double radius;

  /// In the upper right corner, otherwise in the lower right one.
  final bool above;
  final VoidCallback onPressed;
  final Widget child;

  static const _depth = 42.0;

  @override
  Widget build(BuildContext context) {
    // Whatever the frame says at the moment, the key can be read on it.
    final ink = _contrast(frame, ToyColors.black) >=
            _contrast(frame, ToyColors.cream)
        ? ToyColors.black
        : ToyColors.cream;
    return TweenAnimationBuilder<Color?>(
      // Changes colour together with the frame.
      tween: ColorTween(end: frame),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      builder: (context, color, content) => CustomPaint(
        painter: _FrameKeyPainter(
            color: color ?? frame, radius: radius, above: above),
        child: content,
      ),
      child: SizedBox(
        height: border + _depth,
        child: Stack(
          children: [
            Padding(
              // A little towards the corner: there the frame adds to it.
              padding: EdgeInsets.only(
                  right: border / 2,
                  top: above ? border / 2 : 0,
                  bottom: above ? 0 : border / 2),
              child: Center(
                widthFactor: 1,
                child: ExcludeSemantics(
                  child: IconTheme.merge(
                    data: IconThemeData(color: ink),
                    child: DefaultTextStyle(
                      style: TextStyle(
                        fontFamily: ToyTheme.family,
                        fontSize: 15,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: _Press(label: label, radius: 18, onPressed: onPressed),
            ),
          ],
        ),
      ),
    );
  }

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }
}

class _FrameKeyPainter extends CustomPainter {
  const _FrameKeyPainter(
      {required this.color, required this.radius, required this.above});

  final Color color;

  /// Of the frame's outer corner, which this must not leave.
  final double radius;
  final bool above;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn for the upper corner. [fillet] is how it flows into the frame.
    if (!above) {
      canvas
        ..translate(0, size.height)
        ..scale(1, -1);
    }
    const inner = 18.0, fillet = 12.0, frame = 6.0;
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(-fillet, frame)
        ..quadraticBezierTo(0, frame, 0, frame + fillet)
        ..lineTo(0, h - inner)
        ..quadraticBezierTo(0, h, inner, h)
        ..lineTo(w - frame - fillet, h)
        ..quadraticBezierTo(w - frame, h, w - frame, h + fillet)
        ..lineTo(w - 1, h + fillet)
        ..lineTo(w - 1, radius)
        ..arcToPoint(Offset(w - radius, 1),
            radius: Radius.circular(radius - 1), clockwise: false)
        ..lineTo(-fillet, 1)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_FrameKeyPainter old) =>
      color != old.color || radius != old.radius || above != old.above;
}

/// An invisible button over a part of the tile.
class _Press extends StatelessWidget {
  const _Press(
      {required this.label, required this.radius, required this.onPressed});

  final String label;
  final double radius;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onPressed,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            focusColor: context.toy.accent.withValues(alpha: 0.35),
            onTap: onPressed,
          ),
        ),
      );
}

/// The perforated plate of a room that only has sound.
class _HolesPainter extends CustomPainter {
  const _HolesPainter({required this.plate, required this.hole});

  final Color plate;
  final Color hole;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = plate);
    if (size.shortestSide < 20) return;
    final scale = size.width > 250 ? 1.4 : 1.0;
    final dx = 14 * scale, dy = 13 * scale;
    final columns = ((size.width - 20) / dx).floor() + 1;
    final rows = ((size.height - 16) / dy).floor() + 1;
    final left = (size.width - (columns - 1) * dx) / 2;
    final top = (size.height - (rows - 1) * dy) / 2;
    final paint = Paint()..color = hole;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        canvas.drawCircle(
            Offset(left + x * dx, top + y * dy), 3 * scale, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HolesPainter old) =>
      old.plate != plate || old.hole != hole;
}

/// Static on a screen whose camera is gone. Jumps four times a second, and
/// not at all when [still], with reduced motion or while nobody can see it.
class TvStatic extends StatefulWidget {
  const TvStatic({super.key, this.still = false});

  final bool still;

  @override
  State<TvStatic> createState() => _TvStaticState();
}

class _TvStaticState extends State<TvStatic> with WidgetsBindingObserver {
  static const _step = Duration(milliseconds: 225);

  Timer? _timer;
  int _frame = 0;
  bool _awake = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(TvStatic old) {
    super.didUpdateWidget(old);
    _run();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _awake = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (mounted) _run();
  }

  void _run() {
    final moves = _awake &&
        !widget.still &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (!moves) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(_step, (_) {
      if (mounted) setState(() => _frame++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _StaticPainter(_frame),
          size: Size.infinite,
        ),
      );
}

class _StaticPainter extends CustomPainter {
  const _StaticPainter(this.frame);

  final int frame;

  static const _area = Size(366, 206);
  static const _jumps = [
    Offset.zero,
    Offset(-14, 9),
    Offset(9, -12),
    Offset(-6, -5),
  ];

  static final _bright = _flecks(3);
  static final _dim = _flecks(8);

  /// The same flecks every time, reaching past the edges by a jump.
  static Path _flecks(int seed) {
    final random = math.Random(seed);
    final path = Path();
    for (var i = 0; i < 130; i++) {
      path.addRect(Rect.fromLTWH(
        random.nextDouble() * (_area.width + 40) - 20,
        random.nextDouble() * (_area.height + 40) - 20,
        4 + random.nextDouble() * 16,
        4,
      ));
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = PictureTile._dark);
    if (size.isEmpty) return;
    final scale = math.max(
        size.width / _area.width, size.height / _area.height);
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    void layer(Path flecks, int frame, Color color) {
      final jump = _jumps[frame % _jumps.length];
      canvas.drawPath(flecks.shift(jump), Paint()..color = color);
    }

    layer(_bright, frame, const Color(0xFF555E5E));
    layer(_dim, frame + 2, const Color(0xFF3D4546));
  }

  @override
  bool shouldRepaint(_StaticPainter old) => old.frame != frame;
}
