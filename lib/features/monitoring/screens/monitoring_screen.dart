import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/foreground_service.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/status_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_ordering.dart';
import '../../cameras/models/camera_sort.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../cameras/widgets/camera_sort_sheet.dart';
import '../../cameras/widgets/camera_source_badge.dart';
import '../../peer/helpers/peer_urls.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/widgets/toy_monitor.dart';
import '../helpers/session_status.dart';
import '../helpers/uptime_format.dart';
import '../models/player_state.dart';
import '../providers/audio_player_provider.dart';
import '../providers/session_history_provider.dart';
import '../services/audio_handler.dart';
import '../widgets/camera_audio_card.dart';

/// Width at which we switch the idle picker from list to grid layout.
const double _kWideLayoutBreakpoint = 600;

/// Lays out [count] items in as many columns as fit at `targetMax` per item,
/// without letting any item shrink below `floor`. Returns the resulting
/// column count and the per-item width.
({int cols, double itemWidth}) _fluidGrid({
  required double available,
  required double targetMax,
  required double floor,
  required double spacing,
}) {
  if (available <= 0) return (cols: 1, itemWidth: math.max(0, available));
  int cols =
      math.max(1, ((available + spacing) / (targetMax + spacing)).ceil());
  double itemWidth = (available - (cols - 1) * spacing) / cols;
  // Don't let items collapse below the minimum usable width.
  while (cols > 1 && itemWidth < floor) {
    cols--;
    itemWidth = (available - (cols - 1) * spacing) / cols;
  }
  return (cols: cols, itemWidth: itemWidth);
}

class MonitoringScreen extends ConsumerStatefulWidget {
  const MonitoringScreen({super.key});

