import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/foreground_service.dart';
import '../../../core/services/local_notifications.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_ordering.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../peer/helpers/peer_urls.dart';
import '../../peer/services/peer_address_resolver.dart';
import '../../peer/services/peer_level_poller.dart';
import '../helpers/audio_level_meter.dart';
import '../services/pcm_fifo.dart';
import '../services/pcm_level_tap.dart';
import '../helpers/picture_quality.dart';
import '../helpers/rtsp_url.dart';
import '../helpers/session_status.dart';
import '../helpers/stream_candidates.dart';
import '../helpers/stream_liveness.dart';
import '../models/health_event.dart';
import '../models/player_state.dart';
import '../services/alert_policy.dart';
import '../services/audio_handler.dart';
import '../services/auto_quality.dart';
import '../services/connectivity_listener.dart';
import '../services/drift_watchdog.dart';
import '../services/picture_stream.dart';
import '../services/reconnect_supervisor.dart';
import '../services/session_pulse.dart';
import '../services/stall_breaker.dart';
import '../services/volume_alert.dart';
import '../services/wifi_watch.dart';
import '../services/zombie_watchdog.dart';
import 'health_events_provider.dart';
import 'media_volume_provider.dart';
import 'session_history_provider.dart';

final audioPlayerProvider =
    AsyncNotifierProvider<AudioPlayerNotifier, MonitoringState>(
        AudioPlayerNotifier.new);

class AudioPlayerNotifier extends AsyncNotifier<MonitoringState> {
  final Map<String, Player> _players = {};
  final Map<String, PictureStream> _pictures = {};

  /// What Auto has found out this session about the pictures shown so far.
  final Map<String, AutoQuality> _autoQualities = {};

  /// When sound was last lost in any room. Pictures switched on this soon after
  /// begin small.
  DateTime? _soundLostAt;
  static const _soundLostLately = Duration(minutes: 2);

  /// Cameras that could not be opened for their sound alone, which some do not
  /// support or do not have: these are asked for everything.
  final Set<String> _wantsAllMedia = {};

  /// Cameras for which it has worked. A failure later is the network's.
  final Set<String> _soundOnlyWorked = {};
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _levelPollTimer;
  final Map<String, double> _lastAudioPts = {};

  /// Per-camera loudness trackers. Lifecycle mirrors [_lastAudioPts]
  /// exactly: created lazily on the first poll of a live stream, dropped on
  /// stop / dispose / camera removal / successful reconnect so a new stream
  /// always calibrates from scratch.
  final Map<String, AudioLevelTracker> _levelTrackers = {};

  /// Which signal each camera's tracker is currently fed from. A change of
  /// source swaps in a fresh tracker with that source's span preset.
  final Map<String, LevelSource> _levelSources = {};

  /// Per-camera PCM taps (see [PcmLevelTap]) — the real loudness meter —
  /// and the time of each camera's last tap start, for the retry cooldown.
  /// Same lifecycle as [_lastAudioPts]. A tap that fails, stalls, or never
  /// delivers is dropped and recreated after [_tapRetryCooldown]; while no
  /// tap is delivering, the level falls back to the bitrate proxy.
  final Map<String, PcmLevelTap> _levelTaps = {};
  final Map<String, DateTime> _lastTapAttempt = {};

  /// Cameras whose last tap never delivered with the fast stream probe and
  /// without the video. Their
  /// next tap probes the stream in full: slower to start, but it copes with a
  /// source that does not describe its audio up front.
  final Set<String> _tapNeedsFullProbe = {};

  /// When each tapped camera stopped being live, for [_tapNotLiveGrace].
  final Map<String, DateTime> _tapNotLiveSince = {};

  /// Minimum gap between tap start attempts per camera, so a console that
  /// refuses the extra session is not hammered all night. Only failures count:
  /// dropping a tap that worked (camera removed, stream down) clears it, or
  /// the meter would stay blind for up to this long after a mere blip.
  static const _tapRetryCooldown = Duration(seconds: 20);

  /// How long a tap outlives its camera's `playing` state. A buffering blip
  /// or a video toggle leaves `playing` for a moment; restarting the tap for
  /// that would cost seconds of blank waveform. The pipe is drained meanwhile.
  static const _tapNotLiveGrace = Duration(seconds: 5);

  /// A tap that has produced no PCM this long after start is given up on.
  static const _tapOpenDeadline = Duration(seconds: 25);

  /// A tap that delivered PCM but has gone quiet this long is restarted.
  static const _tapStaleAfter = Duration(seconds: 10);

  /// PCM younger than this counts as the live level source; older and the
  /// tick falls back to bitrate rather than freezing the meter.
  static const _tapFreshWithin = Duration(seconds: 2);

  /// Poll tick counter; the slow metadata reads run every
  /// [_metadataEveryNthTick] ticks.
  int _pollTick = 0;

  /// Re-entrancy guard for [_pollAudioLevels]: the body awaits property
  /// reads, and the periodic timer does not wait for the previous tick. If
  /// a tick ever overruns the 250 ms cadence (mpv busy, device throttled),
  /// the next one is skipped rather than racing it for the state — two
  /// overlapping ticks would each append a sample to the same history and
  /// the last writer would drop the other's.
  bool _polling = false;
  String _lastNotificationText = '';
  String _lastNotificationTitle = '';
  bool _lastNotificationPaused = false;

  /// Level side-channel for paired phone cameras. The PCM tap is the
  /// primary meter for them as for every camera; when it is not delivering
  /// (unsupported platform, tap failed) the bitrate proxy is blind on their
  /// constant-bitrate PCM stream, so the phone's own dBFS reading, polled
  /// from its status endpoint, is the fallback. See [PeerLevelPoller].
  late final PeerLevelPoller _peerLevels =
      PeerLevelPoller(onTold: _onPhoneTold);

  /// Serializes lifecycle operations (start / stop / settings-driven restart)
  /// so they can never interleave. Concurrent invocations chain on this
  /// future and run one after the other; without it, a user-clicked Stop
  /// could race against an in-flight settings-driven `_restartIfMonitoring`
  /// and end up with orphaned players still emitting audio after the banner
  /// has been torn down.
  Future<void>? _lifecycleOp;

  /// How often `stopMonitoringAndCleanup` was called. A start or a
  /// settings-driven restart remembers the count it began with and bails out
  /// once it moved, instead of resurrecting streams after the user asked for
  /// a full stop.
  int _stops = 0;

  /// Rooms a start has opened or is opening while it is not through yet. A
  /// stop releases them at once: it must not wait for the timeouts of a dead
  /// camera while the others already play.
  final Set<String> _startingCameras = {};
  int _startedAtStop = 0;

  /// The settings the running players were opened with. Anything else, like
  /// the stored settings arriving after the defaults, is no reason to restart.
  Object? _openedWith;

  static Object _streamKey(AppSettings s) => (
        s.useRtsp,
        s.audioBufferSeconds,
        s.streamMode,
        s.streamMode == StreamMode.buffered ? s.bufferedDelaySeconds : null,
      );

  /// Coalesces rapid settings changes (e.g. dragging the buffer slider,
  /// which fires per snap with `divisions: 9`) into one restart at the
  /// final value rather than N back-to-back restart cycles.
  Timer? _settingsRestartDebounce;

  late final ReconnectSupervisor _reconnectSupervisor = ReconnectSupervisor(
    onAttempt: _performReconnectOpen,
    onStatusChange: _applyReconnectStatus,
    onEvent: _recordReconnectEvent,
  );

  // RELY-03: zombie-stream watchdog. D-07 silent fire via supervisor.
  late final ZombieWatchdog _zombieWatchdog = ZombieWatchdog(
    onFire: (cameraId, detail) {
      appLog('ZOMBIE',
          '$cameraId: fire -> requestReconnect (detail=$detail)');
      try {
        ref.read(healthEventsProvider.notifier).record(HealthEvent(
              timestamp: DateTime.now(),
              type: HealthEventType.zombieDetected,
              cameraId: cameraId,
              cameraName: _findCameraName(cameraId),
              detail: detail,
            ));
      } catch (e) {
        appLog('ZOMBIE', '$cameraId: failed to record zombie event: $e');
      }
      _reconnectSupervisor.requestReconnect(cameraId, cause: 'zombie');
    },
  );

  /// Live-edge guard. Tier 1 nudges `speed` (mpv's built-in scaletempo2
  /// keeps the pitch) until the demuxer backlog is back at the mode's
  /// target; tier 2 throws away a backlog too large to trim; only when that
  /// does not help, tier 3 stop+opens, via the supervisor's 'drift' cause.
  late final DriftWatchdog _driftWatchdog = DriftWatchdog(
    onSetSpeed: _setPlaybackSpeed,
    onSkip: _skipToLive,
    onFire: (cameraId, detail) {
      try {
        ref.read(healthEventsProvider.notifier).record(HealthEvent(
              timestamp: DateTime.now(),
              type: HealthEventType.driftResync,
              cameraId: cameraId,
              cameraName: _findCameraName(cameraId),
              detail: detail,
            ));
      } catch (e) {
        appLog('DRIFT', '$cameraId: failed to record driftResync event: $e');
      }
      _reconnectSupervisor.requestReconnect(cameraId, cause: 'drift');
    },
  );

  /// Realtime mode keeps this much demuxer backlog as its jitter cushion and
  /// starts trimming once it has grown by [_realtimeEngageMargin]. Total
  /// latency ≈ this + `audio-buffer` + network.
  static const _realtimeTargetSeconds = 0.2;
  static const _realtimeEngageMargin = 0.4;
  static const _realtimeCatchUpSpeed = 1.1;

  /// Buffered mode trims back to the user's delay once the backlog has
  /// grown by this much beyond it. A gentler rate: the user chose smoothness.
  static const _bufferedEngageMargin = 0.5;
  static const _bufferedCatchUpSpeed = 1.05;

  /// Tier-1 callback: apply a playback speed to one player. `speed` is a
  /// core mpv property (no lavfi involved); with `audio-pitch-correction`
  /// on, mpv inserts its own scaletempo2 so a 1.1x catch-up is inaudible.
  /// Fire-and-forget and fully guarded: a failure here costs a nudge, never
  /// the stream — the watchdog will retry on the next transition and the
  /// hard-limit resync still backstops a backlog that never drains.
  void _setPlaybackSpeed(String cameraId, double speed) {
    final player = _players[cameraId];
    if (player == null) return;
    // ignore: unawaited_futures
    () async {
      try {
        final np = player.platform as NativePlayer;
        await np.setProperty('speed', speed.toStringAsFixed(3));
      } catch (e) {
        appLog('DRIFT', '$cameraId: speed=$speed failed (non-fatal): $e');
      }
    }();
  }

  /// While a room stands still: see [StallBreaker].
  late final StallBreaker _stallBreaker = StallBreaker(
    onBack: (cameraId, quiet) {
      recordMissed(cameraId, quiet.inMilliseconds / 1000);
      appLog('STALL', _wifi.words);
      _reconnectSupervisor.requestReconnect(cameraId,
          cause: 'stalled', immediate: true);
      unawaited(_pictures[cameraId]?.open());
    },
  );

