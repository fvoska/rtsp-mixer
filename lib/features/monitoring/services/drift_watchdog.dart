import '../../../core/logging/app_logger.dart';

/// Keeps each player at the live edge of its stream.
///
/// Background: the demuxer packet cache of a *live* RTSP stream can only
/// grow. mpv reads packets as fast as the network delivers them (with
/// `cache=yes` the `demuxer-readahead-secs` limit is ignored — `cache-secs`,
/// default ~1000 s, wins — so only `demuxer-max-bytes` bounds it), and
/// playback consumes them at exactly 1x. Every stall (Doze, an audio-focus
/// duck, a WiFi hiccup, the NVR's start-up burst) therefore leaves a residue
/// of delay that nothing drains. Over an 8+ hour night those residues add up
/// to seconds or minutes of lag.
///
/// Three tiers, in order:
///
/// 1. **Catch-up** — when the cache holds more than `target + engageMargin`
///    seconds, ask the caller to play slightly faster (`onSetSpeed`, mpv
///    `speed` with its built-in `scaletempo2` pitch correction) until the
///    cache is back at `target`, then return to 1.0. Silent, gapless, and it
///    is what mpv's own manual suggests for live sources. Transitions only:
///    the callback is never invoked on every tick.
/// 2. **Skip** — when the backlog exceeds `target + hardLimitSeconds` for
///    [confirmWindow], playing it faster would leave the room minutes behind.
///    `onSkip` makes the caller throw the backlog away (mpv `drop-buffers`):
///    live again within half a second, on the connection there is.
///    This is what a stalled connection needs: TCP doubles its wait with every
///    packet that is lost again, so a weak WiFi goes quiet for 6, 13 or 27 s
///    and then delivers all of it at once. The connection is fine by then;
///    opening a new one costs 3 s of silence and gains nothing.
/// 3. **Resync** — the skip did not help: `onFire`, so the caller performs a
///    stop+open. Rate-limited by [cooldown].
///
/// Per CLAUDE.md ("no exception may kill a running audio stream"): every
/// callback is wrapped; the watchdog never throws.
class DriftWatchdog {
  DriftWatchdog({
    required this.onSetSpeed,
    required this.onSkip,
    required this.onFire,
    this.hardLimitSeconds = 5.0,
    this.confirmWindow = const Duration(seconds: 1),
    this.cooldown = const Duration(seconds: 30),
  });

  /// Called on catch-up transitions with the playback speed to apply:
  /// `catchUpSpeed` when engaging, `1.0` when the target is reached.
  final void Function(String cameraId, double speed) onSetSpeed;

  /// Called when a camera's backlog has exceeded the hard limit for
  /// [confirmWindow], with the seconds that have to go.
  final void Function(String cameraId, double seconds) onSkip;

  /// Called when it still does right after [onSkip], and the camera is not in
  /// cooldown. `detail` describes the observed
  /// cache depth and limit.
  final void Function(String cameraId, String detail) onFire;

  /// Seconds of backlog beyond the target past which catch-up is abandoned
  /// in favour of a skip.
  final double hardLimitSeconds;

  /// How long the backlog must stay over the hard limit before anything
  /// happens: all of a burst has arrived by then.
  final Duration confirmWindow;

  /// Minimum time between resyncs for the same camera. Prevents resync
  /// storms when a camera is genuinely struggling to keep up.
  final Duration cooldown;

  // Per-camera over-hard-limit accumulators in milliseconds.
  final Map<String, int> _overMs = {};
  // Milliseconds since the last skip, while that is still on trial. Shorter
  // than it takes for another backlog of that size to build up.
  final Map<String, int> _skippedMs = {};
  static const _trialMs = 4000;
  // Wall-clock of last resync per camera, for cooldown gating.
  final Map<String, DateTime> _lastFire = {};
  // Cameras currently playing at catch-up speed.
  final Set<String> _catchingUp = {};

  /// Whether [cameraId] is currently being played faster than realtime.
  bool isCatchingUp(String cameraId) => _catchingUp.contains(cameraId);

