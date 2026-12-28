import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/spacing.dart';
import '../models/video_view.dart';
import '../providers/video_views_provider.dart';

/// How far a double-tap zooms in.
const kDoubleTapZoom = 2.5;

/// How far beside the picture the second finger of a pinch may land. The
/// picture is only about 160 px tall on a phone; less than the row of buttons
/// under it, so a pinch never reaches the volume slider.
const _nearPicture = 32.0;

/// One tap on + or -.
const _zoomStep = 1.5;

/// One [_holdTick] of holding + or - down.
const _holdStep = 1.04;
const _holdTick = Duration(milliseconds: 40);

/// A camera's picture with its zoom remembered under [cameraId].
class CameraPicture extends ConsumerWidget {
  const CameraPicture({super.key, required this.cameraId, required this.child});

  final String cameraId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(
      videoViewsProvider.select((views) => views[cameraId] ?? VideoView.whole),
    );
    return ZoomablePicture(
      // A card can be handed another camera when the list changes.
      key: ValueKey('picture-$cameraId'),
      view: view,
      onViewChanged: (next) {
        try {
          ref.read(videoViewsProvider.notifier).setView(cameraId, next);
        } catch (e) {
          appLog('VIDEO', 'Could not remember picture zoom: $e');
        }
      },
      child: child,
    );
  }
}

/// A 16:9 picture that zooms and pans, made for a page that scrolls.
///
/// * Two fingers always zoom, even if the page had already started to scroll
///   under the first one, or the second one landed just beside the picture.
/// * One finger moves the picture while it is zoomed, and scrolls the page
///   when the picture is whole or already at that edge.
/// * Double-tap zooms to the spot, and back.
/// * The buttons sit under the picture, so nothing covers it.
class ZoomablePicture extends StatefulWidget {
  const ZoomablePicture({
    super.key,
    required this.view,
    required this.onViewChanged,
    required this.child,
  });

  final VideoView view;

  /// Called once per finished change, not for every frame of a gesture.
  final ValueChanged<VideoView> onViewChanged;
  final Widget child;

  @override
  State<ZoomablePicture> createState() => _ZoomablePictureState();
}

