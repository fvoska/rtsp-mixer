import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../models/channel_mood.dart';

/// Where a swinging, dropped or squashed part is at one moment.
typedef ToyPose = ({
  double angle,
  double dx,
  double dy,
  double scaleX,
  double scaleY,
});

ToyPose _pose({
  double degrees = 0,
  double dx = 0,
  double dy = 0,
  double scaleX = 1,
  double scaleY = 1,
}) =>
    (
      angle: degrees * math.pi / 180,
      dx: dx,
      dy: dy,
      scaleX: scaleX,
      scaleY: scaleY,
    );

ToyPose _between(ToyPose a, ToyPose b, double t) => (
      angle: a.angle + (b.angle - a.angle) * t,
      dx: a.dx + (b.dx - a.dx) * t,
      dy: a.dy + (b.dy - a.dy) * t,
      scaleX: a.scaleX + (b.scaleX - a.scaleX) * t,
      scaleY: a.scaleY + (b.scaleY - a.scaleY) * t,
    );

/// Keyframes: poses at rising points between 0 and 1.
ToyPose _play(List<(double, ToyPose)> frames, double t, Curve curve) {
  for (var i = 1; i < frames.length; i++) {
    final (from, a) = frames[i - 1];
    final (to, b) = frames[i];
    if (t <= to) {
      final share = ((t - from) / (to - from)).clamp(0.0, 1.0);
      return _between(a, b, curve.transform(share));
    }
  }
  return frames.last.$2;
}

/// One clock for the idle motion of all channels. With a timer each, rooms that
/// appeared at different moments would each ask for frames of their own: six
/// rooms made 60 a second out of 10.
class _IdleClock {
  static final Map<ChannelMotion, Duration> _running = {};
  static Timer? _timer;
  static int _ticks = 0;

  static void run(ChannelMotion motion, Duration? every) {
    if (every == null) {
      _running.remove(motion);
    } else {
      _running[motion] = every;
    }
    if (_running.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(ChannelMotion.swinging, (_) {
      _ticks++;
      for (final MapEntry(key: motion, value: every)
          in _running.entries.toList()) {
        final share =
            every.inMilliseconds ~/ ChannelMotion.swinging.inMilliseconds;
        if (_ticks % share == 0) motion._tick(every);
      }
    });
  }
}

/// Everything on a channel that moves: short answers to a change of state, and
/// the idle swinging and breathing, which runs on a slow timer so a night of
/// it costs next to nothing.
///
/// Painters listen to it; nothing is rebuilt for a frame of motion.
class ChannelMotion extends ChangeNotifier {
  ChannelMotion(TickerProvider vsync)
      : _plug = AnimationController(
          vsync: vsync,
          duration: _plugTime + _rippleTime,
          value: 1,
        ),
        _hush = AnimationController(
          vsync: vsync,
          duration: _hushTime,
          value: 1,
        ),
        _pull = AnimationController(vsync: vsync, duration: _pullTime) {
    _plug.addListener(notifyListeners);
    _pull.addListener(notifyListeners);
    _hush.addListener(notifyListeners);
  }

  static const _plugTime = Duration(milliseconds: 350);
  static const _rippleTime = Duration(milliseconds: 900);
  static const _hushTime = Duration(milliseconds: 460);
  static const _pullTime = Duration(milliseconds: 260);

  /// Parts that swing or jump get 10 frames a second, the breathing light 5.
  static const swinging = Duration(milliseconds: 100);
  static const breathing = Duration(milliseconds: 200);

  final AnimationController _plug;
  final AnimationController _hush;
  final AnimationController _pull;
  Duration? _every;
  Duration _elapsed = Duration.zero;
  bool? _wasPlugged;
  bool _wasHushed = false;
  bool _ripples = false;

  static bool isPlugged(ChannelMood mood) => switch (mood.state) {
        ChannelState.live || ChannelState.silent => true,
        ChannelState.connecting ||
        ChannelState.reconnecting ||
        ChannelState.lost =>
          false,
      };

