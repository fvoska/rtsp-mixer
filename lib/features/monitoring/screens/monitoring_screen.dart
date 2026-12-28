import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/foreground_service.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/widgets/fluid_grid.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_subtitle.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../cameras/widgets/camera_picker.dart';
import '../../cameras/widgets/camera_source_badge.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/widgets/toy_monitor.dart';
import '../helpers/session_status.dart';
import '../helpers/uptime_format.dart';
import '../models/player_state.dart';
import '../providers/audio_player_provider.dart';
import '../providers/session_history_provider.dart';
import '../services/audio_handler.dart';
import '../widgets/camera_audio_card.dart';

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
                : CameraPicker(onStart: _startMonitoringFlow),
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
            final grid = fluidGrid(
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
                  final subtitle = cameraSubtitle(cam);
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