class _ZoomablePictureState extends State<ZoomablePicture>
    with SingleTickerProviderStateMixin {
  late VideoView _view = widget.view;

  /// Where a running animation is heading. Repeated taps on + add up from
  /// here instead of from the in-between frame they interrupt.
  VideoView? _target;
  VideoView _from = VideoView.whole;
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(_onGlide);

  Size _size = Size.zero;

  // Pinch, from raw touches: it must work even when the page won the gesture.
  // The first finger arrives through the picture; from then on every touch is
  // followed app-wide, because a scrolling page hides its content from new
  // touches (Scrollable ignores pointers while it moves).
  final GlobalKey _frameKey = GlobalKey();
  final Map<int, Offset> _touches = {};
  Offset _pinchFocal = Offset.zero;
  double _pinchSpan = 1;
  VideoView _pinchBase = VideoView.whole;
  ScrollHoldController? _pageHold;
  double? _pageHeldAt;
  bool get _pinching => _touches.length >= 2;

  // One finger, mouse or trackpad.
  VideoView? _dragBase;
  Offset _dragFocal = Offset.zero;

  Offset _doubleTapAt = Offset.zero;
  Timer? _holdTimer;

  @override
  void didUpdateWidget(ZoomablePicture old) {
    super.didUpdateWidget(old);
    // The remembered view can arrive after the first frame. Never pull the
    // picture out from under a finger.
    if (widget.view != old.view &&
        !_pinching &&
        _dragBase == null &&
        _holdTimer == null &&
        widget.view != (_target ?? _view)) {
      _glide.stop();
      _target = null;
      _view = widget.view;
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _releasePage();
    _stopFollowingTouches();
    _glide.dispose();
    super.dispose();
  }

  void _show(VideoView next) {
    if (next == _view) return;
    setState(() => _view = next);
  }

  void _stopGlide() {
    _glide.stop();
    _target = null;
  }

  void _onGlide() {
    final to = _target;
    if (to == null) return;
    final t = Curves.easeOut.transform(_glide.value);
    double mix(double a, double b) => a + (b - a) * t;
    setState(() {
      _view = _glide.isCompleted
          ? to
          : VideoView(
              scale: mix(_from.scale, to.scale),
              centerX: mix(_from.centerX, to.centerX),
              centerY: mix(_from.centerY, to.centerY),
            );
    });
    if (_glide.isCompleted) _target = null;
  }

  void _glideTo(VideoView next) {
    if (next == (_target ?? _view)) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _stopGlide();
      _show(next);
    } else {
      _from = _view;
      _target = next;
      _glide.forward(from: 0);
    }
    widget.onViewChanged(next);
  }

  double _fx(Offset p) => _size.width > 0 ? p.dx / _size.width : 0.5;
  double _fy(Offset p) => _size.height > 0 ? p.dy / _size.height : 0.5;

  VideoView _moved(VideoView base, double factor, Offset from, Offset to) =>
      base
          .zoomedTo(base.scale * factor, focalX: _fx(from), focalY: _fy(from))
          .pannedBy(_fx(to) - _fx(from), _fy(to) - _fy(from));

  // --- pinch ---------------------------------------------------------------

  (Offset, double) _focalAndSpan() {
    final points = _touches.values;
    final focal =
        points.reduce((a, b) => a + b) / points.length.toDouble();
    final span =
        points.fold(0.0, (sum, p) => sum + (p - focal).distance) /
            points.length;
    // Fingers that start almost on top of each other would zoom wildly.
    return (focal, math.max(span, 12));
  }

  void _restartPinch() {
    final (focal, span) = _focalAndSpan();
    _pinchFocal = focal;
    _pinchSpan = span;
    _pinchBase = _view;
  }

  void _onPictureTouched(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch || _touches.isNotEmpty) return;
    _touches[event.pointer] = event.localPosition;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onAnyTouch);
  }

  void _stopFollowingTouches() {
    if (_touches.isEmpty) return;
    _touches.clear();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onAnyTouch);
  }

  void _onAnyTouch(PointerEvent event) {
    final known = _touches.containsKey(event.pointer);
    if (event is PointerDownEvent) {
      if (!known && event.kind == PointerDeviceKind.touch) _onNextTouch(event);
    } else if (!known) {
      return;
    } else if (event is PointerMoveEvent) {
      _onTouchMove(event);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _onTouchGone(event.pointer);
    }
  }

  Offset? _toPicture(Offset global) {
    final box = _frameKey.currentContext?.findRenderObject();
    return box is RenderBox && box.attached ? box.globalToLocal(global) : null;
  }

  void _onNextTouch(PointerDownEvent event) {
    final at = _toPicture(event.position);
    if (at == null ||
        !(Offset.zero & _size).inflate(_nearPicture).contains(at)) {
      return;
    }
    _touches[event.pointer] = at;
    _stopGlide();
    _dragBase = null;
    _holdPage();
    _restartPinch();
  }

  void _onTouchMove(PointerMoveEvent event) {
    final at = _toPicture(event.position);
    if (at == null) return;
    _touches[event.pointer] = at;
    if (!_pinching) return;
    // A finger beside the picture can still set the page moving. Stop it.
    _holdPage();
    final (focal, span) = _focalAndSpan();
    _show(_moved(_pinchBase, span / _pinchSpan, _pinchFocal, focal));
  }

  void _onTouchGone(int pointer) {
    final wasPinching = _pinching;
    if (_touches.length == 1) {
      _stopFollowingTouches();
    } else {
      _touches.remove(pointer);
    }
    if (!wasPinching) return;
    if (_pinching) {
      _restartPinch();
      return;
    }
    _releasePage();
    widget.onViewChanged(_view);
  }

  /// Keeps the page still while two fingers are down. Holding is what a finger
  /// resting on a moving list does, and it drops the drag in progress. A new
  /// drag can still begin and move the page once before the next call; that
  /// step is taken back.
  void _holdPage() {
    try {
      final page = Scrollable.maybeOf(context)?.position;
      if (page == null || !page.hasPixels) return;
      final heldAt = _pageHeldAt ??= page.pixels;
      if (page.pixels != heldAt) page.jumpTo(heldAt);
      _pageHold ??= page.hold(() => _pageHold = null);
    } catch (e) {
      appLog('VIDEO', 'Could not hold the page while zooming: $e');
    }
  }

  void _releasePage() {
    _pageHold?.cancel();
    _pageHold = null;
    _pageHeldAt = null;
  }

  // --- one finger, mouse, trackpad -----------------------------------------

  void _onDragStart(ScaleStartDetails d) {
    if (_pinching) return;
    _stopGlide();
    _dragBase = _view;
    _dragFocal = d.localFocalPoint;
  }

  void _onDragUpdate(ScaleUpdateDetails d) {
    if (_pinching) return;
    final base = _dragBase;
    if (base == null) {
      // One finger left after a pinch: carry on from where that ended.
      _dragBase = _view;
      _dragFocal = d.localFocalPoint;
      return;
    }
    _show(_moved(base, d.scale, _dragFocal, d.localFocalPoint));
  }

  void _onDragEnd(ScaleEndDetails d) {
    if (_dragBase == null) return;
    _dragBase = null;
    widget.onViewChanged(_view);
  }

  void _onDoubleTap() {
    final now = _target ?? _view;
    _glideTo(
      now.isZoomed
          ? VideoView.whole
          : now.zoomedTo(
              kDoubleTapZoom,
              focalX: _fx(_doubleTapAt),
              focalY: _fy(_doubleTapAt),
            ),
    );
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final next = _view.zoomedTo(
      _view.scale *
          math.exp(-event.scrollDelta.dy / kDefaultMouseScrollToScaleFactor),
      focalX: _fx(event.localPosition),
      focalY: _fy(event.localPosition),
    );
    // Nothing left to zoom: let the page have the wheel.
    if (next == _view) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _stopGlide();
      _show(next);
      widget.onViewChanged(next);
    });
  }

  // --- buttons ---------------------------------------------------------------

  void _step(double factor) {
    final now = _target ?? _view;
    _glideTo(now.zoomedTo(now.scale * factor));
  }

  void _startHold(double factor) {
    _stopGlide();
    _holdTimer?.cancel();
    _holdTimer = Timer.periodic(_holdTick, (_) {
      if (!mounted) return;
      // From the whole picture one small step would snap straight back.
      final from = _view.isZoomed ? _view.scale : 1.03;
      _show(_view.zoomedTo(from * factor));
    });
  }

  void _endHold() {
    if (_holdTimer == null) return;
    _holdTimer?.cancel();
    _holdTimer = null;
    widget.onViewChanged(_view);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _target ?? _view;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          // Nested inside a 20px card, so this rounds less.
          borderRadius: BorderRadius.circular(Radii.inner),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: LayoutBuilder(
              builder: (context, constraints) {
                _size = constraints.biggest;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    _gestures(
                      Transform(
                        transform: _view.toMatrix(_size),
                        child: widget.child,
                      ),
                    ),
                    if (shown.isZoomed)
                      Positioned(
                        left: Spacing.sm,
                        top: Spacing.sm,
                        child: IgnorePointer(child: _WhereAmI(view: _view)),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        _controls(context, shown),
      ],
    );
  }

  Widget _gestures(Widget child) => Listener(
        key: _frameKey,
        onPointerDown: _onPictureTouched,
        onPointerSignal: _onSignal,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _PictureDragRecognizer:
                GestureRecognizerFactoryWithHandlers<_PictureDragRecognizer>(
              _PictureDragRecognizer.new,
              (r) => r
                ..canPan = ((moved) => _view.canPan(moved.dx, moved.dy))
                ..onStart = _onDragStart
                ..onUpdate = _onDragUpdate
                ..onEnd = _onDragEnd,
            ),
            DoubleTapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
              DoubleTapGestureRecognizer.new,
              (r) => r
                ..onDoubleTapDown = ((d) => _doubleTapAt = d.localPosition)
                ..onDoubleTap = _onDoubleTap,
            ),
          },
          child: child,
        ),
      );

  Widget _controls(BuildContext context, VideoView shown) {
    final theme = Theme.of(context);
    return SizedBox(
      height: Touch.target,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: shown.isZoomed
                  ? TextButton.icon(
                      onPressed: () => _glideTo(VideoView.whole),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                      ),
                      icon: const Icon(Icons.fit_screen, size: 20),
                      label: const Text('Show all', maxLines: 1),
                    )
                  : Text(
                      'Double-tap to zoom',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
          _HoldButton(
            icon: Icons.remove,
            label: 'Zoom out',
            onTap: shown.isZoomed ? () => _step(1 / _zoomStep) : null,
            onHoldStart: () => _startHold(1 / _holdStep),
            onHoldEnd: _endHold,
          ),
          SizedBox(
            width: 40,
            child: Text(
              '${_label(shown.scale)}×',
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              semanticsLabel: 'Zoom ${_label(shown.scale)} times',
            ),
          ),
          _HoldButton(
            icon: Icons.add,
            label: 'Zoom in',
            onTap: shown.scale < kMaxVideoZoom ? () => _step(_zoomStep) : null,
            onHoldStart: () => _startHold(_holdStep),
            onHoldEnd: _endHold,
          ),
        ],
      ),
    );
  }

  static String _label(double scale) {
    final text = scale.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }
}