  /// Feed one observation of the demuxer's forward cache.
  ///
  /// [targetSeconds] is the backlog the mode wants to keep (near zero for
  /// realtime, the user's delay for buffered). Catch-up engages above
  /// `target + engageMarginSeconds` and disengages at or below `target`;
  /// the gap is the hysteresis that stops the speed from flapping.
  void recordCacheDuration({
    required String cameraId,
    required double cacheSeconds,
    required double targetSeconds,
    required int pollIntervalMs,
    double engageMarginSeconds = 0.5,
    double catchUpSpeed = 1.1,
  }) {
    if (!cacheSeconds.isFinite || cacheSeconds < 0) return;
    final over = cacheSeconds - targetSeconds;

    // Tier 1: gentle catch-up with hysteresis.
    if (!_catchingUp.contains(cameraId) && over > engageMarginSeconds) {
      _catchingUp.add(cameraId);
      appLog('DRIFT',
          '$cameraId: catch-up ${catchUpSpeed}x (cache=${cacheSeconds.toStringAsFixed(2)}s, '
          'target=${targetSeconds.toStringAsFixed(2)}s)');
      _setSpeed(cameraId, catchUpSpeed);
    } else if (_catchingUp.contains(cameraId) && over <= 0) {
      _catchingUp.remove(cameraId);
      appLog('DRIFT',
          '$cameraId: at live edge (cache=${cacheSeconds.toStringAsFixed(2)}s), speed 1.0x');
      _setSpeed(cameraId, 1.0);
    }

    final skipped = _skippedMs[cameraId];
    if (skipped != null) {
      final now = skipped + pollIntervalMs;
      if (now > _trialMs) {
        _skippedMs.remove(cameraId);
      } else {
        _skippedMs[cameraId] = now;
      }
    }

    // Tier 2: the backlog is beyond what catch-up can fix.
    if (over <= hardLimitSeconds) {
      _overMs[cameraId] = 0;
      return;
    }
    final next = (_overMs[cameraId] ?? 0) + pollIntervalMs;
    _overMs[cameraId] = next;
    if (next < confirmWindow.inMilliseconds) return;

    if (!_skippedMs.containsKey(cameraId)) {
      _skippedMs[cameraId] = 0;
      _overMs[cameraId] = 0;
      appLog('DRIFT',
          '$cameraId: skipping ${over.toStringAsFixed(1)}s to the live edge');
      try {
        onSkip(cameraId, over);
      } catch (e) {
        appLog('DRIFT', '$cameraId: onSkip callback threw: $e');
      }
      return;
    }

    // Tier 3: that did not help.
    final lastFire = _lastFire[cameraId];
    final now = DateTime.now();
    if (lastFire != null && now.difference(lastFire) < cooldown) {
      // In cooldown — keep accumulating but don't fire again yet.
      return;
    }

    _lastFire[cameraId] = now;
    _overMs[cameraId] = 0;
    final detail =
        'cache=${cacheSeconds.toStringAsFixed(2)}s > ${(targetSeconds + hardLimitSeconds).toStringAsFixed(2)}s';
    appLog('DRIFT', '$cameraId: fire -> resync ($detail)');
    try {
      onFire(cameraId, detail);
    } catch (e) {
      appLog('DRIFT', '$cameraId: onFire callback threw: $e');
    }
  }

  void _setSpeed(String cameraId, double speed) {
    try {
      onSetSpeed(cameraId, speed);
    } catch (e) {
      appLog('DRIFT', '$cameraId: onSetSpeed($speed) threw: $e');
    }
  }

  /// Forget a camera's accumulators and catch-up state. Called after a
  /// (re)open — the freshly tuned player is back at speed 1.0 — so the next
  /// event can fire cleanly. Does not reset the cooldown: that is a
  /// wall-clock gate against rapid resync retries.
  void reset(String cameraId) {
    _overMs[cameraId] = 0;
    _skippedMs.remove(cameraId);
    _catchingUp.remove(cameraId);
  }

  /// Clear all per-camera state. Call on stopMonitoring + onDispose.
  void resetAll() {
    _overMs.clear();
    _skippedMs.clear();
    _lastFire.clear();
    _catchingUp.clear();
  }
}