  /// [seconds] of the sound of a room were never heard.
  @visibleForTesting
  void recordMissed(String cameraId, double seconds) {
    // Pictures of any room may be what took the place of this sound.
    final now = _soundLostAt = DateTime.now();
    for (final auto in _autoQualities.values) {
      auto.soundLost(now);
    }
    try {
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: HealthEventType.driftResync,
            cameraId: cameraId,
            cameraName: _findCameraName(cameraId),
            detail: missedDetail(seconds),
          ));
    } catch (e) {
      appLog('DRIFT', '$cameraId: gap not recorded (continuing): $e');
    }
  }

  /// Tier-2 callback: throw away [seconds] of sound that came too late.
  /// `drop-buffers` is an mpv core command made for streams that cannot seek;
  /// the connection stays. When it fails the watchdog sees the backlog still
  /// there a second later and falls back to a reconnect.
  void _skipToLive(String cameraId, double seconds) {
    final player = _players[cameraId];
    if (player == null) return;
    unawaited(() async {
      try {
        await (player.platform as NativePlayer).command(['drop-buffers']);
      } catch (e) {
        appLog('DRIFT', '$cameraId: drop-buffers failed (non-fatal): $e');
      }
    }());
    try {
      // The meters have connections of their own. All of them quiet: the WiFi
      // of this phone. Only that of this room: its camera.
      final gaps = [
        for (final e in _meterGaps.entries)
          '${_findCameraName(e.key) ?? e.key} '
              '${(e.value.inMilliseconds / 1000).toStringAsFixed(1)}s',
      ];
      _meterGaps.clear();
      appLog('DRIFT', 'Longest gap of the meters since the last skip: '
          '${gaps.isEmpty ? 'unknown' : gaps.join(', ')}');
    } catch (e) {
      appLog('DRIFT', '$cameraId: gaps not logged (continuing): $e');
    }
    recordMissed(cameraId, seconds);
  }

  /// How long the meter of a room went without sound at most, since the last
  /// skip of any room.
  final Map<String, Duration> _meterGaps = {};

  void _noteMeterGap(String cameraId, PcmLevelTap tap) {
    if (!tap.hasDelivered) return;
    final gap = tap.sinceData;
    if (gap > (_meterGaps[cameraId] ?? Duration.zero)) {
      _meterGaps[cameraId] = gap;
    }
  }

  // RELY-01 D-04: 5-min one-shot per-camera alert policy.
  late final AlertPolicy _alertPolicy = AlertPolicy(
    onFire: (cameraId) {
      final cameraName = _findCameraName(cameraId) ?? cameraId;
      LocalNotificationsManager.fireAlert(
        cameraId: cameraId,
        cameraName: cameraName,
      );
      try {
        ref.read(healthEventsProvider.notifier).record(HealthEvent(
              timestamp: DateTime.now(),
              type: HealthEventType.alertFired,
              cameraId: cameraId,
              cameraName: cameraName,
            ));
      } catch (e) {
        appLog('NOTIF', 'Failed to record alertFired event: $e');
      }
    },
  );

  /// The phone was turned down while nobody looks at the app.
  late final VolumeAlert _volumeAlert = VolumeAlert(
    isOnScreen: () =>
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    onFire: LocalNotificationsManager.fireLowVolume,
    onOver: LocalNotificationsManager.cancelLowVolume,
  );

  // RELY-01 D-03 trigger c: WiFi reconnect listener.
  late final ConnectivityListener _connectivityListener = ConnectivityListener(
    onDropped: _onWifiDropped,
    onReconnected: _onWifiReconnected,
    onMobileOnly: _onMobileOnly,
  );

  @override
  Future<MonitoringState> build() async {
    ref.onDispose(() {
      _settingsRestartDebounce?.cancel();
      _settingsRestartDebounce = null;
      try { _reconnectSupervisor.cancelAll(); } catch (_) {}
      try { _zombieWatchdog.resetAll(); } catch (_) {}
      try { _driftWatchdog.resetAll(); } catch (_) {}
      try { _alertPolicy.cancelAll(); } catch (_) {}
      try { _volumeAlert.update(null); } catch (_) {}
      try { _connectivityListener.cancel(); } catch (_) {}
      try { _peerLevels.stopAll(); } catch (_) {}
      _levelPollTimer?.cancel();
      for (final sub in _subscriptions) {
        sub.cancel();
      }
      _subscriptions.clear();
      _disposeAllPictures();
      try { _stallBreaker.resetAll(); } catch (_) {}
      for (final p in _players.values) {
        p.dispose();
      }
      _players.clear();
      _lastAudioPts.clear();
      _levelTrackers.clear();
      _levelSources.clear();
      _disposeAllTaps('provider disposed');
    });

    // Auto-restart streams when RTSP, stream mode or buffer settings change
    // (they are all applied as mpv properties before open()).
    // Debounced so a slider drag doesn't enqueue one restart per snap.
    ref.listen(lowVolumeProvider, (_, _) => _refreshNotification());
    ref.listen(settingsProvider, (prev, next) {
      if (prev == null) return;
      if (_streamKey(prev) != _streamKey(next)) {
        _settingsRestartDebounce?.cancel();
        _settingsRestartDebounce = Timer(
          const Duration(milliseconds: 400),
          () {
            _settingsRestartDebounce = null;
            // ignore: unawaited_futures
            _restartIfMonitoring();
          },
        );
      }
    });

    return const MonitoringState();
  }

  /// Chain [op] onto the lifecycle operation queue so start/stop/restart
  /// never overlap. See [_lifecycleOp].
  Future<void> _runLifecycle(Future<void> Function() op) async {
    final previous = _lifecycleOp;
    final completer = Completer<void>();
    _lifecycleOp = completer.future;
    try {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // Don't let a previous op's failure block subsequent ops.
        }
      }
      await op();
    } finally {
      completer.complete();
      if (identical(_lifecycleOp, completer.future)) {
        _lifecycleOp = null;
      }
    }
  }

  Future<void> _restartIfMonitoring() async {
    final stops = _stops;
    return _runLifecycle(() async {
      if (stops != _stops) return;
      if (_players.isEmpty) return;
      if (_openedWith == _streamKey(ref.read(settingsProvider))) return;
      appLog('AUDIO', 'Stream settings changed — restarting streams');
      await stopMonitoring();
      if (stops != _stops) {
        appLog('AUDIO', 'Restart aborted — user requested stop during restart');
        return;
      }
      await _startMonitoring(stops);
    });
  }

  /// Expose players for video preview widgets.
  Player? getPlayer(String cameraId) => _players[cameraId];

  /// The picture of a camera; null while it is off.
  VideoController? getVideoController(String cameraId) =>
      _pictures[cameraId]?.controller;

  int _cameraIndex(String cameraId) {
    final current = state.value;
    if (current == null) return -1;
    return current.cameras.indexWhere((c) => c.cameraId == cameraId);
  }

  void _updateStreamInfo(String cameraId, StreamInfo Function(StreamInfo) updater) {
    final current = state.value;
    if (current == null) return;
    final idx = _cameraIndex(cameraId);
    if (idx < 0) return;
    final cam = current.cameras[idx];
    state = AsyncData(current.copyWithCamera(idx, cam.copyWith(
      streamInfo: updater(cam.streamInfo),
    )));
  }

  void _listenToPlayer(Player player, String cameraName, String cameraId) {
    _subscriptions.add(
      player.stream.playing.listen((playing) {
        appLog('STREAM', '$cameraName playing=$playing');
      }),
    );
    _subscriptions.add(
      player.stream.completed.listen((completed) {
        appLog('STREAM', '$cameraName completed=$completed');
        if (completed) {
          try {
            ref.read(healthEventsProvider.notifier).record(HealthEvent(
                  timestamp: DateTime.now(),
                  type: HealthEventType.streamError,
                  cameraId: cameraId,
                  cameraName: cameraName,
                  detail: 'stream completed (RTSP drop)',
                ));
          } catch (e) {
            appLog('HEALTH', 'Failed to record completed event: $e');
          }
          _reconnectSupervisor.requestReconnect(cameraId,
              cause: 'player_completed');
        }
      }),
    );
    _subscriptions.add(
      player.stream.error.listen((error) {
        appLog('STREAM', '$cameraName error=$error');
        if (mayConcernAnotherRoom(error)) return;
        try {
          final msg = error.toString();
          // UI-SPEC §Event log row copy contract: streamError detail truncated
          // to 80 chars with ellipsis so the health summary row stays legible.
          final detail = msg.length > 80 ? '${msg.substring(0, 80)}…' : msg;
          ref.read(healthEventsProvider.notifier).record(HealthEvent(
                timestamp: DateTime.now(),
                type: HealthEventType.streamError,
                cameraId: cameraId,
                cameraName: cameraName,
                detail: detail,
              ));
        } catch (e) {
          appLog('HEALTH', 'Failed to record streamError: $e');
        }
        _reconnectSupervisor.requestReconnect(cameraId, cause: 'player_error');
      }),
    );
    _subscriptions.add(
      player.stream.buffering.listen((buffering) {
        appLog('STREAM', '$cameraName buffering=$buffering');
        // RELY-03: feed watchdog. buffering=false resets the stuck-buffering counter;
        // buffering=true is a no-op — tick() accumulates.
        try {
          if (!buffering) {
            _zombieWatchdog.recordBufferingFalse(cameraId);
          }
        } catch (e) {
          appLog('ZOMBIE', 'buffering listener error (non-fatal): $e');
        }
        // Update status based on buffering state.
        if (_joiningCameras.contains(cameraId)) return;
        final current = state.value;
        if (current == null) return;
        final idx = _cameraIndex(cameraId);
        if (idx < 0) return;
        final cam = current.cameras[idx];
        if (buffering && cam.connectionStatus == CameraConnectionStatus.playing) {
          state = AsyncData(current.copyWithCamera(idx,
            cam.copyWith(connectionStatus: CameraConnectionStatus.connecting)));
          // D-04: outage clock starts the moment we leave `playing`.
          _alertPolicy.armIfAbsent(cameraId);
        } else if (!buffering && cam.connectionStatus == CameraConnectionStatus.connecting) {
          state = AsyncData(current.copyWithCamera(idx,
            cam.copyWith(connectionStatus: CameraConnectionStatus.playing)));
          // D-04: recovered — cancel pending alert + dismiss any fired one.
          _alertPolicy.clear(cameraId);
          LocalNotificationsManager.cancelAlert(cameraId);
        }
      }),
    );
    _subscriptions.add(
      player.stream.audioParams.listen((params) {
        appLog('STREAM', '$cameraName audioParams=$params');
        _updateStreamInfo(cameraId, (info) => info.merge(
          sampleRate: params.sampleRate,
          channels: params.hrChannels,
        ));
        // RELY-03: feed watchdog — any audioParams event resets the counter.
        try {
          _zombieWatchdog.recordAudioParams(cameraId);
        } catch (e) {
          appLog('ZOMBIE', 'audioParams listener error (non-fatal): $e');
        }
      }),
    );
    _subscriptions.add(
      player.stream.track.listen((track) {
        appLog('STREAM', '$cameraName track: audio=${track.audio} video=${track.video}');
        final a = track.audio;
        final v = track.video;
        _updateStreamInfo(cameraId, (info) => info.merge(
          audioCodec: a.codec,
          audioBitrate: a.bitrate,
          videoCodec: v.codec,
          videoBitrate: v.bitrate,
          width: v.w,
          height: v.h,
          fps: v.fps,
        ));
      }),
    );
    _subscriptions.add(
      player.stream.log.listen((log) {
        // Suppress noisy HEVC/H264 decoder errors from mid-stream joins.
        if (log.prefix.contains('ffmpeg/video') &&
            (log.text.contains('PPS id out of range') ||
             log.text.contains('SPS id out of range') ||
             log.text.contains('non-existing PPS') ||
             log.text.contains('decode_slice_header') ||
             log.text.contains('no frame'))) {
          return;
        }
        // Windows: the player of a picture has a render context; the others
        // have none. Historically a VideoController was made eagerly so a later
        // user toggle to video=auto works without recreating the player,
        // but with vid=no the EGL surface init fails harmlessly. Filter the
        // dxva2-egl "Failed to create EGL surface" line so it doesn't spam
        // the log every reconnect.
        if (log.prefix.contains('libmpv_render/dxva2-egl') &&
            log.text.contains('Failed to create EGL surface')) {
          return;
        }
        appLog('MPV', '$cameraName [${log.prefix}] ${log.level}: ${log.text}');
      }),
    );
  }

  Player _createPlayer() => Player(
        configuration: const PlayerConfiguration(
          protocolWhitelist: [
            'udp', 'rtp', 'tcp', 'tls', 'data', 'file',
            'http', 'https', 'crypto', 'rtsp', 'rtsps',
          ],
          bufferSize: 2 * 1024 * 1024,
        ),
      );

  /// Per-candidate open timeout for initial opens.
  /// player.open() has no timeout of its own and mpv's network-timeout is
  /// broken for RTSP, so an unreachable local address would otherwise hang
  /// the whole start sequence.
  static const _candidateOpenTimeout = Duration(seconds: 12);

  /// Per-candidate open timeout during supervisor-driven reconnects (mirrors
  /// the pre-existing 15s reconnect timeout).
  static const _reconnectOpenTimeout = Duration(seconds: 15);

  /// Grace window after a successful open() during which we wait for
  /// evidence the stream is actually alive. media_kit's open() resolves once
  /// the media is queued — BEFORE the RTSP connection is established — so a
  /// fast failure (e.g. "connection refused") surfaces on the error stream a
  /// moment AFTER open() reports success. Without this window a dead
  /// candidate would be declared the winner on every cycle and later
  /// candidates would never get a turn.
  ///
  /// A timeout of this window no longer implies alive: it triggers the
  /// mpv `track-list/count` fallback check and, when that reads 0, one
  /// [_openConfirmExtendedGrace] wait before the candidate is disqualified.
  static const _openConfirmGrace = Duration(seconds: 4);

  /// Second-stage grace window entered only when [_openConfirmGrace]
  /// elapsed with no signal AND mpv's `track-list/count` read 0 (no RTSP
  /// session established yet). Gives slow VPN links (e.g. Tailscale) extra
  /// time to produce a real track before a silent candidate is disqualified.
  static const _openConfirmExtendedGrace = Duration(seconds: 6);

  /// Sentinel returned by the confirmation completer's timeout so an
  /// elapsed grace window is distinguishable from a real completion
  /// (null = alive, any other string = an error-stream event). Never reuse
  /// null for timeout — null means alive.
  static const _confirmTimedOut = '__confirm_timed_out__';

  /// Cameras with an open/candidate loop currently running. Guards against
  /// a supervisor retry timer firing mid-attempt and running a second
  /// stop+reopen concurrently against the same player.
  final Set<String> _openingCameras = {};

  /// Cameras on their first connect in a live session (see
  /// [addCameraToSession]). Their card is already on screen as `connecting`,
  /// so player events must not move it: a dead local address is not
  /// "reconnecting", and a buffering event is not proof the stream is alive.
  final Set<String> _joiningCameras = {};

  /// Read and parse mpv's `track-list/count` as the liveness fallback.
  /// mpv's track-list contains only real demuxer tracks (no auto/no pseudo
  /// entries), so 0 means no RTSP session was established. Returns null
  /// when the property read throws or the value doesn't parse — the
  /// "inconclusive" signal the caller treats as assume-alive (CLAUDE.md
  /// defensive rule). Never throws.
  Future<int?> _readLivenessTrackCount(
      Player player, String cameraName) async {
    try {
      final raw = await (player.platform as NativePlayer)
          .getProperty('track-list/count');
      final count = parseTrackCount(raw);
      if (count == null) {
        appLog('AUDIO',
            '$cameraName: liveness track-list fallback inconclusive '
            '(raw="$raw") — assuming alive');
      }
      return count;
    } catch (e) {
      appLog('AUDIO',
          '$cameraName: liveness track-list fallback read failed '
          '(assuming alive): $e');
      return null;
    }
  }

  /// Wait for POSITIVE evidence that the stream just opened on [player] is
  /// actually alive:
  ///
  ///  - audioParams with sampleRate > 0 (audio decoder configured itself
  ///    from real stream data), or
  ///  - a real audio OR video track appearing on `player.stream.tracks`
  ///    (see [hasRealTrack] — video-only keeps mic-disabled cameras
  ///    working), or
  ///  - mpv's `track-list/count` reading > 0.
  ///
  /// An error event within either grace window disqualifies the candidate
  /// immediately (throws). Silence through [_openConfirmGrace] AND
  /// [_openConfirmExtendedGrace] with `track-list/count` parsing to 0 both
  /// times ALSO disqualifies it — this is the fix for the Tailscale
  /// exit-node blackhole where SYNs to the console's LAN IP are silently
  /// dropped (no RST/ICMP): FFmpeg's TCP connect hangs, no error event ever
  /// arrives, and the dead `local` candidate used to be falsely declared
  /// the winner so `_openFirstCandidate` never tried the working remote
  /// (ts.net) candidate.
  ///
  /// Defensive: failures of the confirmation plumbing itself (tracks
  /// subscription error, getProperty throwing, unparseable track count)
  /// must never fail a good open — they degrade to "assume alive". The
  /// deliberate no-signs-of-life disqualification is set as [failure] (not
  /// thrown inside the try) so the defensive catch cannot swallow it.
  Future<void> _confirmStreamAlive(
      Player player, String cameraName, String label) async {
    final subs = <StreamSubscription<dynamic>>[];
    String? failure;
    try {
      final completer = Completer<String?>();
      subs.add(player.stream.error.listen((e) {
        if (mayConcernAnotherRoom(e)) return;
        if (!completer.isCompleted) completer.complete(e.toString());
      }, onDone: () {
        // The player was disposed under us (camera removed, session stopped):
        // give up now instead of holding the lifecycle queue for the full
        // grace window.
        if (!completer.isCompleted) completer.complete('player disposed');
      }));
      subs.add(player.stream.audioParams.listen((p) {
        if ((p.sampleRate ?? 0) > 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      }));
      subs.add(player.stream.tracks.listen((tracks) {
        // A real audio OR video track proves the RTSP session was
        // established (video-only = mic-disabled camera, still alive).
        if (hasRealTrack(tracks) && !completer.isCompleted) {
          completer.complete(null);
        }
      }));

      final first = await completer.future
          .timeout(_openConfirmGrace, onTimeout: () => _confirmTimedOut);
      if (first == _confirmTimedOut) {
        // First window elapsed in silence. Belt-and-braces: ask mpv how
        // many real demuxer tracks exist. Inconclusive (null) or > 0 →
        // assume alive; exactly 0 → no session yet, extend the wait.
        final count = await _readLivenessTrackCount(player, cameraName);
        if (count == 0) {
          // Listeners are still attached — a late audioParams/tracks event
          // completes alive, an error event completes dead.
          final second = await completer.future.timeout(
              _openConfirmExtendedGrace,
              onTimeout: () => _confirmTimedOut);
          if (second == _confirmTimedOut) {
            final recount = await _readLivenessTrackCount(player, cameraName);
            if (recount == 0) {
              failure =
                  '$label candidate showed no signs of life (no tracks) after open';
            }
            // recount null (inconclusive) or > 0 → assume alive.
          } else if (second != null) {
            failure = '$label candidate errored right after open: $second';
          }
        }
      } else if (first != null) {
        failure = '$label candidate errored right after open: $first';
      }
    } catch (e) {
      appLog('AUDIO',
          '$cameraName: liveness check error (assuming alive): $e');
      failure = null;
    } finally {
      for (final s in subs) {
        try {
          unawaited(s.cancel());
        } catch (_) {}
      }
    }
    if (failure != null) {
      throw StateError(failure);
    }
  }

  /// Build the ordered [local, remote, override] candidate list for
  /// [quality] from a camera's quality maps. Local always comes first so
  /// every (re)connect cycle re-prefers the LAN stream when it's reachable.
  /// Falls back to the camera's activeStreamUrl when the quality maps are
  /// empty (defensive — should not happen in practice). Never throws.
  List<StreamCandidate> _candidatesFor(CameraAudioState cam, String? quality) =>
      orderedStreamCandidates(
        local: cam.availableQualities,
        remote: cam.remoteQualities,
        cameraRemote: cam.overrideQualities,
        quality: quality,
        activeUrl: cam.activeStreamUrl,
      );

  /// Open [url] on [player] with a hard [timeout] so a dead address can't
  /// hang the caller.
  Future<void> _openWithTimeout(
      Player player, String url, Duration timeout) async {
    await player.open(Media(url)).timeout(
      timeout,
      onTimeout: () {
        throw TimeoutException(
            'player.open($url) exceeded ${timeout.inSeconds}s', timeout);
      },
    );
  }

  /// Try [candidates] in order and return the first one that opens AND shows
  /// signs of life within the confirmation grace window (see
  /// [_confirmStreamAlive] — open() alone resolving is not proof the RTSP
  /// connection succeeded).
  ///
  /// Every candidate failure is caught and logged individually — nothing is
  /// rethrown mid-loop, so a dead local address can never kill the attempt at
  /// the remote address (CLAUDE.md defensive-error-handling rule). Throws the
  /// last failure only when ALL candidates fail.
  Future<StreamCandidate> _openFirstCandidate(
    Player player,
    String cameraName,
    List<StreamCandidate> candidates,
    Duration timeout,
  ) async {
    Object? lastError;
    for (final cand in candidates) {
      try {
        appLog('AUDIO',
            '$cameraName: opening ${cand.label} candidate: ${cand.url}');
        await _openWithTimeout(player, cand.url, timeout);
        await _confirmStreamAlive(player, cameraName, cand.label);
        appLog('AUDIO', '$cameraName: connected via ${cand.label} candidate');
        return cand;
      } catch (e) {
        lastError = e;
        appLog('AUDIO', '$cameraName: ${cand.label} candidate failed: $e');
      }
    }
    throw lastError ?? StateError('No stream candidates for $cameraName');
  }

  /// Connect a single camera and return its resolved [CameraAudioState].
  /// Overridable so tests can drive a live session without native players.
  ///
  /// Single source of the per-camera connect logic shared by
  /// [startMonitoring] (looped over the whole selection) and
  /// [addCameraToSession] (one camera into a live mix). Builds the
  /// local/remote/override candidate maps, registers the [Player]
  /// and stream listeners, runs the ordered-candidate open
  /// and — on TOTAL failure — leaves the camera in `error` with supervisor +
  /// alert handoff. Never throws: a failed open is captured in the returned
  /// state so it can never tear down an already-running stream (CLAUDE.md
  /// defensive-error rule).
  @visibleForTesting
  Future<CameraAudioState> connectCamera(
    ProtectCamera camera, {
    required bool videoPreview,
  }) async {
    final settings = ref.read(settingsProvider);
    final cameraName = camera.name ?? 'Camera';
    appLog('AUDIO', 'Connecting to $cameraName (${camera.id})');

    // A paired phone may have picked up a new DHCP lease since we last saw
    // it: ask the LAN where it is now (bounded, never throws) so the local
    // candidate below points at a live address.
    if (camera.isPeer) camera = await _refreshPeerCamera(camera);

    // Manual and phone cameras use their URL verbatim — the RTSPS→RTSP
    // port/scheme rewrite in resolveStreamUrl is Unifi-specific and would
    // corrupt an arbitrary user-entered (or HTTP) stream URL.
    String resolveFor(String raw) => camera.isLocallyManaged
        ? raw
        : resolveStreamUrl(raw, useRtsp: settings.useRtsp);

    // The integration API embeds the console's own LAN IP in the RTSPS
    // URLs it returns, regardless of which address the API was reached
    // through. When the console is configured via a different address
    // (e.g. a Tailscale hostname), that embedded IP is unreachable — so
    // point the local candidates at the configured console address.
    // Manual cameras keep their user-entered URL verbatim. Defensive:
    // rewriteStreamUrlHosts never throws and degrades to the API URLs.
    var localUrls = camera.rtspsStreamUrls;
    if (camera.isUnifi) {
      localUrls = rewriteStreamUrlHosts(
          localUrls, ref.read(authNotifierProvider).value?.host);
    }

    final quality = camera.defaultQuality;
    final rtspsUrl = quality != null ? localUrls[quality] : null;
    final url = rtspsUrl != null ? resolveFor(rtspsUrl) : null;

    // Remote (VPN/Tailscale) candidates, parallel to availableQualities.
    // Two tiers, tried after the local candidate:
    //  - remoteQualities: the stream URLs re-pointed at the globally
    //    configured remote host — Unifi AND manual cameras. Covers
    //    NVR-style setups where all streams are served from one host
    //    (still run through resolveFor so Unifi useRtsp handling matches
    //    the local candidate; resolveFor is a no-op for manual cameras).
    //  - overrideQualities: the camera's own remote URL, verbatim (manual
    //    cameras only), for cameras whose remote address doesn't follow
    //    the global host swap.
    // Defensive: any failure here degrades to "no remote fallback" — it
    // must never prevent the local stream from starting.
    var remoteQualities = const <String, String>{};
    var overrideQualities = const <String, String>{};
    try {
      final remoteHost = ref.read(authNotifierProvider).value?.remoteHost;
      // A phone camera lives on this LAN only; re-hosting its URL at a VPN
      // address would just be a slow failing candidate.
      if (remoteHost != null && remoteHost.isNotEmpty && !camera.isPeer) {
        remoteQualities = camera.rtspsStreamUrls.map(
          (k, v) => MapEntry(k, resolveFor(replaceUrlHost(v, remoteHost))),
        );
      }
      if (camera.isManual) {
        final remoteUrl = camera.remoteUrl;
        if (remoteUrl != null && remoteUrl.isNotEmpty) {
          overrideQualities = {
            for (final k in camera.rtspsStreamUrls.keys) k: remoteUrl,
          };
        }
      }
    } catch (e) {
      appLog('AUDIO',
          '$cameraName: building remote candidates failed (continuing without): $e');
    }

    var camState = CameraAudioState(
      cameraId: camera.id,
      cameraName: cameraName,
      connectionStatus: CameraConnectionStatus.connecting,
      availableQualities: localUrls.map(
        (k, v) => MapEntry(k, resolveFor(v)),
      ),
      remoteQualities: remoteQualities,
      overrideQualities: overrideQualities,
      activeQuality: quality,
      activeStreamUrl: url,
      mac: camera.mac,
      modelKey: camera.modelKey,
      micVolume: camera.micVolume,
      source: camera.source,
    );

    if (!camera.isMicEnabled) {
      camState = camState.copyWith(
        errorMessage:
            'Microphone is disabled on this camera -- enable it in Protect camera settings',
      );
      appLog('AUDIO', 'Warning: mic disabled on $cameraName');
    }

    try {
      if (url == null || url.isEmpty) {
        throw StateError('No stream URL for $cameraName — enable RTSP in Protect camera settings');
      }

      // Resolving a paired phone's address can take a moment; if the camera
      // was removed meanwhile, don't start audio nobody can turn off.
      if (_joiningCameras.contains(camera.id) && _cameraIndex(camera.id) < 0) {
        throw StateError('$cameraName was removed while connecting');
      }
      if (_startingCameras.contains(camera.id) && _startedAtStop != _stops) {
        throw StateError('Stopped while connecting');
      }

      final player = _createPlayer();
      final nativePlayer = player.platform as NativePlayer;
      // Apply tuning properties. Idempotent helper — reused on every reconnect
      // to hedge against mpv property resets across open() (RESEARCH §Pitfall 3).
      // Without a microphone there would be nothing to ask for.
      if (!camera.isMicEnabled) _wantsAllMedia.add(camera.id);
      await _applyPlaybackTuning(nativePlayer,
          soundOnly: _soundOnlyFor(camera.id, url),
          fromPhone: isPeerStreamUrl(url));
      // This player is the sound. Pictures have their own, see PictureStream.
      await nativePlayer.setProperty('vid', 'no');

      // Never two players for one room: nobody could stop the first any more.
      final orphan = _players[camera.id];
      if (orphan != null) {
        appLog('AUDIO', '$cameraName: replacing a leftover player');
        unawaited(orphan.dispose().catchError((Object e) =>
            appLog('AUDIO', 'Leftover player: dispose threw: $e')));
      }
      _players[camera.id] = player;
      await _applyStartVolume(camera.id, player);
      _listenToPlayer(player, cameraName, camera.id);

      // Ordered candidate list: local first, then global-remote rewrite,
      // then the camera's own remote URL. First success wins; each
      // candidate failure is caught + logged inside _openFirstCandidate,
      // never rethrown mid-loop. The error state below is reached only
      // when ALL candidates fail.
      final candidates = _candidatesFor(camState, quality);
      appLog('AUDIO',
          'Opening stream ($quality, ${candidates.length} candidate(s)): $url');
      _openingCameras.add(camera.id);
      StreamCandidate winner;
      try {
        winner = await _openFirstCandidate(
            player, cameraName, candidates, _candidateOpenTimeout);
      } finally {
        _openingCameras.remove(camera.id);
      }
      // Errors from losing candidates already kicked the supervisor —
      // drop any pending retry now that a candidate is confirmed alive.
      try {
        _reconnectSupervisor.cancel(camera.id);
      } catch (_) {}

      _noteOpened(camera.id, true);

      camState = camState.copyWith(
        connectionStatus: CameraConnectionStatus.playing,
        activeStreamUrl: winner.url,
      );
      appLog('AUDIO', '$cameraName is now playing');
      if (camera.isPeer) {
        try {
          _peerLevels.start(camera.id, peerStatusUrlFromStream(winner.url),
              slow: isLeanPeerUrl(winner.url));
        } catch (e) {
          appLog('AUDIO', '$cameraName: level poller start failed (no meter): $e');
        }
      }

      // D-15: record per-camera streamStarted event for health summary.
      try {
        ref.read(healthEventsProvider.notifier).record(HealthEvent(
              timestamp: DateTime.now(),
              type: HealthEventType.streamStarted,
              cameraId: camera.id,
              cameraName: cameraName,
            ));
      } catch (e) {
        appLog('HEALTH', 'Failed to record streamStarted: $e');
      }
    } catch (e) {
      appLog('AUDIO', 'Error connecting to $cameraName: $e');
      camState = camState.copyWith(
        connectionStatus: CameraConnectionStatus.error,
        errorMessage: e.toString(),
      );
      _noteOpened(camera.id, false);
      // WR-01 fix: a failed initial open leaves the camera in `error` with
      // no supervisor or alert ownership. Hand off to both so D-04's 5-min
      // alert can fire and the supervisor's retry loop takes over.
      try {
        _alertPolicy.armIfAbsent(camera.id);
        // ignore: unawaited_futures
        _reconnectSupervisor.requestReconnect(
          camera.id,
          cause: 'initial_open_failed',
        );
      } catch (handoffErr) {
        appLog('AUDIO',
            'Handoff to supervisor/alert after initial-open failure threw: $handoffErr');
      }
    }

    if (videoPreview) {
      // After this returned, as it needs the room to be there.
      unawaited(Future(() => setVideoEnabledForCamera(camera.id, true)));
    }
    return camState;
  }

  /// Whether to ask [url] for nothing but its sound. Unasked, a camera sends
  /// its picture as well: 2 to 8 Mbit/s instead of 0.03, all night, on a WiFi
  /// that may be weak, and the sound waits behind every late piece of it.
  bool _soundOnlyFor(String cameraId, String? url) =>
      !_wantsAllMedia.contains(cameraId) &&
      !(url != null && isPeerStreamUrl(url));

  void _noteOpened(String cameraId, bool worked) {
    if (worked) {
      if (!_wantsAllMedia.contains(cameraId)) _soundOnlyWorked.add(cameraId);
    } else if (!_soundOnlyWorked.contains(cameraId)) {
      // Take turns until one of them works: nobody can tell a camera that does
      // not support this from one that is off.
      if (!_wantsAllMedia.remove(cameraId)) _wantsAllMedia.add(cameraId);
    }
  }

  /// Before the stream opens: a room that was muted or turned down last time
  /// must not sound at full volume until the last camera has connected.
  Future<void> _applyStartVolume(String cameraId, Player player) async {
    try {
      final idx = _cameraIndex(cameraId);
      if (idx < 0) return;
      await player.setVolume(state.value!.cameras[idx].effectiveVolume);
    } catch (e) {
      appLog('AUDIO', '$cameraId: start volume not set (continuing): $e');
    }
  }

  /// Waits its turn like every other lifecycle step: a restart in the middle
  /// of a start would open rooms twice, with one player nobody owns.
  ///
  /// [audible]: when every room is still muted from last time, begin with all
  /// of them unmuted. Decided before the first room opens, so that muting them
  /// while they connect counts.
  Future<void> startMonitoring(
      {bool videoPreview = false, bool audible = false}) {
    final stops = _stops;
    return _runLifecycle(() => _startMonitoring(stops,
        videoPreview: videoPreview, audible: audible));
  }

  Future<void> _startMonitoring(int stops,
      {bool videoPreview = false, bool audible = false}) async {
    // Opening with the defaults would mean a restart as soon as the stored
    // settings arrive. Storage that hangs must not keep the rooms silent.
    try {
      await ref
          .read(settingsProvider.notifier)
          .loaded
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      appLog('AUDIO', 'Starting without the stored settings: $e');
    }
    if (stops != _stops) return;
    final selectedCameras = inCustomOrder(
      ref.read(cameraNotifierProvider).value?.selectedCameras ?? const [],
      ref.read(settingsProvider).cameraOrder,
    );
    if (selectedCameras.isEmpty) {
      appLog('AUDIO', 'Cannot start monitoring: no cameras selected');
      return;
    }

    // Idempotency guard (260514-siv): if MonitoringScreen is re-entered via
    // ShellRoute while a session is already in flight AND players are still
    // connecting/connected, return without clearing events or restarting streams.
    // Note: enum value is `playing` (not `connected`) — see CameraConnectionStatus.
    try {
      final existing = ref.read(sessionHistoryProvider).value?.current;
      final running = state.value?.cameras.any((c) =>
              c.connectionStatus == CameraConnectionStatus.connecting ||
              c.connectionStatus == CameraConnectionStatus.playing ||
              c.connectionStatus == CameraConnectionStatus.reconnecting) ??
          false;
      if (existing != null && running) {
        appLog('AUDIO',
            'startMonitoring called while session already in progress — noop');
        return;
      }
    } catch (e) {
      appLog('SESSION', 'startMonitoring idempotency check failed: $e');
      // fall through — better to restart than to be stuck
    }

    // Every room is there at once, connecting, before the first one opens.
    final mix = await _loadMixState();
    if (stops != _stops) return;
    var cards = [
      for (final camera in selectedCameras)
        _withMix(CameraAudioState.joining(camera), mix[camera.id]),
    ];
    if (audible && cards.every((c) => c.isMuted)) {
      cards = [for (final c in cards) c.copyWith(isMuted: false)];
    }
    state = AsyncData(MonitoringState(cameras: cards));
    final settings = ref.read(settingsProvider);
    _openedWith = _streamKey(settings);
    appLog('AUDIO',
        'Starting monitoring for ${selectedCameras.length} cameras '
        '(video=$videoPreview, rtsp=${settings.useRtsp}, '
        'mode=${streamModeToName(settings.streamMode)}, '
        'delay=${settings.bufferedDelaySeconds}s, buffer=${settings.audioBufferSeconds}s, '
        'saver=${settings.batterySaverMode}, '
        'output lost=${settings.outputLoss.name})');

    // 260514-siv: begin a new persisted session BEFORE recording the first
    // event, so the monitoringStarted event lands in the new session rather
    // than being dropped (recordEvent is a no-op when current == null).
    try {
      await ref.read(sessionHistoryProvider.notifier).beginSession(
            selectedCameras
                .map((c) => (id: c.id, name: c.name ?? 'Camera'))
                .toList(),
          );
    } catch (e) {
      appLog('SESSION', 'beginSession from startMonitoring failed: $e');
    }

    // D-13: session boundary — clear previous session's health events and
    // record monitoringStarted before opening streams.
    try {
      ref.read(healthEventsProvider.notifier).clear();
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: HealthEventType.monitoringStarted,
            detail: '${selectedCameras.length} cameras',
          ));
    } catch (e) {
      appLog('HEALTH', 'Failed to clear/record monitoringStarted: $e');
    }

    // Runs beside the connecting, so the first room has its meter while the
    // others are still on their way.
    _startLevelPolling();

    _startedAtStop = stops;
    try {
      for (final camera in selectedCameras) {
        if (stops != _stops) break;
        // Removed before its turn came.
        if (_cameraIndex(camera.id) < 0) continue;
        _startingCameras.add(camera.id);
        await _connectCard(camera, videoPreview: videoPreview);
        if (stops != _stops) {
          await _releaseCamera(camera.id, 'stopped while connecting');
        }
      }
    } finally {
      _startingCameras.clear();
    }
    if (stops != _stops) {
      // The stop that is waiting for its turn cleans up the rest.
      appLog('AUDIO', 'Start abandoned: stopped while connecting');
      return;
    }
    appLog('AUDIO',
        'Monitoring started for ${state.value?.cameras.length ?? 0} cameras');

    // Update foreground notification with camera status
    await _refreshNotification();

    // RELY-01 D-03 trigger c: subscribe to connectivity events for WiFi reconnect.
    try {
      _connectivityListener.start();
    } catch (e) {
      appLog('CONN', 'Failed to start connectivity listener: $e');
    }
  }

  /// Level meter cadence (4 Hz). Every tick reads `audio-pts`,
  /// `audio-bitrate` and `demuxer-cache-duration` — three synchronous
  /// property reads per camera. The nine stream-metadata properties only
  /// change on (re)open, so they are read every [_metadataEveryNthTick]
  /// ticks (2 s) to keep the fast path cheap enough to run all night.
  static const _pollInterval = kLevelPollInterval;
  static const _metadataEveryNthTick = 8;
  static const _pictureEveryNthTick = 4;

  /// Android reports changes of the volume; this is for one it did not.
  static const _volumeEveryNthTick = 60;

  /// Often enough to have been there just before or during a gap.
  static const _wifiEveryNthTick = 8;

  void _startLevelPolling() {
    _levelPollTimer?.cancel();
    _pollTick = 0;
    _pulse.start(DateTime.now());
    unawaited(_wifi.look());
    _levelPollTimer = Timer.periodic(_pollInterval, (_) {
      _beat();
      _pollAudioLevels();
    });
  }

  final _pulse = SessionPulse((line) => appLog('PULSE', line));
  final _wifi = WifiWatch();

  void _beat() {
    try {
      _pulse.beat(DateTime.now(), state.value?.cameras ?? const [], () {
        final volume = ref.read(mediaVolumeProvider);
        return 'App ${WidgetsBinding.instance.lifecycleState?.name ?? 'unknown'}, '
            'media volume ${volume == null ? 'unknown' : '${(volume * 100).round()} %'}, '
            '${_wifi.words}';
      });
    } catch (e) {
      appLog('PULSE', 'Not taken (continuing): $e');
    }
  }

  Future<void> _pollAudioLevels() async {
    if (_polling) return;
    _polling = true;
    try {
      await _pollAudioLevelsOnce();
    } catch (e) {
      // Nothing in here may kill the timer: log and let the next tick run.
      appLog('AUDIO', 'level poll error (non-fatal): $e');
    } finally {
      _polling = false;
    }
  }

  Future<void> _pollAudioLevelsOnce() async {
    final current = state.value;
    if (current == null || current.cameras.isEmpty) return;

    // Readings by camera id. The property reads below yield, so by the end of
    // the pass a camera may have been added, removed, muted or dropped: the
    // readings are merged onto whatever the state is then, never written back
    // as a snapshot from the start of the pass.
    final polled = <String, CameraAudioState>{};
    _pollTick++;
    final readMetadata = _pollTick % _metadataEveryNthTick == 0;
    if (_pollTick % _volumeEveryNthTick == 0) {
      unawaited(ref.read(mediaVolumeProvider.notifier).refresh());
    }
    if (_pollTick % _wifiEveryNthTick == 0) {
      unawaited(_wifi.look());
    }

    for (final cam in current.cameras) {
      if (_pollTick % _pictureEveryNthTick == 0) {
        final picture = _pictures[cam.cameraId];
        if (picture != null) {
          unawaited(picture.look(() => pictureSource(cam.cameraId)));
        }
      }
      if (!cam.isLive) {
        _stallBreaker.reset(cam.cameraId);
        _parkTap(cam.cameraId);
        continue;
      }
      _tapNotLiveSince.remove(cam.cameraId);

      final player = _players[cam.cameraId];
      if (player == null) continue;

      try {
        final np = player.platform as NativePlayer;
        final batterySaver = ref.read(settingsProvider).batterySaverMode;

        // Audio PTS: tracks whether audio data is flowing per-player.
        // Not a loudness measurement, but reliably detects silence vs activity.
        // Kept unconditionally — battery saver only cuts the SPL/activity and
        // metadata work below, never the silence/zombie/reconnect signals
        // this app's reliability promise depends on.
        final ptsStr = await np.getProperty('audio-pts');
        final pts = double.tryParse(ptsStr) ?? 0.0;
        final lastPts = _lastAudioPts[cam.cameraId] ?? 0.0;
        final ptsDelta = pts - lastPts;
        _lastAudioPts[cam.cameraId] = pts;

        final flowing = ptsDelta > 0.01;
        // RELY-03: feed watchdog with PTS-advance positive signal.
        try {
          if (flowing) {
            _zombieWatchdog.recordPtsAdvance(cam.cameraId);
          }
        } catch (e) {
          appLog('ZOMBIE', 'pts feed error (non-fatal): $e');
        }

        final newSilence = !flowing
            ? cam.silenceDuration + _pollInterval.inMilliseconds / 1000.0
            : 0.0;

        double level = 0.0;
        LevelSource source = LevelSource.none;
        double? db;
        var newHistory = cam.levelHistory;
        var newSamples = cam.levelSamples;
        var newInfo = cam.streamInfo;

        if (batterySaver) {
          // Drop any tap left over from before the toggle flipped: it is a
          // second RTSP session + decode pipeline per camera — the single
          // biggest cost this mode exists to cut — so it must not keep
          // running just because a reading would otherwise be discarded.
          // No bitrate read, no tracker update, no metadata poll either;
          // level/history/stream info stay frozen at their last known
          // values (the card hides them behind a notice instead of
          // showing stale numbers).
          if (_levelTaps.containsKey(cam.cameraId)) {
            _disposeTap(cam.cameraId, 'battery saver enabled');
            _lastTapAttempt.remove(cam.cameraId);
          }
        } else {
          // Loudness proxy: encoded VBR AAC bitrate (bits/sec). This FFmpeg
          // build has no audio analysis filters, so encoded bitrate is the
          // only loudness signal available without touching lavfi (CLAUDE.md
          // hard rule). The tracker turns it into a noise-floor-relative level.
          final audioBitrate =
              double.tryParse(await _tryGetProperty(np, 'audio-bitrate') ?? '');
          // RELY-03: feed watchdog with bitrate>0 positive signal. Purely
          // corroborating (PTS-stall alone already meets the fire threshold),
          // so skipping this in battery saver mode doesn't weaken detection.
          try {
            if (audioBitrate != null && audioBitrate > 0) {
              _zombieWatchdog.recordBitrateNonZero(cam.cameraId);
            }
          } catch (e) {
            appLog('ZOMBIE', 'bitrate feed error (non-fatal): $e');
          }

          // Level: how far above the room's quiet floor the stream is right
          // now, smoothed (see AudioLevelTracker). The reading comes from the
          // PCM tap when it is delivering (real dBFS); otherwise, for a paired
          // phone, from the dBFS the phone measures on its own microphone
          // (its PCM stream has a constant bitrate, so the proxy would read
          // flat); otherwise from the bitrate proxy. PTS flow keeps its
          // silence/zombie role — no flow decays the level to 0; flowing
          // without a reading this tick holds the previous level so a live
          // stream doesn't flash as silent. None of this can throw, but it
          // sits inside this try anyway.
          final tapDb = _sampleTap(cam);
          final tap = _levelTaps[cam.cameraId];
          final tapFresh = tap != null &&
              tap.hasDelivered &&
              tap.sinceData <= _tapFreshWithin;
          final peerDb = cam.isPeer ? _peerLevels.dbFor(cam.cameraId) : null;
          if (tapFresh) {
            source = LevelSource.pcm;
            db = tapDb;
          } else if (peerDb != null || isLeanPeerUrl(cam.activeStreamUrl)) {
            source = LevelSource.host;
            db = peerDb;
          } else {
            source = LevelSource.bitrate;
            db = bitrateToDb(audioBitrate);
          }
          if (_levelSources[cam.cameraId] != source) {
            // Different signal, different scale: start calibration afresh.
            // The host's reading is dBFS too, so it shares the PCM preset.
            _levelSources[cam.cameraId] = source;
            _levelTrackers[cam.cameraId] = source == LevelSource.bitrate
                ? AudioLevelTracker.bitrate()
                : AudioLevelTracker.pcm();
            appLog('LEVEL', '${cam.cameraName}: level source → ${source.name}');
          }
          final tracker = _levelTrackers[cam.cameraId]!;
          level = tracker.update(
            db: db,
            flowing: flowing,
            dtSeconds: _pollInterval.inMilliseconds / 1000.0,
          );

          // The waveform history is the SAME series the border shows: one
          // sample of the display level per tick, 60 s deep.
          newHistory = appendLevel(cam.levelHistory, level);
          newSamples++;

          // Stream metadata (track events are sparse for RTSP). Slow path:
          // only every Nth tick. The audio bitrate is refreshed every tick
          // since it was read above anyway and the details panel shows it.
          if (readMetadata) {
            final seen = _pictures[cam.cameraId]?.native ?? np;
            final audioCodec = await _tryGetProperty(np, 'audio-codec-name');
            final videoCodec = await _tryGetProperty(seen, 'video-codec-name');
            final audioFormat = await _tryGetProperty(np, 'audio-params/format');
            final audioSampleRate = int.tryParse(await _tryGetProperty(np, 'audio-params/samplerate') ?? '');
            final audioChannelCount = int.tryParse(await _tryGetProperty(np, 'audio-params/channel-count') ?? '');
            final audioChannels = await _tryGetProperty(np, 'audio-params/hr-channels');
            final width = int.tryParse(await _tryGetProperty(seen, 'video-params/w') ?? '');
            final height = int.tryParse(await _tryGetProperty(seen, 'video-params/h') ?? '');
            final fps = double.tryParse(await _tryGetProperty(seen, 'container-fps') ?? '');
            final videoBitrate = double.tryParse(await _tryGetProperty(seen, 'video-bitrate') ?? '');

            newInfo = cam.streamInfo.merge(
              audioCodec: audioCodec,
              videoCodec: videoCodec,
              sampleRate: audioSampleRate,
              channels: audioChannels ?? (audioChannelCount != null ? '${audioChannelCount}ch' : null),
              audioBitrate: audioBitrate?.round(),
              videoBitrate: videoBitrate?.round(),
              width: width,
              height: height,
              fps: fps,
              audioFormat: audioFormat,
            );
          } else {
            newInfo = cam.streamInfo.merge(audioBitrate: audioBitrate?.round());
          }
        }

        // Always emit for a live camera: appending a history sample makes
        // the state unequal every tick anyway (4 emissions/s per camera is
        // negligible; the notification update below keeps its own text-diff
        // guard, so no notification churn).
        polled[cam.cameraId] = cam.copyWith(
          audioLevel: level,
          levelSource: db == null ? LevelSource.none : source,
          levelDb: db,
          silenceDuration: newSilence,
          streamInfo: newInfo,
          levelHistory: newHistory,
          levelSamples: newSamples,
          // Courtesy readout from a paired phone's status poll; null for
          // every other source and whenever the poll has gone stale.
          hostBattery: cam.isPeer ? _peerLevels.batteryFor(cam.cameraId) : null,
        );

        // RELY-03: tick the watchdog once per camera per pass. Must run
        // AFTER the positive-signal feeders above so signal-age accounting
        // reflects this poll's signals.
        try {
          _zombieWatchdog.tick(cam.cameraId, _pollInterval.inMilliseconds);
        } catch (e) {
          appLog('ZOMBIE', 'tick error (non-fatal): $e');
        }

        // Live-edge guard: feed the watchdog the demuxer's forward cache.
        // demuxer-cache-duration is the seconds of demuxed audio sitting
        // ahead of the decoder — how far behind live we are, inside mpv.
        // The target is the mode's intended backlog; the watchdog trims
        // anything beyond it with a speed nudge and only stop+opens past a
        // hard limit. Kept unconditionally in battery saver — this guards
        // against lag over an 8+ hour session, which is reliability, not
        // metering.
        try {
          final cacheStr = await _tryGetProperty(np, 'demuxer-cache-duration');
          final cache = double.tryParse(cacheStr ?? '');
          _stallBreaker.watch(cam.cameraId, cam.cameraName, cam.activeStreamUrl,
              // Sound that is there and does not move is not the network's.
              still: !flowing && (cache ?? 0) < 0.5,
              now: DateTime.now());
          if (cache != null && cache.isFinite && cache >= 0) {
            final settings = ref.read(settingsProvider);
            final buffered = settings.streamMode == StreamMode.buffered;
            _driftWatchdog.recordCacheDuration(
              cameraId: cam.cameraId,
              cacheSeconds: cache,
              targetSeconds: buffered
                  ? settings.bufferedDelaySeconds
                  : _realtimeTargetSeconds,
              engageMarginSeconds:
                  buffered ? _bufferedEngageMargin : _realtimeEngageMargin,
              catchUpSpeed:
                  buffered ? _bufferedCatchUpSpeed : _realtimeCatchUpSpeed,
              pollIntervalMs: _pollInterval.inMilliseconds,
            );
          }
        } catch (e) {
          appLog('DRIFT', 'cache read error (non-fatal): $e');
        }
      } catch (_) {
        // Player may be disposed during poll.
      }
    }

    final latest = state.value;
    if (latest != null && polled.isNotEmpty) {
      state = AsyncData(mergePolledLevels(latest, polled));
    }

    // Notification refresh runs on EVERY tick, not only when the poll saw a
    // level change: connection-status transitions are written by the reconnect
    // supervisor and the buffering listener, neither of which
    // goes through this pass. Polling the current state here is what keeps the notification
    // title honest no matter which path flipped a camera. Cheap — it no-ops
    // unless the (title, text) pair actually moved.
    // ignore: unawaited_futures
    _refreshNotification();
  }

  /// Says everything again, for a notification that has just been created and
  /// does not know what was sent before.
  Future<void> republishStatus() {
    _lastNotificationText = '';
    return _refreshNotification();
  }

  /// Push the current session status and camera list to the foreground-service
  /// notification and the lock-screen media item.
  ///
  /// Single path for every caller (start, add, remove, the level poll) so
  /// neither surface can claim "Listening" while a camera is connecting,
  /// reconnecting or failed — the same rule the in-app header follows.
  /// De-duplicated on the (title, text) pair since the poll calls it every
  /// tick. Per CLAUDE.md nothing here may throw into a timer callback: a
  /// notification is never worth killing audio over.
  Future<void> _refreshNotification() async {
    try {
      final cameras = state.value?.cameras ?? const <CameraAudioState>[];
      if (cameras.isEmpty) return;
      try {
        // Rooms are muted in many places; the keys of a car or headphones do
        // the opposite of what is meant unless this follows all of them.
        ref
            .read(audioHandlerProvider)
            .value
            ?.showSounding(!cameras.every((c) => c.isMuted));
      } catch (e) {
        appLog('AUDIO_SERVICE', 'Play state not updated (continuing): $e');
      }
      final text = sessionNotificationText(cameras);
      final lowVolume = ref.read(lowVolumeProvider);
      _volumeAlert.update(
          cameras.every((c) => c.isInaudible) ? null : lowVolume);
      final title = monitorTitle(cameras, lowVolume: lowVolume);
      final paused = cameras.every((c) => c.isMuted);
      if (text == _lastNotificationText &&
          title == _lastNotificationTitle &&
          paused == _lastNotificationPaused) {
        return;
      }
      _lastNotificationPaused = paused;
      _lastNotificationText = text;
      _lastNotificationTitle = title;
      // The lock-screen media item carries the same title and camera names.
      // Read the handler without awaiting its future: by the time a session is
      // running it is already initialized, and a pending init must not block
      // the poll.
      try {
        ref.read(audioHandlerProvider).value?.setSession(
              title: title,
              cameraNames: [for (final c in cameras) c.cameraName],
            );
      } catch (e) {
        appLog('AUDIO_SERVICE', 'Media item refresh failed (continuing): $e');
      }
      await ForegroundServiceManager.updateNotification(
        text: text,
        title: title,
        notificationButtons:
            ForegroundServiceManager.monitorButtons(paused: paused),
      );
    } catch (e) {
      appLog('FGS', 'Failed to update notification: $e');
    }
  }

  /// Read this tick's PCM loudness for [cam], managing the tap's lifecycle
  /// on the way: a tap for a stale URL, a failed tap, one that never
  /// delivered within [_tapOpenDeadline], or one that stalled for
  /// [_tapStaleAfter] is dropped (and recreated after the cooldown); a
  /// missing tap is started. Returns null whenever there is no fresh
  /// reading. Never throws.
  double? _sampleTap(CameraAudioState cam) {
    if (!PcmFifo.isSupported) return null;
    final id = cam.cameraId;
    final url = cam.activeStreamUrl;
    if (isLeanPeerUrl(url)) {
      // A meter of its own would fetch the same sound once more. The other
      // phone says how loud it is.
      _disposeTap(id, 'mobile data');
      return null;
    }
    try {
      var tap = _levelTaps[id];
      if (tap != null) {
        _noteMeterGap(id, tap);
        String? drop;
        if (tap.url != url) {
          drop = 'stream URL changed';
        } else if (tap.isFailed) {
          drop = tap.failure;
        } else if (!tap.hasDelivered &&
            DateTime.now().difference(tap.startedAt) > _tapOpenDeadline) {
          drop = 'no PCM within ${_tapOpenDeadline.inSeconds}s of start';
        } else if (tap.hasDelivered && tap.sinceData > _tapStaleAfter) {
          drop = 'PCM stalled for ${tap.sinceData.inSeconds}s';
        }
        if (drop != null) {
          if (tap.url != url) {
            // Not a failure (another address): meter the new stream at once.
            _lastTapAttempt.remove(id);
          } else if (!tap.hasDelivered) {
            _tapNeedsFullProbe.add(id);
          }
          _disposeTap(id, drop);
          tap = null;
        }
      }
      if (tap == null) {
        if (url == null || url.isEmpty) return null;
        final last = _lastTapAttempt[id];
        if (last != null &&
            DateTime.now().difference(last) < _tapRetryCooldown) {
          return null;
        }
        _lastTapAttempt[id] = DateTime.now();
        final fresh = PcmLevelTap(
          cameraId: id,
          cameraName: cam.cameraName,
          url: url,
          fastProbe: !_tapNeedsFullProbe.contains(id),
          tune: (np) => _applyPlaybackTuning(np,
              forTap: true,
              soundOnly: !_tapNeedsFullProbe.contains(id) &&
                  _soundOnlyFor(id, url)),
        );
        _levelTaps[id] = fresh;
        appLog('PCMTAP', '${cam.cameraName}: starting level tap');
        // Fire and forget: sample() returns null until PCM arrives, and
        // start() reports its own failure through tap.failure.
        unawaited(fresh.start());
        return null;
      }
      return tap.sample();
    } catch (e) {
      appLog('PCMTAP', '${cam.cameraName}: tap sampling error (non-fatal): $e');
      return null;
    }
  }

  /// Drop [cameraId]'s tap, if any, disposing it in the background. Never
  /// throws.
  void _disposeTap(String cameraId, String? reason) {
    final tap = _levelTaps.remove(cameraId);
    if (tap == null) return;
    appLog('PCMTAP', '${tap.cameraName}: dropping level tap — $reason');
    unawaited(tap.dispose().catchError((Object e) {
      appLog('PCMTAP', '${tap.cameraName}: tap dispose error: $e');
    }));
  }

  void _disposeAllTaps(String reason) {
    for (final id in _levelTaps.keys.toList()) {
      _disposeTap(id, reason);
    }
    _lastTapAttempt.clear();
    _tapNotLiveSince.clear();
    _tapNeedsFullProbe.clear();
    _meterGaps.clear();
  }

  /// [cameraId] is not live. Keep its tap, if any, for [_tapNotLiveGrace] so a
  /// blip does not blank the meter, draining the pipe so mpv never blocks on
  /// it; then drop it. Never throws.
  void _parkTap(String cameraId) {
    final tap = _levelTaps[cameraId];
    if (tap == null) return;
    final now = DateTime.now();
    final since = _tapNotLiveSince.putIfAbsent(cameraId, () => now);
    if (now.difference(since) < _tapNotLiveGrace) {
      tap.sample();
      return;
    }
    _tapNotLiveSince.remove(cameraId);
    if (tap.hasDelivered) _lastTapAttempt.remove(cameraId);
    _disposeTap(cameraId, 'camera not live');
  }

  Future<String?> _tryGetProperty(NativePlayer np, String name) async {
    try {
      final v = await np.getProperty(name);
      return v.isEmpty ? null : v;
    } catch (_) {
      return null;
    }
  }

  /// Apply all mpv tuning properties. Idempotent; safe to call before every
  /// open() — hedges against Pitfall 3 (RESEARCH §Pitfall 3) where mpv
  /// properties may reset across player.open() on some builds.
  ///
  /// Two layers of buffering exist and must not be confused:
  /// - the demuxer packet cache (`cache=yes`, bounded by `demuxer-max-bytes`;
  ///   with the cache on, `demuxer-readahead-secs` is ignored per the mpv
  ///   manual — `cache-secs` wins). For a live stream it holds exactly the
  ///   backlog between the live edge and the decoder, so it is what the
  ///   DriftWatchdog measures and trims.
  /// - the audio output buffer (`audio-buffer`, decoded samples in front of
  ///   the device). The user's "Audio buffer" slider; 0 crackles.
  ///
  /// The stream mode decides what mpv does with the packet cache:
  /// - realtime: never pause on underrun (`cache-pause=no`, a dropout beats a
  ///   pause), no start-up prebuffer, lavf `nobuffer` to shrink the probe
  ///   backlog. The watchdog trims the cache to ~0.2 s.
  /// - buffered: mpv's native jitter buffer — prebuffer
  ///   `bufferedDelaySeconds` before the first sample (`cache-pause-initial`)
  ///   and rebuffer to the same depth after an underrun (`cache-pause-wait`).
  ///   The watchdog trims anything that grows beyond that depth.
  ///
  /// The PCM level tap ([PcmLevelTap]) passes `forTap: true` and always gets
  /// the realtime tuning: it feeds a meter, not the parent's ears, and a
  /// buffered-mode prebuffer or rebuffer pause would only stall the meter
  /// and trip the tap's own no-data deadlines for nothing.
  Future<void> _applyPlaybackTuning(
    NativePlayer nativePlayer, {
    bool forTap = false,
    bool soundOnly = false,
    bool pictureOnly = false,
    bool fromPhone = false,
  }) async {
    final settings = ref.read(settingsProvider);
    final buffered = !forTap && settings.streamMode == StreamMode.buffered;
    // TCP transport for reliable delivery over LAN. `nobuffer` (from mpv's
    // own low-latency profile) stops lavf from holding packets during probe.
    await nativePlayer.setProperty(
      'demuxer-lavf-o',
      [
        'rtsp_transport=tcp',
        if (!buffered) 'fflags=+nobuffer',
        // With vid=no the picture is not decoded, but still sent. This does
        // not even ask for it.
        if (soundOnly) 'allowed_media_types=audio',
        if (pictureOnly) 'allowed_media_types=video',
      ].join(','),
    );
    // The stream describes its sound itself (that of a phone in the header of
    // its WAV); looking for more costs seconds
    // of silence with every (re)connect. Both are the defaults otherwise, as
    // a player is used again.
    await nativePlayer.setProperty(
        'demuxer-lavf-analyzeduration',
        soundOnly || fromPhone
            ? '0.1'
            : pictureOnly
                ? '1'
                : '0');
    await nativePlayer.setProperty(
        'demuxer-lavf-probe-info',
        soundOnly || fromPhone ? 'nostreams' : 'auto');
    await nativePlayer.setProperty('cache', 'yes');
    // media_kit turns cache-on-disk on for every player; a live stream must
    // never be spooled to flash all night.
    await nativePlayer.setProperty('cache-on-disk', 'no');
    // Generous byte cap so a backlog stays *visible* in the demuxer cache
    // (where the watchdog can measure and trim it) instead of backing up
    // into the TCP socket where nothing can see it. Live data only ever
    // accumulates as fast as the stream falls behind, so this is a ceiling,
    // not a target — a few minutes of AAC or a few seconds of peer PCM.
    await nativePlayer.setProperty('demuxer-max-bytes', '8MiB');
    // No back-buffer: already-played packets are only useful for seeking
    // backwards, which a live monitor never does.
    await nativePlayer.setProperty('demuxer-max-back-bytes', '0');
    if (buffered) {
      final delay = settings.bufferedDelaySeconds.toStringAsFixed(2);
      await nativePlayer.setProperty('cache-pause', 'yes');
      await nativePlayer.setProperty('cache-pause-initial', 'yes');
      await nativePlayer.setProperty('cache-pause-wait', delay);
    } else {
      await nativePlayer.setProperty('cache-pause', 'no');
      await nativePlayer.setProperty('cache-pause-initial', 'no');
    }
    // A (re)opened player always starts at 1x; the watchdog owns speed
    // from here on. Pitch correction on so a catch-up is a tempo change,
    // not a chipmunk.
    await nativePlayer.setProperty('audio-pitch-correction', 'yes');
    await nativePlayer.setProperty('speed', '1.0');
    // Keep audio output buffer small but nonzero for smooth playback.
    await nativePlayer.setProperty(
        'audio-buffer', settings.audioBufferSeconds.toString());
  }

  /// Supervisor's onAttempt: actually reconnect the media_kit Player.
  /// Reuses the same Player instance (RESEARCH §Section 2 Pattern 1).
  /// Wraps open() in a 15s timeout — mpv network-timeout is broken for RTSP.
  Future<void> _performReconnectOpen(String cameraId) async {
    final player = _players[cameraId];
    if (player == null) {
      throw StateError('No player for $cameraId');
    }
    final current = state.value;
    final idx = _cameraIndex(cameraId);
    if (current == null || idx < 0) {
      throw StateError('No camera state for $cameraId');
    }
    var cam = current.cameras[idx];
    // A paired phone that dropped may have come back on a new address —
    // re-resolve it before rebuilding candidates (bounded, never throws).
    if (cam.isPeer) {
      cam = await _refreshPeerCandidates(cameraId, cam);
      // Its last address would only cost seconds until that times out, while
      // the phone may turn up at another one: a VPN needs a moment to find a
      // new way after the Wi-Fi is gone.
      if (_absentPhones.contains(cameraId)) {
        throw StateError('${cam.cameraName} does not answer anywhere');
      }
    }
    // Rebuild the ordered [local, remote] candidate list instead of blindly
    // retrying activeStreamUrl. Local comes first so recovery re-prefers the LAN stream when the parent is back home,
    // even if the session had fallen back to the remote URL.
    final candidates = _candidatesFor(cam, cam.activeQuality);
    if (candidates.isEmpty) {
      throw StateError('No active stream URL for $cameraId');
    }

    // A retry timer can fire while a previous (long) candidate loop is still
    // running — bail out and let the supervisor reschedule with backoff
    // instead of running two stop+reopen cycles against the same player.
    if (!_openingCameras.add(cameraId)) {
      throw StateError('open already in progress for $cameraId');
    }
    try {
      await _performReconnectOpenLocked(cameraId, player, candidates);
    } finally {
      _openingCameras.remove(cameraId);
    }
  }

  Future<void> _performReconnectOpenLocked(
    String cameraId,
    Player player,
    List<StreamCandidate> candidates,
  ) async {
    final nativePlayer = player.platform as NativePlayer;
    appLog('RECONNECT',
        '$cameraId: stop + reopen (${candidates.length} candidate(s), '
        'sound only=${_soundOnlyFor(cameraId, candidates.first.url)})');
    try {
      await player.stop();
    } catch (e) {
      appLog('RECONNECT', '$cameraId: stop() failed (continuing): $e');
    }
    await Future.delayed(const Duration(milliseconds: 200));

    // Re-apply tuning properties — hedge against Pitfall 3 (property reset).
    try {
      await _applyPlaybackTuning(nativePlayer,
          soundOnly: _soundOnlyFor(cameraId, candidates.first.url),
          fromPhone: isPeerStreamUrl(candidates.first.url));
      await nativePlayer.setProperty('vid', 'no');
    } catch (e) {
      appLog('RECONNECT', '$cameraId: tuning re-apply failed (continuing): $e');
    }

    // Try each candidate with a per-candidate 15s open timeout — mpv
    // network-timeout is broken for RTSP. Throws only when ALL candidates
    // fail, so the ReconnectSupervisor reschedules exactly as before.
    final StreamCandidate winner;
    try {
      winner = await _openFirstCandidate(
          player, cameraId, candidates, _reconnectOpenTimeout);
      _noteOpened(cameraId, true);
    } catch (_) {
      _noteOpened(cameraId, false);
      rethrow;
    }

    // A phone camera's status endpoint follows its stream URL.
    if (isPeerStreamUrl(winner.url)) {
      try {
        _peerLevels.start(cameraId, peerStatusUrlFromStream(winner.url),
              slow: isLeanPeerUrl(winner.url));
      } catch (e) {
        appLog('RECONNECT', '$cameraId: level poller restart failed: $e');
      }
    }

    // Record which URL actually connected so the UI and the next reconnect
    // cycle see the truth. Defensive: a state hiccup here must not fail an
    // otherwise-successful reconnect.
    try {
      final afterState = state.value;
      final afterIdx = _cameraIndex(cameraId);
      if (afterState != null && afterIdx >= 0) {
        state = AsyncData(afterState.copyWithCamera(
          afterIdx,
          afterState.cameras[afterIdx].copyWith(activeStreamUrl: winner.url),
        ));
      }
    } catch (e) {
      appLog('RECONNECT',
          '$cameraId: activeStreamUrl update failed (non-fatal): $e');
    }
  }

  /// Finds out where a paired phone is now. Returns the camera with the URL to
  /// open: at the address that answered (which is saved when it is another
  /// one), in the small format when one of the two phones pays for the data.
  /// Never throws.
  Future<ProtectCamera> _refreshPeerCamera(ProtectCamera camera) async {
    try {
      final (sighting, _) = await (
        ref.read(peerAddressResolverProvider)(camera),
        _connectivityListener.look(),
      ).wait;
      if (sighting == null) {
        _absentPhones.add(camera.id);
      } else {
        _absentPhones.remove(camera.id);
      }
      final known = camera.rtspsStreamUrls['stream'];
      final url = sighting?.url ?? known;
      if (url == null || url.isEmpty) return camera;
      if (url != known) {
        try {
          await ref
              .read(cameraNotifierProvider.notifier)
              .updatePeerCameraUrl(camera.id, url);
        } catch (e) {
          appLog('PEER', 'persisting new address for ${camera.id} failed: $e');
        }
      }
      final lean = _connectivityListener.onMobileData ||
          (sighting?.onMobileData ?? _peerLevels.isOnMobileData(camera.id));
      if (lean) {
        appLog('PEER', '${camera.name ?? camera.id}: small format, as '
            '${_connectivityListener.onMobileData ? 'this' : 'the other'} '
            'phone is on mobile data');
      }
      return camera.copyWith(
          rtspsStreamUrls: {'stream': peerUrlInFormat(url, lean: lean)});
    } catch (e) {
      _absentPhones.remove(camera.id);
      appLog('PEER', 'address refresh for ${camera.id} failed (keeping): $e');
      return camera;
    }
  }

  /// Paired phones that answered nowhere when they were last looked for.
  final Set<String> _absentPhones = {};

  void _onPhoneTold(String cameraId, List<String> addresses, bool mobile) {
    try {
      unawaited(ref
          .read(cameraNotifierProvider.notifier)
          .updatePeerAddresses(cameraId, addresses)
          .catchError((Object e) =>
              appLog('PEER', 'Addresses of $cameraId not saved: $e')));
      if (mobile) _reopenLean(cameraId, 'phone_on_mobile_data');
    } catch (e) {
      appLog('PEER', '$cameraId: news from the phone ignored: $e');
    }
  }

  /// This phone left the Wi-Fi. The address a paired phone had there is most
  /// likely out of reach, and from now on every megabyte is paid for: open it
  /// anew, which finds the way through a VPN, instead of waiting until the
  /// silence is noticed.
  void _onMobileOnly() {
    for (final cam in state.value?.cameras ?? const <CameraAudioState>[]) {
      if (cam.isPeer) _reopenLean(cam.cameraId, 'mobile_data');
    }
  }

  /// Once for every stream: what is small already stays.
  void _reopenLean(String cameraId, String cause) {
    final idx = _cameraIndex(cameraId);
    if (idx < 0) return;
    final cam = state.value!.cameras[idx];
    if (cam.connectionStatus != CameraConnectionStatus.playing ||
        isLeanPeerUrl(cam.activeStreamUrl)) {
      return;
    }
    unawaited(_reconnectSupervisor
        .requestReconnect(cameraId, cause: cause, immediate: true)
        .catchError((Object e) =>
            appLog('PEER', '$cameraId: reopening failed (continuing): $e')));
  }

  /// Reconnect-time variant of [_refreshPeerCamera]: resolves via the
  /// camera list and writes the new URL into the live [CameraAudioState]
  /// so the candidate builder sees it. Never throws.
  Future<CameraAudioState> _refreshPeerCandidates(
      String cameraId, CameraAudioState cam) async {
    try {
      ProtectCamera? source;
      for (final c in ref.read(cameraNotifierProvider).value?.cameras ??
          const <ProtectCamera>[]) {
        if (c.id == cameraId) {
          source = c;
          break;
        }
      }
      if (source == null) return cam;
      final refreshed = await _refreshPeerCamera(source);
      final url = refreshed.rtspsStreamUrls['stream'];
      if (url == null || url == cam.availableQualities['stream']) return cam;
      final updated = cam.copyWith(
        availableQualities: {'stream': url},
        activeStreamUrl: url,
      );
      final current = state.value;
      final idx = _cameraIndex(cameraId);
      if (current != null && idx >= 0) {
        state = AsyncData(current.copyWithCamera(idx, updated));
      }
      return updated;
    } catch (e) {
      appLog('PEER', '$cameraId: candidate refresh failed (keeping): $e');
      return cam;
    }
  }

  /// Supervisor's onStatusChange: flip UI state.
  void _applyReconnectStatus(String cameraId, ReconnectStatus status) {
    if (_joiningCameras.contains(cameraId)) return;
    final current = state.value;
    if (current == null) return;
    final idx = _cameraIndex(cameraId);
    if (idx < 0) return;
    final cam = current.cameras[idx];
    final newStatus = status == ReconnectStatus.reconnecting
        ? CameraConnectionStatus.reconnecting
        : CameraConnectionStatus.playing;
    final isNowPlaying = status == ReconnectStatus.playing;
    state = AsyncData(current.copyWithCamera(
      idx,
      cam.copyWith(
        connectionStatus: newStatus,
        // On a successful reconnect, clear the level history and the level
        // so a stale pre-outage waveform doesn't misrepresent the fresh
        // stream. Passing null keeps the existing values for the
        // reconnecting case.
        levelHistory: isNowPlaying ? const <double>[] : null,
        audioLevel: isNowPlaying ? 0.0 : null,
        // A phone that dropped may have been unplugged or died: don't show
        // a pre-outage battery as if it were current. The next poll tick
        // after reconnect fills it in again.
        hostBattery: isNowPlaying ? null : cam.hostBattery,
      ),
    ));
    // RELY-03: a successful reconnect zeroes the watchdog so the next
    // zombie can fire fresh. Status `reconnecting` keeps counters running.
    if (status == ReconnectStatus.playing) {
      try {
        _zombieWatchdog.reset(cameraId);
      } catch (e) {
        appLog('ZOMBIE', 'reset error (non-fatal): $e');
      }
      try {
        _driftWatchdog.reset(cameraId);
      } catch (e) {
        appLog('DRIFT', 'reset error (non-fatal): $e');
      }
      // WR-03 fix: the new stream's audio-pts starts back near 0. The next
      // poll would otherwise compute a large negative ptsDelta against the
      // previous stream's PTS and miscount one tick of `silenceDuration`.
      _lastAudioPts.remove(cameraId);
      // A fresh stream gets a fresh noise-floor calibration and a fresh
      // tap (the URL may have changed and the old tap most likely died
      // with the outage anyway).
      _levelTrackers.remove(cameraId);
      _levelSources.remove(cameraId);
      _disposeTap(cameraId, 'stream reconnected');
      _lastTapAttempt.remove(cameraId);
    }
    // RELY-01 D-04: alert-timer lifecycle on supervisor-driven status changes.
    final cameraName = _findCameraName(cameraId) ?? cameraId;
    if (status == ReconnectStatus.playing) {
      _alertPolicy.clear(cameraId);
      LocalNotificationsManager.cancelAlert(cameraId);
    } else {
      appLog('NOTIF', 'Arming 5-min alert timer for $cameraName');
      _alertPolicy.armIfAbsent(cameraId);
    }
  }

  /// D-03 trigger c: WiFi dropped — record event only; supervisor will pick up
  /// player.stream.error within 30–60s naturally. Do NOT proactively reconnect
  /// while network is down — attempts would fail and waste battery.
  void _onWifiDropped() {
    appLog('CONN', 'WiFi dropped — recording event');
    try {
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: HealthEventType.wifiDropped,
          ));
    } catch (e) {
      appLog('CONN', 'Failed to record wifiDropped: $e');
    }
  }

  /// D-03 trigger c: WiFi reconnected — immediate retry for any non-playing
  /// camera. Bypasses backoff because the network just came back.
  void _onWifiReconnected() {
    appLog('CONN',
        'WiFi reconnected — triggering immediate reconnect for non-playing cameras');
    try {
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: HealthEventType.wifiReconnected,
          ));
    } catch (e) {
      appLog('CONN', 'Failed to record wifiReconnected: $e');
    }
    final current = state.value;
    if (current == null) return;
    for (final cam in current.cameras) {
      if (cam.connectionStatus != CameraConnectionStatus.playing) {
        try {
          _reconnectSupervisor.requestReconnect(
            cam.cameraId,
            cause: 'wifi_reconnect',
            immediate: true,
          );
        } catch (e) {
          appLog('CONN', 'wifi_reconnect requestReconnect failed: $e');
        }
      }
    }
  }

  /// Supervisor's onEvent: record to health summary stream.
  void _recordReconnectEvent(
    ReconnectEventType type,
    String cameraId,
    String? detail,
  ) {
    try {
      final cameraName = _findCameraName(cameraId) ?? cameraId;
      final evtType = type == ReconnectEventType.reconnectAttempt
          ? HealthEventType.reconnectAttempt
          : HealthEventType.reconnectSuccess;
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: evtType,
            cameraId: cameraId,
            cameraName: cameraName,
            detail: detail,
          ));
    } catch (e) {
      appLog('RECONNECT', 'Failed to record event: $e');
    }
  }

  String? _findCameraName(String cameraId) {
    final current = state.value;
    if (current == null) return null;
    for (final c in current.cameras) {
      if (c.cameraId == cameraId) return c.cameraName;
    }
    return null;
  }

  void setVolume(int cameraIndex, double volume) {
    final current = state.value;
    if (current == null) return;
    if (cameraIndex < 0 || cameraIndex >= current.cameras.length) return;

    final camState = current.cameras[cameraIndex];
    // Without a player yet the choice still counts: connecting applies it.
    _players[camState.cameraId]?.setVolume(camState.isMuted ? 0.0 : volume);
    appLog('AUDIO', '${camState.cameraName} volume=${volume.toStringAsFixed(0)}');

    state = AsyncData(
      current.copyWithCamera(
        cameraIndex,
        camState.copyWith(volume: volume, preMuteVolume: volume),
      ),
    );
    _saveMixState();
  }

  void toggleMute(int cameraIndex) {
    final current = state.value;
    if (current == null) return;
    if (cameraIndex < 0 || cameraIndex >= current.cameras.length) return;

    final camState = current.cameras[cameraIndex];
    final player = _players[camState.cameraId];

    if (camState.isMuted) {
      player?.setVolume(camState.preMuteVolume);
      appLog('AUDIO', '${camState.cameraName} unmuted (vol=${camState.preMuteVolume.toStringAsFixed(0)})');
      state = AsyncData(
        current.copyWithCamera(
          cameraIndex,
          camState.copyWith(isMuted: false),
        ),
      );
    } else {
      player?.setVolume(0.0);
      appLog('AUDIO', '${camState.cameraName} muted');
      state = AsyncData(
        current.copyWithCamera(
          cameraIndex,
          camState.copyWith(
            isMuted: true,
            preMuteVolume: camState.volume,
          ),
        ),
      );
    }
    _saveMixState();
  }

  /// Mute all cameras in a single atomic state update.
  void muteAll() {
    final current = state.value;
    if (current == null) return;
    var updated = current;
    for (int i = 0; i < updated.cameras.length; i++) {
      final cam = updated.cameras[i];
      if (!cam.isMuted) {
        _players[cam.cameraId]?.setVolume(0.0);
        updated = updated.copyWithCamera(i, cam.copyWith(
          isMuted: true,
          preMuteVolume: cam.volume,
        ));
      }
    }
    state = AsyncData(updated);
    appLog('AUDIO', 'All cameras muted');
    _saveMixState();
  }

  /// Unmute all cameras in a single atomic state update.
  void unmuteAll() {
    final current = state.value;
    if (current == null) return;
    var updated = current;
    for (int i = 0; i < updated.cameras.length; i++) {
      final cam = updated.cameras[i];
      if (cam.isMuted) {
        _players[cam.cameraId]?.setVolume(cam.preMuteVolume);
        updated = updated.copyWithCamera(i, cam.copyWith(isMuted: false));
      }
    }
    state = AsyncData(updated);
    appLog('AUDIO', 'All cameras unmuted');
    _saveMixState();
  }

  /// Whether all cameras are currently muted.
  bool get isAllMuted {
    final current = state.value;
    if (current == null || current.cameras.isEmpty) return false;
    return current.cameras.every((c) => c.isMuted);
  }

  /// The quality the picture of [cam] should have right now: what was chosen
  /// for it, or in Auto what the network has room for.
  String? _qualityFor(CameraAudioState cam) {
    final ladder = qualityLadder(cam.availableQualities.keys);
    if (ladder.isEmpty) return null;
    final settings = ref.read(settingsProvider);
    final chosen = settings.qualities[cam.cameraId];
    if (chosen != null && ladder.contains(chosen)) return chosen;
    if (settings.batterySaverMode || _connectivityListener.onMobileData) {
      return ladder.last;
    }
    final now = DateTime.now(), lost = _soundLostAt;
    return (_autoQualities[cam.cameraId] ??= AutoQuality(
      ladder,
      now: now,
      careful: isHeardFromOutside(cam) ||
          (lost != null && now.difference(lost) < _soundLostLately),
    ))
        .pick(now);
  }

  /// Where the picture of a room should come from right now. Its card says
  /// which quality that is. The sound stays where it is.
  @visibleForTesting
  String? pictureSource(String cameraId) {
    final idx = _cameraIndex(cameraId);
    if (idx < 0) return null;
    final cam = state.value!.cameras[idx];
    try {
      final quality = _qualityFor(cam);
      if (quality == null) return cam.activeStreamUrl;
      if (quality != cam.pictureQuality) {
        final chosen =
            ref.read(settingsProvider).qualities[cam.cameraId] == quality;
        appLog('PICTURE', '${cam.cameraName}: quality $quality'
            '${chosen ? '' : ' (auto)'}');
        _updateCamera(
            cam.cameraId,
            (c) => c.copyWith(
                pictureQuality: quality, errorMessage: c.errorMessage));
      }
      return pictureUrl(cam, quality);
    } catch (e) {
      appLog('PICTURE', '${cam.cameraName}: quality not picked: $e');
      return cam.activeStreamUrl;
    }
  }

  /// Switch the picture of a camera on or off. The sound does not notice.
  Future<void> setVideoEnabledForCamera(String cameraId, bool enabled) async {
    if (!enabled) {
      _disposePicture(cameraId);
      _updateCamera(
          cameraId,
          (c) => c.copyWith(
              pictureQuality: null, errorMessage: c.errorMessage));
      return;
    }
    if (_pictures.containsKey(cameraId)) return;
    final idx = _cameraIndex(cameraId);
    final cam = idx < 0 ? null : state.value?.cameras[idx];
    // Asked again once the room is live.
    if (cam == null || (cam.activeStreamUrl ?? '').isEmpty) return;
    _autoQualities[cameraId]?.resume(DateTime.now());
    final url = pictureSource(cameraId);
    if (url == null) return;
    appLog('PICTURE', '${cam.cameraName}: on');
    final picture = PictureStream(
      player: _createPlayer(),
      cameraName: cam.cameraName,
      url: url,
      tune: (np, {required pictureOnly}) => _applyPlaybackTuning(np,
          forTap: true, pictureOnly: pictureOnly),
      onLate: () => _autoQualities[cameraId]?.late(DateTime.now()),
      onStill: () => _autoQualities[cameraId]?.still(DateTime.now()),
    );
    _pictures[cameraId] = picture;
    await picture.open();
  }

  void _disposePicture(String cameraId) {
    final picture = _pictures.remove(cameraId);
    if (picture == null) return;
    appLog('PICTURE', '${picture.cameraName}: off');
    unawaited(picture.dispose());
  }

  void _disposeAllPictures() {
    for (final id in _pictures.keys.toList()) {
      _disposePicture(id);
    }
  }

  Future<void> stopMonitoring() async {
    appLog('AUDIO', 'Stopping monitoring');
    _levelPollTimer?.cancel();
    // RELY-01 D-04: tear down alerts BEFORE the supervisor so a pending
    // status flap can't re-arm a timer mid-teardown.
    final knownCameraIds =
        state.value?.cameras.map((c) => c.cameraId).toList() ?? const [];
    try { _alertPolicy.cancelAll(); } catch (e) {
      appLog('NOTIF', 'AlertPolicy.cancelAll threw during stopMonitoring: $e');
    }
    _volumeAlert.update(null);
    for (final id in knownCameraIds) {
      LocalNotificationsManager.cancelAlert(id);
    }
    try { _connectivityListener.cancel(); } catch (e) {
      appLog('CONN', 'connectivity cancel threw during stopMonitoring: $e');
    }
    try { _peerLevels.stopAll(); } catch (e) {
      appLog('PEER', 'level poller stopAll threw during stopMonitoring: $e');
    }
    // Cancel supervisor BEFORE disposing players (T-04-08 ordering).
    try { _reconnectSupervisor.cancelAll(); } catch (e) {
      appLog('RECONNECT', 'cancelAll threw during stopMonitoring: $e');
    }
    try { _zombieWatchdog.resetAll(); } catch (e) {
      appLog('ZOMBIE', 'resetAll threw during stopMonitoring: $e');
    }
    try { _driftWatchdog.resetAll(); } catch (e) {
      appLog('DRIFT', 'resetAll threw during stopMonitoring: $e');
    }
    _lastAudioPts.clear();
    _levelTrackers.clear();
    _levelSources.clear();
    _disposeAllTaps('monitoring stopped');
    _lastNotificationText = '';
    _lastNotificationTitle = '';
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    _disposeAllPictures();
    _autoQualities.clear();
    _soundLostAt = null;
    _wantsAllMedia.clear();
    _soundOnlyWorked.clear();
    _stallBreaker.resetAll();
    for (final player in _players.values) {
      await player.stop();
      await player.dispose();
    }
    _players.clear();
    state = const AsyncData(MonitoringState());
    appLog('AUDIO', 'All players stopped and disposed');

    // D-13: record monitoringStopped after teardown so it lands last in the list.
    try {
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: HealthEventType.monitoringStopped,
          ));
    } catch (e) {
      appLog('HEALTH', 'Failed to record monitoringStopped: $e');
    }

    // 260514-siv: finalize the persisted session. Awaits a synchronous flush
    // so the session is on disk before stopMonitoring returns (the user is
    // about to be routed to /cameras and might immediately re-open Sessions).
    try {
      await ref.read(sessionHistoryProvider.notifier).endCurrentSession();
    } catch (e) {
      appLog('SESSION', 'endCurrentSession from stopMonitoring failed: $e');
    }
  }

  /// Unified entry point for "the user wants monitoring fully stopped."
  ///
  /// Used by every stop path (inline Stop banner, media-notification Stop
  /// button, FGS notification Stop button, sign-out flow). Performs the
  /// full teardown that the in-process stopMonitoring() alone is not
  /// responsible for:
  ///   - delete the `was_monitoring` storage flag so the app doesn't try to
  ///     auto-resume on next launch
  ///   - clear AuthState.resumeMonitoring so UI predicates that OR it in
  ///     don't keep showing "monitoring active" after the user has stopped
  ///   - tear down players via stopMonitoring()
  ///   - stop the Android foreground service
  Future<void> stopMonitoringAndCleanup() async {
    // Preempt any settings-driven restart that hasn't started yet and signal
    // any in-flight restart to bail before it resurrects the streams. Without
    // this, a Stop click during a buffer/RTSP-driven restart leaves orphaned
    // players running with no banner left to stop them again.
    _settingsRestartDebounce?.cancel();
    _settingsRestartDebounce = null;
    _stops++;
    // A start in progress holds the queue as well: silence its rooms now.
    for (final id in _startingCameras.toList()) {
      unawaited(_releaseCamera(id, 'monitoring stopped'));
    }
    // A camera still connecting holds the lifecycle queue; abandon it so Stop
    // does not have to wait for its timeouts. It stays selected for next time.
    for (final id in _joiningCameras.toList()) {
      final current = state.value;
      if (current == null) break;
      state = AsyncData(current.copyWith(cameras: [
        for (final c in current.cameras)
          if (c.cameraId != id) c,
      ]));
      unawaited(_releaseCamera(id, 'monitoring stopped'));
    }
    return _runLifecycle(() async {
      try {
        await ref.read(storageProvider).delete('was_monitoring');
      } catch (e) {
        appLog('AUDIO', 'failed to delete was_monitoring (continuing): $e');
      }
      try {
        ref.read(authNotifierProvider.notifier).clearResumeFlag();
      } catch (e) {
        appLog('AUDIO', 'failed to clear resume flag (continuing): $e');
      }
      await stopMonitoring();
      try {
        await ForegroundServiceManager.stop();
      } catch (e) {
        appLog('AUDIO', 'failed to stop FGS (continuing): $e');
      }
      // Flip the MediaSession/audio_service notification to idle. Without this
      // the media notification ("Listening" with Pause/Stop controls)
      // keeps showing an active-looking state and re-surfaces when the app is
      // backgrounded — only the media notification's own Stop button called
      // setIdle() before, so stopping from the inline banner or the FGS
      // notification left it lingering. This is the shared stop path for every
      // entry point, so setting idle here covers all of them.
      try {
        final handler = await ref.read(audioHandlerProvider.future);
        handler.setIdle();
      } catch (e) {
        appLog('AUDIO_SERVICE',
            'failed to set media handler idle (continuing): $e');
      }
    });
  }

  /// Remove a single camera from the live mix without stopping the others.
  ///
  /// The card and the notification label go first; the player is disposed
  /// after, since that can take a moment. Drops the camera from the user's
  /// selected set and records a health event. If the removed camera was the
  /// last one, falls back to a full stop so the foreground service isn't left
  /// running with nothing to play.
  Future<void> removeCamera(String cameraId) async {
    final current = state.value;
    if (current == null) return;
    final idx = _cameraIndex(cameraId);
    if (idx < 0) return;
    final cam = current.cameras[idx];
    appLog('AUDIO', 'Removing camera ${cam.cameraName} ($cameraId) from mix');

    final remaining = [...current.cameras]..removeAt(idx);
    state = AsyncData(current.copyWith(cameras: remaining));
    // ignore: unawaited_futures
    _refreshNotification();

    // Drop from the user's selected set so on next start it stays out.
    _setSelected(cameraId, false);
    await _releaseCamera(cameraId, 'camera removed');

    try {
      ref.read(healthEventsProvider.notifier).record(HealthEvent(
            timestamp: DateTime.now(),
            type: HealthEventType.monitoringStopped,
            cameraId: cameraId,
            cameraName: cam.cameraName,
            detail: 'removed from mix',
          ));
    } catch (_) {}

    // If that was the last camera, fall back to a full stop so the FGS
    // isn't left running with no audio. Read the state again: another camera
    // may have been added while the player was being disposed.
    if (state.value?.cameras.isEmpty ?? true) {
      appLog('AUDIO', 'Last camera removed — performing full stop');
      await stopMonitoringAndCleanup();
    }
  }

  /// Stop everything that runs on [cameraId]'s behalf: supervisor, watchdogs,
  /// alert, pollers, meter and player. Safe when some or all of it was never
  /// started. Never throws.
  Future<void> _releaseCamera(String cameraId, String reason) async {
    // Supervisor and watchdogs first so they don't fire on a disposed player.
    try { _reconnectSupervisor.cancel(cameraId); } catch (_) {}
    try { _zombieWatchdog.reset(cameraId); } catch (_) {}
    try { _driftWatchdog.reset(cameraId); } catch (_) {}
    try { _alertPolicy.clear(cameraId); } catch (_) {}
    try { _peerLevels.stop(cameraId); } catch (_) {}
    LocalNotificationsManager.cancelAlert(cameraId);

    final player = _players.remove(cameraId);
    _disposePicture(cameraId);
    _autoQualities.remove(cameraId);
    _wantsAllMedia.remove(cameraId);
    _soundOnlyWorked.remove(cameraId);
    _stallBreaker.reset(cameraId);
    _lastAudioPts.remove(cameraId);
    _levelTrackers.remove(cameraId);
    _levelSources.remove(cameraId);
    _disposeTap(cameraId, reason);
    // Added again later, the camera deserves a meter right away.
    _lastTapAttempt.remove(cameraId);
    _tapNotLiveSince.remove(cameraId);
    _tapNeedsFullProbe.remove(cameraId);
    if (player != null) {
      try {
        await player.stop();
        await player.dispose();
      } catch (e) {
        appLog('AUDIO', 'dispose for $cameraId threw (continuing): $e');
      }
    }
  }

  /// Put [cameraId] in or out of the persisted selection. `toggleCamera` only
  /// toggles, so it is called just when that changes something. Never throws.
  void _setSelected(String cameraId, bool selected) {
    try {
      final ids =
          ref.read(cameraNotifierProvider).value?.selectedIds ?? const {};
      if (ids.contains(cameraId) != selected) {
        ref.read(cameraNotifierProvider.notifier).toggleCamera(cameraId);
      }
    } catch (e) {
      appLog('AUDIO', 'updating selection of $cameraId failed (continuing): $e');
    }
  }

  /// Add a single camera to a LIVE mix without disturbing the running players.
  ///
  /// Inverse of [removeCamera]. The card appears at once in the `connecting`
  /// state (see [_insertJoiningCamera]) and only the connect itself, through
  /// the shared [_connectCard], waits its turn in [_runLifecycle] so it can
  /// never interleave with a stop or a settings-driven restart. It never calls
  /// stopMonitoring, so every already-running
  /// player keeps playing untouched (T-oj0-01).
  ///
  /// No-ops (with a log) when there is no live session, the camera is already
  /// in the mix, or the id can't be resolved from the camera list.
  Future<void> addCameraToSession(String cameraId,
      {bool videoPreview = false}) async {
    final shown = _insertJoiningCamera(cameraId);
    return _runLifecycle(() async {
      // Not shown yet: a restart was in flight when the user tapped. Try again
      // now that it is done. Shown but gone: removed or stopped while queued.
      final camera = shown == null
          ? _insertJoiningCamera(cameraId)
          : _cameraIndex(cameraId) >= 0
              ? shown
              : null;
      if (camera == null) return;
      final idx = _cameraIndex(cameraId);
      if (_players.containsKey(cameraId) ||
          state.value?.cameras[idx].connectionStatus !=
              CameraConnectionStatus.connecting) {
        // A restart queued ahead of us already started it.
        return;
      }

      // Same source as startMonitoring's full-list restore; a failure here
      // must not keep the stream from starting.
      try {
        final mix = (await _loadMixState())[cameraId];
        _updateCamera(cameraId, (c) => _withMix(c, mix));
      } catch (e) {
        appLog('AUDIO',
            'addCameraToSession: mix restore failed (continuing): $e');
      }

      appLog('AUDIO', 'Adding camera ${camera.name ?? cameraId} to live mix');
      if (!await _connectCard(camera, videoPreview: videoPreview)) return;

      // Health event + notification refresh, mirroring startMonitoring.
      // Defensive: never let these tear down the running stream.
      try {
        ref.read(healthEventsProvider.notifier).record(HealthEvent(
              timestamp: DateTime.now(),
              type: HealthEventType.streamStarted,
              cameraId: cameraId,
              cameraName: camera.name ?? 'Camera',
              detail: 'added to mix',
            ));
      } catch (e) {
        appLog('HEALTH',
            'addCameraToSession: failed to record streamStarted: $e');
      }
      await _refreshNotification();
    });
  }

  /// Connects [camera], whose card is on screen already, and puts the result
  /// on that card. False when it was removed or the session stopped meanwhile;
  /// then its player is gone as well.
  Future<bool> _connectCard(ProtectCamera camera,
      {required bool videoPreview}) async {
    final id = camera.id;
    _joiningCameras.add(id);
    final CameraAudioState connected;
    try {
      connected = await connectCamera(camera, videoPreview: videoPreview);
    } finally {
      _joiningCameras.remove(id);
    }
    if (_cameraIndex(id) < 0) {
      appLog('AUDIO', '$id left the mix while connecting — releasing');
      await _releaseCamera(id, 'removed while connecting');
      return false;
    }
    // Volume and mute belong to the card the user has been looking at.
    _updateCamera(id, (c) {
      _players[id]?.setVolume(c.effectiveVolume);
      return connected.copyWith(
        errorMessage: connected.errorMessage,
        volume: c.volume,
        preMuteVolume: c.preMuteVolume,
        isMuted: c.isMuted,
      );
    });
    return true;
  }

  /// [cam] with the volume and mute it had last time, if any were stored.
  static CameraAudioState _withMix(
      CameraAudioState cam, Map<String, dynamic>? mix) {
    if (mix == null) return cam;
    try {
      final volume = (mix['volume'] as num?)?.toDouble() ?? 100.0;
      return cam.copyWith(
        volume: volume,
        preMuteVolume: volume,
        isMuted: mix['muted'] as bool? ?? false,
      );
    } catch (e) {
      appLog('AUDIO', '${cam.cameraName}: stored volume not used: $e');
      return cam;
    }
  }

  /// Show [cameraId] in the live mix as `connecting`, before anything has been
  /// opened, and record it as part of the session: selection, session history
  /// and notification label. Synchronous up to the card, so the tap that adds
  /// a camera is answered in the same frame. Returns the camera, or null when
  /// there is nothing to add. Never throws.
  ProtectCamera? _insertJoiningCamera(String cameraId) {
    final current = state.value;
    if (current == null || current.cameras.isEmpty) {
      // A fresh start is the correct path, not an add.
      appLog('AUDIO',
          'addCameraToSession: no live session — ignoring $cameraId');
      return null;
    }
    if (current.cameras.any((c) => c.cameraId == cameraId)) {
      appLog('AUDIO',
          'addCameraToSession: $cameraId already in the mix — ignoring');
      return null;
    }
    // Resolve the camera from the (already-trusted) loaded camera list.
    ProtectCamera? camera;
    for (final c in ref.read(cameraNotifierProvider).value?.cameras ??
        const <ProtectCamera>[]) {
      if (c.id == cameraId) {
        camera = c;
        break;
      }
    }
    if (camera == null) {
      appLog('AUDIO',
          'addCameraToSession: no camera with id $cameraId — ignoring');
      return null;
    }

    final name = camera.name ?? 'Camera';
    state = AsyncData(current.copyWith(cameras: [
      ...current.cameras,
      CameraAudioState.joining(camera),
    ]));
    _setSelected(cameraId, true);
    try {
      ref
          .read(sessionHistoryProvider.notifier)
          .addCamera((id: cameraId, name: name));
    } catch (e) {
      appLog('SESSION', 'addCamera failed (continuing): $e');
    }
    // ignore: unawaited_futures
    _refreshNotification();
    return camera;
  }

  /// Apply [update] to [cameraId]'s entry in the latest state, if it is there.
  void _updateCamera(
      String cameraId, CameraAudioState Function(CameraAudioState) update) {
    final current = state.value;
    final idx = _cameraIndex(cameraId);
    if (current == null || idx < 0) return;
    state =
        AsyncData(current.copyWithCamera(idx, update(current.cameras[idx])));
  }

  /// Save per-camera volume/mute to secure storage.
  void _saveMixState() {
    final current = state.value;
    if (current == null) return;
    final map = <String, Map<String, dynamic>>{};
    for (final cam in current.cameras) {
      map[cam.cameraId] = {
        'volume': cam.volume,
        'muted': cam.isMuted,
      };
    }
    try {
      ref.read(storageProvider).write('mix_state', jsonEncode(map));
    } catch (_) {}
  }

  /// Load per-camera volume/mute from secure storage.
  Future<Map<String, Map<String, dynamic>>> _loadMixState() async {
    try {
      final raw = await ref.read(storageProvider).read('mix_state');
      if (raw == null) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v as Map<String, dynamic>));
    } catch (_) {
      return {};
    }
  }
}