  @override
  ConsumerState<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends ConsumerState<MonitoringScreen>
    with WidgetsBindingObserver {
  /// Global video toggle.
  bool _globalVideo = false;

  /// Whether to show extra per-camera debug detail (replaces the old global
  /// debug-mode setting — this lives per-screen-session only).
  bool _showDetails = false;

  /// Per-camera video overrides. If absent, follows _globalVideo.
  final Map<String, bool> _perCameraVideo = {};

  bool _videoSuspendedByLifecycle = false;
  bool _disposed = false;

  /// Cameras that were streaming at the last change of the session.
  Set<String> _streaming = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_maybeAutoResume);
  }

  /// Only auto-start monitoring on mount if the auth layer signals that the
  /// previous session should be resumed (was_monitoring=true on disk). The
  /// idle Monitor tab is now a first-class state where the user explicitly
  /// taps Start — we don't want every tab switch back to Monitor to silently
  /// reconnect streams.
  Future<void> _maybeAutoResume() async {
    // Notification + battery permissions — fine to request on every mount,
    // they're idempotent on the platform side. Skip entirely on non-Android
    // platforms (Windows desktop, etc.) since FlutterForegroundTask has no
    // implementation there. Per CLAUDE.md "Defensive error handling":
    // wrap in try/catch even inside the platform guard.
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final notifPerm =
            await FlutterForegroundTask.checkNotificationPermission();
        if (notifPerm != NotificationPermission.granted) {
          appLog('FGS', 'Requesting notification permission');
          await FlutterForegroundTask.requestNotificationPermission();
        }
        if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
          appLog('FGS', 'Requesting battery optimization exemption');
          await FlutterForegroundTask.requestIgnoreBatteryOptimization();
        }
      } catch (e) {
        appLog('FGS', 'Permission request failed (continuing): $e');
      }
    }

    final resume = ref.read(authNotifierProvider).value?.resumeMonitoring ?? false;
    if (!resume) {
      appLog('UI', 'Monitor tab mounted with no resume flag — staying idle');
      return;
    }
    await _startMonitoringFlow();
  }

  /// Begin monitoring with the current camera selection. Used by both
  /// the explicit Start button and the auto-resume path.
  Future<void> _startMonitoringFlow() async {
    // A new session starts without pictures, however the last one ended. Not
    // when the session empties: a settings change restarts it that way, and
    // then the pictures come back.
    if (_isToy) {
      _globalVideo = false;
      _perCameraVideo.clear();
    }
    await ref.read(audioPlayerProvider.notifier).startMonitoring();
    final monState = ref.read(audioPlayerProvider).value;
    if (monState != null && monState.cameras.isNotEmpty) {
      final names = monState.cameras.map((c) => c.cameraName).toList();
      // Seed both notifications with the health we already know: a camera that
      // failed to open must not spend its first second labelled "Listening".
      // Subsequent transitions are pushed by the notifier's own refresh.
      final title =
          sessionNotificationTitle(sessionStatusOf(monState.cameras));
      await ForegroundServiceManager.start(names, title: title);
      await ref.read(storageProvider).write('was_monitoring', 'true');
      try {
        final handler = await ref.read(audioHandlerProvider.future);
        handler.setCameraNames(names);
        handler.setStatusTitle(title);
        handler.setPlaying();
      } catch (e) {
        appLog('AUDIO_SERVICE', 'Failed to init audio handler: $e');
      }
    } else if ((ref.read(cameraNotifierProvider).value?.selectedCameras ?? [])
        .isEmpty) {
      // Nothing to start: resume with a lost or empty camera selection.
      // startMonitoring() bails out, so drop the resume signal too; otherwise
      // the screen shows "Connecting…" forever and the next launch retries.
      // Only for an empty selection: a start that failed for another reason
      // (console unreachable at boot) must keep resuming.
      appLog('UI', 'No cameras selected — clearing resume state');
      try {
        ref.read(authNotifierProvider.notifier).clearResumeFlag();
        await ref.read(storageProvider).delete('was_monitoring');
      } catch (e) {
        appLog('UI', 'failed to clear resume state (continuing): $e');
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    appLog('UI', 'MonitoringScreen disposing');
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _isVideoOn(String cameraId) =>
      _perCameraVideo[cameraId] ?? _globalVideo;

  bool get _anyVideoOn =>
      _globalVideo || _perCameraVideo.values.any((v) => v);

  bool get _isToy => ref.read(settingsProvider).look == AppLook.toy;

  List<CameraAudioState> get _cameras =>
      ref.read(audioPlayerProvider).value?.cameras ?? const [];

  /// Cameras whose picture is on in the Playful look. A paired phone has none.
  Set<String> _picturesOf(List<CameraAudioState> cameras) => {
        for (final c in cameras)
          if (!c.isPeer && _isVideoOn(c.cameraId)) c.cameraId,
      };

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    try {
      final notifier = ref.read(audioPlayerProvider.notifier);
      if (state == AppLifecycleState.inactive ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused) {
        if (_anyVideoOn) {
          appLog('LIFECYCLE', 'App backgrounded — disabling video preview (D-06)');
          final already = _videoSuspendedByLifecycle;
          _videoSuspendedByLifecycle = true;
          if (_isToy) {
            // The way out and the way back both pass through several states.
            if (already) return;
            for (final id in _picturesOf(_cameras)) {
              _applyVideo(id, false);
            }
          } else {
            notifier.setVideoEnabled(false);
          }
        }
      } else if (state == AppLifecycleState.resumed) {
        if (_videoSuspendedByLifecycle) {
          appLog('LIFECYCLE', 'App resumed — re-enabling video preview (D-06)');
          _videoSuspendedByLifecycle = false;
          _restoreVideoState();
        }
      }
    } catch (e) {
      appLog('LIFECYCLE', 'Error toggling video on lifecycle change: $e');
    }
  }

  void _restoreVideoState() {
    final notifier = ref.read(audioPlayerProvider.notifier);
    if (_isToy) {
      for (final id in _picturesOf(_cameras)) {
        _applyVideo(id, true);
      }
      return;
    }
    for (final cam in _cameras) {
      notifier.setVideoEnabledForCamera(cam.cameraId, _isVideoOn(cam.cameraId));
    }
  }

  /// Switch one camera's video decoding. A failure costs the picture, never
  /// the sound.
  Future<void> _applyVideo(String cameraId, bool on) async {
    try {
      await ref
          .read(audioPlayerProvider.notifier)
          .setVideoEnabledForCamera(cameraId, on);
    } catch (e) {
      appLog('UI', 'Video ${on ? "on" : "off"} failed for $cameraId: $e');
    }
  }

  /// Keeps the picture choices in step with the cameras in the session.
  void _onSession(MonitoringState? session) {
    final cameras = session?.cameras ?? const <CameraAudioState>[];
    // Compared with the session itself, because a room can be removed from
    // other places than this screen. Empty is also what a restart passes
    // through; see [_startMonitoringFlow].
    if (cameras.isNotEmpty) {
      final ids = {for (final c in cameras) c.cameraId};
      _perCameraVideo.removeWhere((id, _) => !ids.contains(id));
    }
    final streaming = {
      for (final c in cameras)
        if (c.isLive) c.cameraId,
    };
    final fresh = streaming.difference(_streaming);
    _streaming = streaming;
    if (!_isToy) return;
    // A new player knows nothing of a choice made before it existed: after a
    // restart, or while the camera was still connecting.
    for (final c in cameras) {
      if (c.isPeer || !fresh.contains(c.cameraId)) continue;
      final on = _isVideoOn(c.cameraId);
      if (on || _perCameraVideo.containsKey(c.cameraId)) {
        _applyVideo(c.cameraId, on && !_videoSuspendedByLifecycle);
      }
    }
  }

  /// Show exactly the pictures of [wanted] (Playful). Only cameras that change
  /// are touched.
  void _setPictures(Set<String> wanted) {
    final cameras = _cameras;
    final before = _picturesOf(cameras);
    setState(() {
      for (final c in cameras) {
        _perCameraVideo[c.cameraId] = !c.isPeer && wanted.contains(c.cameraId);
      }
      // From here on every camera has its own choice, and an added one starts
      // without a picture.
      _globalVideo = false;
    });
    final after = _picturesOf(cameras);
    appLog('UI', 'Pictures: ${after.length} of ${cameras.length}');
    for (final id in before.difference(after)) {
      _applyVideo(id, false);
    }
    for (final id in after.difference(before)) {
      _applyVideo(id, true);
    }
  }

  Widget? _picture(String cameraId) {
    try {
      final controller =
          ref.read(audioPlayerProvider.notifier).getVideoController(cameraId);
      // See-through until the first frame, so what is behind it can say that
      // the picture is on its way.
      return controller == null
          ? null
          : cameraVideo(controller, fill: Colors.transparent);
    } catch (e) {
      appLog('UI', 'No picture for $cameraId: $e');
      return null;
    }
  }

  void _toggleGlobalVideo() {
    final notifier = ref.read(audioPlayerProvider.notifier);
    setState(() {
      _globalVideo = !_globalVideo;
      _perCameraVideo.clear();
    });
    appLog('UI', 'Global video ${_globalVideo ? "on" : "off"}');
    notifier.setVideoEnabled(_globalVideo);
  }

  void _toggleCameraVideo(String cameraId) {
    final notifier = ref.read(audioPlayerProvider.notifier);
    setState(() {
      final current = _isVideoOn(cameraId);
      _perCameraVideo[cameraId] = !current;
    });
    appLog('UI', 'Camera $cameraId video ${_isVideoOn(cameraId) ? "on" : "off"}');
    notifier.setVideoEnabledForCamera(cameraId, _isVideoOn(cameraId));
  }

  Future<void> _onStopPressed() async {
    await ref.read(audioPlayerProvider.notifier).stopMonitoringAndCleanup();
    // Intentionally no navigation — the Monitor tab now handles the idle
    // state (camera picker) so the user can pick + restart without leaving.
  }

  Future<void> _onRemoveCamera(String cameraId) async {
    // Forgotten first: closing the player takes a moment, and the camera may
    // be added again meanwhile.
    _perCameraVideo.remove(cameraId);
    await ref.read(audioPlayerProvider.notifier).removeCamera(cameraId);
    if (mounted) setState(() {});
  }

  Future<void> _onAddCamera(String cameraId) async {
    await ref
        .read(audioPlayerProvider.notifier)
        .addCameraToSession(cameraId, videoPreview: _isVideoOn(cameraId));
    if (!mounted) return;
    // The app may have gone to the background while the camera connected.
    if (_videoSuspendedByLifecycle && _isVideoOn(cameraId)) {
      await _applyVideo(cameraId, false);
    }
    if (mounted) setState(() {});
  }

  /// Open a picker of cameras that exist but aren't in the mix yet, and add
  /// the chosen one to the LIVE session (never restarts the others).
  void _openAddPicker() {
    final cameraState = ref.read(cameraNotifierProvider).value;
    final addable = addableCameras(ref.read(orderedCamerasProvider), _cameras);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => _AddCameraSheet(
        cameras: addable,
        showSource: cameraState?.hasMixedSources ?? false,
        onPick: (id) {
          Navigator.of(sheetContext).pop();
          _onAddCamera(id);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(audioPlayerProvider, (_, next) {
      try {
        _onSession(next.value);
      } catch (e) {
        appLog('UI', 'Pictures out of step with the session: $e');
      }
    });
    final monitoringState = ref.watch(audioPlayerProvider);
    final sessionHistory = ref.watch(sessionHistoryProvider).value;
    final authState = ref.watch(authNotifierProvider).value;
    final hasCurrentSession = sessionHistory?.current != null ||
        (authState?.resumeMonitoring ?? false);
    final isToy = ref.watch(settingsProvider.select((s) => s.look)) ==
        AppLook.toy;

    if (hasCurrentSession && isToy) {
      final cameras =
          monitoringState.value?.cameras ?? const <CameraAudioState>[];
      return _ToyScaffold(
        child: ToyMonitor(
          props: LiveDeskProps(
            cameras: cameras,
            status: resolveSessionStatus(monitoringState),
            pictures: _picturesOf(cameras),
            onPictures: _setPictures,
            onAddRoom: _openAddPicker,
            onStop: _onStopPressed,
            onRemoveRoom: _onRemoveCamera,
            picture: _picture,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Monitoring')),
      body: Column(
        children: [
          if (hasCurrentSession)
            _InlineStopBanner(
              status: resolveSessionStatus(monitoringState),
              onStop: _onStopPressed,
            ),
          Expanded(
            child: hasCurrentSession
                ? _LiveMonitoringView(
                    monitoringState: monitoringState,
                    globalVideo: _globalVideo,
                    showDetails: _showDetails,
                    onToggleGlobalVideo: _toggleGlobalVideo,
                    onToggleShowDetails: () =>
                        setState(() => _showDetails = !_showDetails),
                    isVideoOn: _isVideoOn,
                    onToggleCameraVideo: _toggleCameraVideo,
                    onRemoveCamera: _onRemoveCamera,
                    onAddCamera: _openAddPicker,
                  )
                : _IdleCameraPicker(onStart: _startMonitoringFlow),
          ),
        ],
      ),
    );
  }
}

/// The screen around the toy desk. Without an app bar nothing else tells the
/// system whether the status bar lies on a light or a dark ground.
class _ToyScaffold extends StatelessWidget {
  const _ToyScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final icons =
        brightness == Brightness.dark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: brightness,
        statusBarIconBrightness: icons,
      ),
      child: Scaffold(body: SafeArea(child: child)),
    );
  }
}

/// Sticky banner at the top of the monitoring body that lets the user stop
/// the session at any time. Color AND label both reflect current stream
/// health — see [resolveSessionStatus] — so the bar can never read
/// "Monitoring active" while a camera is reconnecting or failed.
class _InlineStopBanner extends StatelessWidget {
  const _InlineStopBanner({required this.status, required this.onStop});

  final SessionStatus status;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = context.statusColors;
    final background = switch (status) {
      SessionStatus.playing => statusColors.live,
      SessionStatus.connecting || SessionStatus.reconnecting =>
        statusColors.connecting,
      SessionStatus.error => statusColors.offline,
    };
    const foreground = Colors.black87;
    return Material(
      color: background,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.sm,
          ),
          child: Row(
            children: [
              const Icon(
                Icons.fiber_manual_record,
                size: 12,
                color: foreground,
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Text(
                  sessionStatusLabel(status),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: onStop,
                style: FilledButton.styleFrom(
                  backgroundColor: foreground,
                  foregroundColor: background,
                ),
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Stop'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveMonitoringView extends ConsumerWidget {
  const _LiveMonitoringView({
    required this.monitoringState,
    required this.globalVideo,
    required this.showDetails,
    required this.onToggleGlobalVideo,
    required this.onToggleShowDetails,
    required this.isVideoOn,
    required this.onToggleCameraVideo,
    required this.onRemoveCamera,
    required this.onAddCamera,
  });

  final AsyncValue<MonitoringState> monitoringState;
  final bool globalVideo;
  final bool showDetails;
  final VoidCallback onToggleGlobalVideo;
  final VoidCallback onToggleShowDetails;
  final bool Function(String cameraId) isVideoOn;
  final void Function(String cameraId) onToggleCameraVideo;
  final Future<void> Function(String cameraId) onRemoveCamera;
  final VoidCallback onAddCamera;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return monitoringState.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (state) {
        final levelThreshold =
            ref.watch(settingsProvider).levelThreshold;
        final batterySaverMode =
            ref.watch(settingsProvider).batterySaverMode;
        if (state.cameras.isEmpty) {
          // Resuming or just-finished-stop transient — keep the chrome stable
          // while the new state lands.
          return const Center(child: CircularProgressIndicator());
        }
        // Only distinguish sources when more than one type is being monitored.
        final showSourceBadge =
            state.cameras.map((c) => c.source).toSet().length > 1;

        return LayoutBuilder(
          builder: (context, constraints) {
            // Fluid card grid: target ~480dp per card, never below ~340dp.
            // Variable-height cards rule out GridView (which forces an
            // aspect ratio), so we use a Wrap with a computed item width.
            // Items in the same row align to top edges, which is fine when
            // an open video preview makes one card taller than its row-mates.
            final available = constraints.maxWidth - Spacing.lg * 2;
            final grid = _fluidGrid(
              available: available,
              targetMax: 480,
              floor: 340,
              spacing: Spacing.lg,
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.all(Spacing.lg),
              child: Column(
                children: [
                  _LiveToolbar(
                    globalVideoOn: globalVideo,
                    showDetails: showDetails,
                    cameraCount: state.cameras.length,
                    onToggleGlobalVideo: onToggleGlobalVideo,
                    onToggleShowDetails: onToggleShowDetails,
                    onAddCamera: onAddCamera,
                  ),
                  _ListeningStatusLine(
                    status: resolveSessionStatus(monitoringState),
                  ),
                  const SizedBox(height: Spacing.md),
                  Wrap(
                    spacing: Spacing.lg,
                    runSpacing: Spacing.lg,
                    children: [
                      for (int i = 0; i < state.cameras.length; i++)
                        SizedBox(
                          width: grid.itemWidth,
                          child: CameraAudioCard(
                            cameraState: state.cameras[i],
                            cameraIndex: i,
                            showVideoPreview:
                                isVideoOn(state.cameras[i].cameraId),
                            showDebugInfo: showDetails,
                            levelThreshold: levelThreshold,
                            batterySaverMode: batterySaverMode,
                            showSourceBadge: showSourceBadge,
                            onToggleVideo: () => onToggleCameraVideo(
                                state.cameras[i].cameraId),
                            onRemove: () =>
                                onRemoveCamera(state.cameras[i].cameraId),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Calm header status line under the live toolbar: a slowly pulsing teal dot
/// and "Listening · 6h 12m". This is the reassurance line — the thing a parent
/// glances at to confirm the app is still awake — so it renders nothing at all
/// rather than something misleading when there is no live session, and it only
/// says "Listening" when [SessionStatus.playing] (every camera streaming).
/// Any degraded state names itself instead.
///
/// Follows [ActiveSessionBar]'s proven pattern: one 1-second [Timer.periodic],
/// `setState` only while mounted, cancelled in `dispose`, opacity animated by
/// [AnimatedOpacity]. Per CLAUDE.md every part of the tick is defensive —
/// nothing here may throw out of a timer callback or a build during an
/// overnight session.
class _ListeningStatusLine extends ConsumerStatefulWidget {
  const _ListeningStatusLine({required this.status});

  final SessionStatus status;

  @override
  ConsumerState<_ListeningStatusLine> createState() =>
      _ListeningStatusLineState();
}

class _ListeningStatusLineState extends ConsumerState<_ListeningStatusLine> {
  Timer? _tick;
  bool _pulseHi = true;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      try {
        if (!mounted) return;
        setState(() => _pulseHi = !_pulseHi);
      } catch (e) {
        // A failed repaint must never propagate out of a timer callback.
        appLog('MONITOR', 'Status line tick skipped: $e');
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Null when there is nothing honest to show (no session, unreadable
  /// history, or a start time the clock disagrees with).
  String? _uptimeLabel() {
    try {
      final startedAt =
          ref.watch(sessionHistoryProvider).value?.current?.startedAt;
      if (startedAt == null) return null;
      final elapsed = DateTime.now().difference(startedAt);
      // A future-dated startedAt (clock skew, restored session) reads as 0s
      // rather than a negative duration.
      return formatUptime(elapsed);
    } catch (e) {
      appLog('MONITOR', 'Uptime unavailable for status line: $e');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = context.statusColors;
    final status = widget.status;
    final isLive = status == SessionStatus.playing;

    // The uptime suffix belongs to the healthy state only — "Reconnecting… ·
    // 6h 12m" reads as six hours of reconnecting. Degraded states show the
    // bare status, and the healthy state hides the line entirely when there
    // is no trustworthy uptime to pair with "Listening".
    final uptime = isLive ? _uptimeLabel() : null;
    if (isLive && uptime == null) return const SizedBox.shrink();

    final color = switch (status) {
      SessionStatus.playing => statusColors.live,
      SessionStatus.connecting => statusColors.connecting,
      SessionStatus.reconnecting => statusColors.reconnecting,
      SessionStatus.error => statusColors.offline,
    };

    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm),
      child: Row(
        children: [
          AnimatedOpacity(
            opacity: _pulseHi ? 1.0 : 0.45,
            duration: const Duration(milliseconds: 800),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text.rich(
              isLive
                  ? TextSpan(
                      text: 'Listening · ',
                      children: [
                        TextSpan(
                          text: uptime,
                          // Tabular figures so the minute rollover doesn't
                          // shove the line sideways once a second.
                          style:
                              AppTypography.tabular(theme.textTheme.bodyMedium),
                        ),
                      ],
                    )
                  : TextSpan(text: sessionStatusLabel(status)),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isLive ? theme.colorScheme.onSurfaceVariant : color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveToolbar extends StatelessWidget {
  const _LiveToolbar({
    required this.globalVideoOn,
    required this.showDetails,
    required this.cameraCount,
    required this.onToggleGlobalVideo,
    required this.onToggleShowDetails,
    required this.onAddCamera,
  });

  final bool globalVideoOn;
  final bool showDetails;
  final int cameraCount;
  final VoidCallback onToggleGlobalVideo;
  final VoidCallback onToggleShowDetails;
  final VoidCallback onAddCamera;

  /// Tooltip used on the add control in both the compact (icon-only) and
  /// non-compact (labelled) toolbar branches so it is findable regardless of
  /// layout width.
  static const _addTooltip = 'Add camera to session';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Below this width the two labelled toggle buttons + the title no
        // longer fit on one line, so collapse the toggles to icon-only.
        final compact = constraints.maxWidth < 460;
        final detailsIcon = showDetails ? Icons.info : Icons.info_outline;
        final detailsLabel = showDetails ? 'Hide details' : 'Show details';
        final videoIcon =
            globalVideoOn ? Icons.videocam : Icons.videocam_off;
        final videoLabel = globalVideoOn ? 'Hide video' : 'Show video';
        return Row(
          children: [
            if (cameraCount > 2) ...[
              Flexible(
                child: Chip(
                  avatar: Icon(
                    Icons.warning_amber_outlined,
                    size: 16,
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                  label: Text(
                    'More than 2 cameras may degrade performance and battery life.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                  backgroundColor: theme.colorScheme.tertiaryContainer,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: Spacing.sm),
            ],
            Expanded(
              child: Text(
                'Cameras',
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (compact) ...[
              IconButton(
                onPressed: onAddCamera,
                icon: const Icon(Icons.add),
                tooltip: _addTooltip,
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: onToggleShowDetails,
                icon: Icon(detailsIcon),
                tooltip: detailsLabel,
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: onToggleGlobalVideo,
                icon: Icon(videoIcon),
                tooltip: videoLabel,
                visualDensity: VisualDensity.compact,
              ),
            ] else ...[
              Tooltip(
                message: _addTooltip,
                child: TextButton.icon(
                  onPressed: onAddCamera,
                  icon: const Icon(Icons.add),
                  label: const Text('Add camera'),
                ),
              ),
              TextButton.icon(
                onPressed: onToggleShowDetails,
                icon: Icon(detailsIcon),
                label: Text(detailsLabel),
              ),
              TextButton.icon(
                onPressed: onToggleGlobalVideo,
                icon: Icon(videoIcon),
                label: Text(videoLabel),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Modal bottom sheet listing cameras that exist but aren't in the live mix
/// yet. Tapping a row adds that camera to the running session. Rows mirror the
/// idle picker's styling (name + optional source badge + Unifi connection dot).
/// When [cameras] is empty, shows a disabled "all already added" message.
class _AddCameraSheet extends StatelessWidget {
  const _AddCameraSheet({
    required this.cameras,
    required this.showSource,
    required this.onPick,
  });

  final List<ProtectCamera> cameras;
  final bool showSource;
  final void Function(String cameraId) onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.lg, Spacing.lg, Spacing.lg, Spacing.sm),
            child: Text(
              'Add camera to session',
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (cameras.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.lg, 0, Spacing.lg, Spacing.lg),
              child: Text(
                'All cameras are already in this session.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: cameras.length,
                itemBuilder: (_, i) {
                  final cam = cameras[i];
                  final subtitle = _cameraSubtitle(cam);
                  return ListTile(
                    leading: cam.isLocallyManaged
                        ? null
                        : Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cam.isConnected
                                  ? context.statusColors.live
                                  : context.statusColors.offline,
                            ),
                          ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            cam.name ?? 'Unnamed Camera',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showSource) ...[
                          const SizedBox(width: Spacing.sm),
                          CameraSourceBadge(source: cam.source),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => onPick(cam.id),
                  );
                },
              ),
            ),
          const SizedBox(height: Spacing.sm),
        ],
      ),
    );
  }
}

/// Picker/list subtitle per source: Unifi reports the console's connection
/// state, manual cameras show their URL, paired phones show host:port (the
/// stream URL carries the bearer token and must never be rendered).
String _cameraSubtitle(ProtectCamera cam) => switch (cam.source) {
      CameraSource.unifi => cam.state,
      CameraSource.manual => cam.defaultStreamUrl ?? 'RTSP stream',
      CameraSource.peer =>
        'Phone camera · ${peerAddressLabel(cam.defaultStreamUrl)}',
    };

/// Validate a manually-entered RTSP/RTSPS URL. Returns an error string for an
/// invalid form field, or null when acceptable.
String? _validateRtspUrl(String? v) {
  final value = v?.trim() ?? '';
  if (value.isEmpty) return 'Required';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'rtsp' && uri.scheme != 'rtsps') ||
      uri.host.isEmpty) {
    return 'Enter a valid rtsp:// or rtsps:// URL';
  }
  return null;
}

/// Validate an OPTIONAL RTSP/RTSPS URL field: empty is fine, but a non-empty
/// value must be a valid rtsp:// or rtsps:// URL.
String? _validateOptionalRtspUrl(String? v) {
  final value = v?.trim() ?? '';
  if (value.isEmpty) return null;
  return _validateRtspUrl(value);
}

/// Prompt for a manual RTSP camera (name + URL + optional remote URL) and add
/// it on confirm.
Future<void> _showAddManualCameraDialog(
    BuildContext context, WidgetRef ref) async {
  final nameController = TextEditingController();
  final urlController = TextEditingController();
  final remoteUrlController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add RTSP camera'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name (optional)',
                    hintText: 'Nursery',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Spacing.md),
                TextFormField(
                  controller: urlController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'RTSP URL',
                    hintText: 'rtsp://192.168.1.50:554/stream',
                    border: OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  validator: _validateRtspUrl,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Spacing.md),
                TextFormField(
                  controller: remoteUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Remote URL (optional)',
                    hintText: 'rtsp://100.64.0.9:554/stream',
                    helperText: 'VPN/Tailscale fallback tried when the '
                        'primary URL is unreachable.',
                    helperMaxLines: 2,
                    border: OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  validator: _validateOptionalRtspUrl,
                  onFieldSubmitted: (_) {
                    if (formKey.currentState!.validate()) {
                      Navigator.of(ctx).pop(true);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(cameraNotifierProvider.notifier).addManualCamera(
            url: urlController.text,
            name: nameController.text,
            remoteUrl: remoteUrlController.text,
          );
    }
  } finally {
    nameController.dispose();
    urlController.dispose();
    remoteUrlController.dispose();
  }
}

/// What the picker's "+" menu can add.
enum _AddCameraKind { rtsp, phone }

/// Idle state: pick cameras to monitor + Start Monitoring.
class _IdleCameraPicker extends ConsumerWidget {
  const _IdleCameraPicker({required this.onStart});

  final Future<void> Function() onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cameraState = ref.watch(cameraNotifierProvider);
    // Manual-only setups have no Unifi console to refresh against.
    final isManualMode =
        ref.watch(authNotifierProvider).value?.isManualMode ?? false;
    final canRefresh = !isManualMode;
    final cameras = ref.watch(orderedCamerasProvider);
    final (sort, sortDays) = ref.watch(
        settingsProvider.select((s) => (s.cameraSort, s.cameraSortDays)));

    void refresh() {
      final host = ref.read(authNotifierProvider).value?.host;
      if (host != null) {
        ref.read(cameraNotifierProvider.notifier).loadCameras(host);
      }
    }

    return cameraState.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('Error: $e',
            style: TextStyle(color: theme.colorScheme.error)),
      ),
      data: (state) {
        if (state.cameras.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.videocam_off_outlined,
                      size: 64,
                      color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(height: Spacing.lg),
                  Text('No cameras yet',
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    isManualMode
                        ? 'Add a camera by entering its RTSP stream URL, or '
                            'pair a spare phone as a camera.'
                        : 'Add an RTSP URL manually, pair a spare phone as a '
                            'camera, or enable RTSP on a Protect camera and '
                            'refresh.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  FilledButton.icon(
                    onPressed: () =>
                        _showAddManualCameraDialog(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('Add RTSP camera'),
                  ),
                  const SizedBox(height: Spacing.sm),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/pair'),
                    icon: const Icon(Icons.phone_android),
                    label: const Text('Add phone camera'),
                  ),
                  if (canRefresh) ...[
                    const SizedBox(height: Spacing.sm),
                    TextButton.icon(
                      onPressed: refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Refresh'),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.lg, Spacing.lg, Spacing.lg, Spacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose cameras to monitor',
                          style: theme.textTheme.bodyLarge,
                        ),
                        if (cameras.length > 1)
                          Text(
                            cameraSortLabel(sort, sortDays),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (cameras.length > 1)
                    IconButton(
                      icon: const Icon(Icons.sort),
                      tooltip: 'Sort cameras',
                      onPressed: () => showCameraSortSheet(context),
                    ),
                  PopupMenuButton<_AddCameraKind>(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add camera',
                    onSelected: (kind) => switch (kind) {
                      _AddCameraKind.rtsp =>
                        _showAddManualCameraDialog(context, ref),
                      _AddCameraKind.phone => context.push('/pair'),
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: _AddCameraKind.rtsp,
                        child: ListTile(
                          leading: Icon(Icons.link),
                          title: Text('Add RTSP camera'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: _AddCameraKind.phone,
                        child: ListTile(
                          leading: Icon(Icons.phone_android),
                          title: Text('Add phone camera'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                  if (canRefresh)
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh cameras',
                      onPressed: refresh,
                    ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide =
                      constraints.maxWidth >= _kWideLayoutBreakpoint;
                  if (sort == CameraSort.custom && cameras.length > 1) {
                    // Dragging needs a single column, so the wide layout
                    // shows a list too while the order is the user's own.
                    return Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: ReorderableListView.builder(
                          buildDefaultDragHandles: false,
                          itemCount: cameras.length,
                          onReorderItem: (from, to) => ref
                              .read(settingsProvider.notifier)
                              .setCameraOrder(reorderedIds(
                                [for (final c in cameras) c.id],
                                from: from,
                                to: to,
                                saved: ref.read(settingsProvider).cameraOrder,
                              )),
                          itemBuilder: (_, i) => Row(
                            key: ValueKey(cameras[i].id),
                            children: [
                              ReorderableDragStartListener(
                                index: i,
                                child: SizedBox.square(
                                  dimension: Touch.target,
                                  child: Icon(
                                    Icons.drag_indicator,
                                    semanticLabel:
                                        'Move ${cameras[i].name ?? 'camera'}',
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _CameraPickerRow(
                                  camera: cameras[i],
                                  selected:
                                      state.selectedIds.contains(cameras[i].id),
                                  showSource: state.hasMixedSources,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  if (!isWide) {
                    return ListView.builder(
                      itemCount: cameras.length,
                      itemBuilder: (_, i) => _CameraPickerRow(
                        camera: cameras[i],
                        selected: state.selectedIds.contains(cameras[i].id),
                        showSource: state.hasMixedSources,
                      ),
                    );
                  }
                  final available = constraints.maxWidth - Spacing.lg * 2;
                  final grid = _fluidGrid(
                    available: available,
                    targetMax: 280,
                    floor: 220,
                    spacing: Spacing.md,
                  );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                        Spacing.lg, 0, Spacing.lg, Spacing.lg),
                    child: Wrap(
                      spacing: Spacing.md,
                      runSpacing: Spacing.md,
                      children: [
                        for (final cam in cameras)
                          SizedBox(
                            width: grid.itemWidth,
                            child: _CameraPickerTile(
                              camera: cam,
                              selected: state.selectedIds.contains(cam.id),
                              showSource: state.hasMixedSources,
                              onToggle: () => ref
                                  .read(cameraNotifierProvider.notifier)
                                  .toggleCamera(cam.id),
                              onDelete: cam.isLocallyManaged
                                  ? () => ref
                                      .read(cameraNotifierProvider.notifier)
                                      .removeLocalCamera(cam.id)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (state.hasPerformanceRisk)
              Container(
                width: double.infinity,
                color: theme.colorScheme.tertiaryContainer,
                padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg, vertical: Spacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.warning_amber_outlined,
                      size: 18,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(
                        'More than 2 cameras may degrade performance and battery life.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg, vertical: Spacing.md),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start monitoring'),
                    onPressed: state.canStartMonitoring ? () => onStart() : null,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One checkable row of the idle picker's list.
class _CameraPickerRow extends ConsumerWidget {
  const _CameraPickerRow({
    required this.camera,
    required this.selected,
    required this.showSource,
  });

  final ProtectCamera camera;
  final bool selected;
  final bool showSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cameraNotifierProvider.notifier);
    return CheckboxListTile(
      value: selected,
      onChanged: (_) => notifier.toggleCamera(camera.id),
      title: Row(
        children: [
          Flexible(
            child: Text(
              camera.name ?? 'Unnamed Camera',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (showSource) ...[
            const SizedBox(width: Spacing.sm),
            CameraSourceBadge(source: camera.source),
          ],
        ],
      ),
      subtitle: Text(
        _cameraSubtitle(camera),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      secondary: camera.isLocallyManaged
          ? IconButton(
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              tooltip: 'Remove camera',
              onPressed: () => notifier.removeLocalCamera(camera.id),
            )
          : Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: camera.isConnected
                    ? context.statusColors.live
                    : context.statusColors.offline,
              ),
            ),
    );
  }
}

/// Wide-layout checkable camera tile used by the idle picker grid.
class _CameraPickerTile extends StatelessWidget {
  const _CameraPickerTile({
    required this.camera,
    required this.selected,
    required this.onToggle,
    this.showSource = false,
    this.onDelete,
  });

  final ProtectCamera camera;
  final bool selected;
  final bool showSource;
  final VoidCallback onToggle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;
    final subtitle = _cameraSubtitle(camera);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.4)
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onToggle,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.all(Spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Checkbox(
                value: selected,
                onChanged: (_) => onToggle(),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            camera.name ?? 'Unnamed Camera',
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showSource) ...[
                          const SizedBox(width: Spacing.xs),
                          CameraSourceBadge(source: camera.source),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (camera.isUnifi) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: camera.isConnected
                                  ? context.statusColors.live
                                  : context.statusColors.offline,
                            ),
                          ),
                          const SizedBox(width: Spacing.xs),
                        ],
                        Flexible(
                          child: Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: theme.colorScheme.error,
                  ),
                  tooltip: 'Remove camera',
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