  /// Follows the room. [still] draws every change in its final state; [idle]
  /// allows motion without a cause; [speaker] says whether there is a speaker
  /// to breathe or dangle; [unplugged] pulls the plug for good. The first call
  /// never plays an entrance.
  void follow(
    ChannelMood mood, {
    required bool still,
    required bool idle,
    required bool speaker,
    bool unplugged = false,
  }) {
    final plugged = isPlugged(mood);
    if (!unplugged) {
      if (_pull.value != 0) _pull.value = 0;
    } else if (still) {
      if (_pull.value != 1) _pull.value = 1;
    } else if (_pull.value == 0 && !_pull.isAnimating) {
      _pull.forward();
    }
    if (still) {
      if (_plug.value != 1) _plug.value = 1;
      if (_hush.value != 1) _hush.value = 1;
    } else {
      if (_wasPlugged == false && plugged) {
        _ripples = mood.isLive;
        _plug.forward(from: 0);
      }
      if (_wasPlugged != null && mood.isHushed && !_wasHushed) {
        _hush.forward(from: 0);
      }
    }
    _wasPlugged = plugged;
    _wasHushed = mood.isHushed;

    final Duration? every;
    if (still || !idle) {
      every = null;
    } else if (!plugged ||
        mood.lowBattery != null ||
        (mood.state == ChannelState.silent && speaker)) {
      every = swinging;
    } else if (mood.isLive && speaker && !mood.muted && !mood.resting) {
      every = breathing;
    } else {
      every = null;
    }
    if (every == _every) return;
    _every = every;
    _IdleClock.run(this, every);
    _elapsed = Duration.zero;
  }

  void _tick(Duration passed) {
    _elapsed += passed;
    notifyListeners();
  }

  double _phase(int period) => (_elapsed.inMilliseconds % period) / period;

  /// The plug dropping into its socket, along the cable, or being pulled out.
  double get plugDrop =>
      _play(
        [(0, _pose(dy: -_out)), (0.7, _pose(dy: 4)), (1, _pose())],
        ((_plug.value * 1250) / 500).clamp(0.0, 1.0),
        const Cubic(.3, 1.4, .5, 1),
      ).dy -
      // It sticks a little before it gives.
      _out * Curves.easeInCubic.transform(_pull.value);

  static const _out = 34.0;

  /// The ring running outwards once sound is back, or null.
  ({double scale, double opacity})? get ripple {
    if (!_ripples || _plug.value >= 1) return null;
    final t = (_plug.value * 1250 - 350) / 900;
    if (t <= 0) return null;
    final eased = Curves.easeOut.transform(t.clamp(0.0, 1.0));
    return (scale: 0.2 + 0.95 * eased, opacity: 1 - eased);
  }

  /// The muffler being pushed into the speaker.
  ToyPose get muffler => _play(
        [
          (0, _pose(dy: -70, scaleX: 0.8, scaleY: 1.25)),
          (0.65, _pose(dy: 5, scaleX: 1.18, scaleY: 0.82)),
          (1, _pose()),
        ],
        (_hush.value * 460 / 420).clamp(0.0, 1.0),
        const Cubic(.3, 1.3, .5, 1),
      );

  /// Drives [tapePose] and [tapeOpacity].
  Animation<double> get hush => _hush;

  double get _tape => ((_hush.value * 460 - 120) / 340).clamp(0.0, 1.0);

  /// The tape being slapped on, a moment after the muffler.
  ToyPose get tapePose => _play(
        [
          (0, _pose(degrees: -16, scaleX: 1.7, scaleY: 1.7)),
          (0.7, _pose(scaleX: 0.96, scaleY: 0.96)),
          (1, _pose()),
        ],
        _tape,
        const Cubic(.3, 1.3, .5, 1),
      );
  double get tapeOpacity => _tape;

  /// The loose plug, feeling for its socket.
  ToyPose get loosePlug => _play(
        [
          (0, _pose(degrees: 34)),
          (0.3, _pose(degrees: 12, dx: 4, dy: -3)),
          (0.45, _pose(degrees: 20)),
          (0.6, _pose(degrees: 10, dx: 6, dy: -4)),
          (1, _pose(degrees: 34)),
        ],
        _phase(2600),
        Curves.easeInOut,
      );

  /// The speaker cone hanging on its spring.
  double get looseCone => _play(
        [
          (0, _pose(degrees: -4)),
          (0.5, _pose(degrees: 13)),
          (1, _pose(degrees: -4)),
        ],
        _phase(2200),
        Curves.easeInOut,
      ).angle;

  /// The battery trying to jump out.
  ToyPose get battery => _play(
        [
          (0, _pose()),
          (0.86, _pose()),
          (0.9, _pose(degrees: -9, dy: -4)),
          (0.95, _pose(degrees: 7, dy: -2)),
          (1, _pose()),
        ],
        _phase(2800),
        Curves.easeInOut,
      );

  /// Opacity of the light in the middle of a live speaker.
  double get breath {
    final t = _phase(3200);
    final share = Curves.easeInOut.transform(t < 0.5 ? t * 2 : 2 - t * 2);
    return 1 - 0.65 * share;
  }

  @override
  void dispose() {
    _IdleClock.run(this, null);
    _plug.dispose();
    _hush.dispose();
    _pull.dispose();
    super.dispose();
  }
}