/// The cameras in [all] that are not already represented in [inSession] — i.e.
/// the set a live-session "add camera" picker should offer. Pure and free of
/// native/platform dependencies so the UI can render it and it can be
/// unit-tested directly (the notifier methods that open streams cannot).
List<ProtectCamera> addableCameras(
  List<ProtectCamera> all,
  List<CameraAudioState> inSession,
) =>
    all.where((c) => !inSession.any((s) => s.cameraId == c.id)).toList();

/// [latest] with this poll pass's readings applied. Only the meter fields come
/// from [polled]; everything else — which cameras there are, their volume and
/// their connection status — is whatever it is now, because it may have
/// changed while the pass was reading. A camera that is no longer live keeps
/// its state: the reading describes a stream that has since dropped.
MonitoringState mergePolledLevels(
  MonitoringState latest,
  Map<String, CameraAudioState> polled,
) =>
    latest.copyWith(cameras: [
      for (final cam in latest.cameras)
        if (cam.isLive && polled[cam.cameraId] != null)
          cam.copyWith(
            errorMessage: cam.errorMessage,
            audioLevel: polled[cam.cameraId]!.audioLevel,
            levelSource: polled[cam.cameraId]!.levelSource,
            levelDb: polled[cam.cameraId]!.levelDb,
            silenceDuration: polled[cam.cameraId]!.silenceDuration,
            streamInfo: polled[cam.cameraId]!.streamInfo,
            levelHistory: polled[cam.cameraId]!.levelHistory,
            levelSamples: polled[cam.cameraId]!.levelSamples,
            hostBattery: polled[cam.cameraId]!.hostBattery,
          )
        else
          cam,
    ]);