/// Wins the drag early where the picture should have it, so the page around
/// it does not take the gesture first (its slop is 18, a scale's is 36).
class _PictureDragRecognizer extends ScaleGestureRecognizer {
  /// Whether moving this way would still move the picture.
  bool Function(Offset moved) canPan = (_) => false;

  static const _claimAfter = 8.0;
  final Map<int, Offset> _downAt = {};

  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    if (event is PointerDownEvent) {
      _downAt[event.pointer] = event.position;
      if (_downAt.length >= 2) resolve(GestureDisposition.accepted);
    } else if (event is PointerMoveEvent) {
      final from = _downAt[event.pointer];
      if (from != null) _claimIfPanning(event.position - from);
    } else if (event is PointerPanZoomUpdateEvent) {
      _claimIfPanning(event.pan);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _downAt.remove(event.pointer);
    }
  }

  void _claimIfPanning(Offset moved) {
    if (moved.distance > _claimAfter && canPan(moved)) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void rejectGesture(int pointer) {
    _downAt.remove(pointer);
    super.rejectGesture(pointer);
  }
}

/// A small map of the picture with the visible part marked. Says at a glance
/// that this is a close-up, which matters now that a zoom is remembered.
class _WhereAmI extends StatelessWidget {
  const _WhereAmI({required this.view});
  final VideoView view;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Part of the picture is shown',
        child: CustomPaint(
          key: const ValueKey('picture-map'),
          size: const Size(56, 31.5),
          painter: _WhereAmIPainter(view),
        ),
      );
}

class _WhereAmIPainter extends CustomPainter {
  const _WhereAmIPainter(this.view);
  final VideoView view;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Offset.zero & size;
    const corner = Radius.circular(4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, corner),
      Paint()..color = const Color(0x99000000),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(
            view.centerX * size.width,
            view.centerY * size.height,
          ),
          width: size.width / view.scale,
          height: size.height / view.scale,
        ).deflate(0.75),
        const Radius.circular(2),
      ),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_WhereAmIPainter old) => old.view != view;
}

/// An icon button that also repeats while held down.
class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        // Long-press belongs to holding; a mouse still gets the tooltip.
        triggerMode: TooltipTriggerMode.manual,
        child: GestureDetector(
          onLongPressStart: onTap == null ? null : (_) => onHoldStart(),
          onLongPressEnd: (_) => onHoldEnd(),
          onLongPressCancel: onHoldEnd,
          child: IconButton(
            onPressed: onTap,
            icon: Icon(icon),
            constraints: const BoxConstraints.tightFor(
              width: Touch.target,
              height: Touch.target,
            ),
          ),
        ),
      );
}
