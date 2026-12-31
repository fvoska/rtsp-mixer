import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_ordering.dart';
import '../../cameras/models/camera_sort.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../cameras/widgets/add_camera_sheet.dart';
import '../../cameras/widgets/camera_picker.dart';
import '../../onboarding/services/setup_permissions.dart';
import '../../plain/widgets/plain_monitor.dart';
import '../../toy/models/channel_contract.dart';
import '../../toy/widgets/toy_monitor.dart';
import '../helpers/session_starter.dart';
import '../helpers/session_status.dart';
import '../models/player_state.dart';
import '../providers/audio_player_provider.dart';
import '../providers/session_history_provider.dart';
import '../widgets/camera_video.dart';

class MonitoringScreen extends ConsumerStatefulWidget {
  const MonitoringScreen({super.key});

  @override
  ConsumerState<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends ConsumerState<MonitoringScreen>
    with WidgetsBindingObserver {
  /// Whose picture is on, for every camera somebody decided about. The others
  /// have none.
  final Map<String, bool> _perCameraVideo = {};

  /// Pictures stay on this long after the app is left, so that a quick look at
  /// another app does not cost them: opening one again takes seconds.
  static const _pictureGrace = Duration(seconds: 30);

  /// Runs from leaving the app until its pictures go off.
  Timer? _videoSuspendTimer;
  bool _videoSuspendedByLifecycle = false;
  bool _disposed = false;

  /// The rooms as they last were, by camera id.
  Map<String, CameraAudioState> _lastRooms = const {};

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
    final resume = ref.read(authNotifierProvider).value?.resumeMonitoring ?? false;
    if (!resume) {
      appLog('UI', 'Monitor tab mounted with no resume flag — staying idle');
      return;
    }
    await _startMonitoringFlow();
  }

  /// The Start button. Asks for what sound all night needs first, while the
  /// app is in front and may start its foreground service afterwards. A
  /// refusal changes nothing about the start.
  Future<void> _onStartPressed() async {
    final permissions = ref.read(setupPermissionsProvider);
    if (!await permissions.notificationsAllowed()) {
      await permissions.askNotifications();
    }
    if (!await permissions.batteryAllowed()) await permissions.askBattery();
    if (!mounted) return;
    await _startMonitoringFlow(audible: true);
  }

  /// Begin monitoring with the current camera selection. Used by both
  /// the explicit Start button and the auto-resume path.
  Future<void> _startMonitoringFlow({bool audible = false}) async {
    // A new session starts without pictures, however the last one ended. Not
    // when the session empties: a settings change restarts it that way, and
    // then the pictures come back.
    _perCameraVideo.clear();
    await ref.read(sessionStarterProvider).start(audible: audible);
  }

  @override
  void dispose() {
    _disposed = true;
    appLog('UI', 'MonitoringScreen disposing');
    WidgetsBinding.instance.removeObserver(this);
    _videoSuspendTimer?.cancel();
    super.dispose();
  }

  bool _isVideoOn(String cameraId) => _perCameraVideo[cameraId] ?? false;

  List<CameraAudioState> get _cameras =>
      ref.read(audioPlayerProvider).value?.cameras ?? const [];

  /// Cameras whose picture is on. A paired phone has none.
  Set<String> _picturesOf(List<CameraAudioState> cameras) => {
        for (final c in cameras)
          if (!c.isPeer && _isVideoOn(c.cameraId)) c.cameraId,
      };

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    try {
      if (state == AppLifecycleState.inactive ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused) {
        // The way out and the way back both pass through several states.
        if (!_videoSuspendedByLifecycle &&
            _perCameraVideo.values.any((on) => on)) {
          _videoSuspendTimer ??= Timer(_pictureGrace, _suspendVideo);
        }
      } else if (state == AppLifecycleState.resumed) {
        _videoSuspendTimer?.cancel();
        _videoSuspendTimer = null;
        if (_videoSuspendedByLifecycle) {
          appLog('LIFECYCLE', 'App resumed — re-enabling video preview (D-06)');
          _videoSuspendedByLifecycle = false;
          for (final id in _picturesOf(_cameras)) {
            _applyVideo(id, true);
          }
        }
      }
    } catch (e) {
      appLog('LIFECYCLE', 'Error toggling video on lifecycle change: $e');
    }
  }

  /// The app was left and nobody came back in time.
  void _suspendVideo() {
    _videoSuspendTimer = null;
    if (_disposed) return;
    try {
      appLog('LIFECYCLE',
          'In the background for ${_pictureGrace.inSeconds}s — disabling video preview (D-06)');
      _videoSuspendedByLifecycle = true;
      for (final id in _picturesOf(_cameras)) {
        _applyVideo(id, false);
      }
    } catch (e) {
      appLog('LIFECYCLE', 'Error disabling video in the background: $e');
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
    // Every time it is switched on the picture is a new one.
    if (mounted) setState(() {});
  }

  /// Keeps the picture choices in step with the cameras in the session.
  void _onSession(MonitoringState? session) {
    final cameras = session?.cameras ?? const <CameraAudioState>[];
    // Compared with the session itself, because a room can be removed from
    // other places than this screen. Empty is also what a restart passes
    // through; see [_startMonitoringFlow].
    if (cameras.isNotEmpty) {
      _lastRooms = {for (final c in cameras) c.cameraId: c};
      _perCameraVideo.removeWhere((id, _) => !_lastRooms.containsKey(id));
    }
    final streaming = {
      for (final c in cameras)
        if (c.isLive) c.cameraId,
    };
    final fresh = streaming.difference(_streaming);
    _streaming = streaming;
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

  /// Show exactly the pictures of [wanted]. Only cameras that change are
  /// touched.
  void _setPictures(Set<String> wanted) {
    final cameras = _cameras;
    final before = _picturesOf(cameras);
    setState(() {
      for (final c in cameras) {
        _perCameraVideo[c.cameraId] = !c.isPeer && wanted.contains(c.cameraId);
      }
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
      return controller == null ? null : CameraPicture(controller, key: ObjectKey(controller));
    } catch (e) {
      appLog('UI', 'No picture for $cameraId: $e');
      return null;
    }
  }

  Future<void> _onStopPressed() async {
    await ref.read(sessionStarterProvider).stop();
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
    showModalBottomSheet<void>(
      context: context,
      // Follows the list, so a different sorting shows at once.
      builder: (_) => Consumer(builder: (sheetContext, ref, _) {
        final (sort, days) = ref.watch(
            settingsProvider.select((s) => (s.cameraSort, s.cameraSortDays)));
        return AddCameraSheet(
          cameras: addableCameras(ref.watch(orderedCamerasProvider), _cameras),
          sortLabel: cameraSortLabel(sort, days),
          showSource: ref.watch(cameraNotifierProvider
              .select((s) => s.value?.hasMixedSources ?? false)),
          isThird: _cameras.length >= 2,
          onPick: (id) {
            Navigator.of(sheetContext).pop();
            _onAddCamera(id);
          },
        );
      }),
    );
  }

  /// The rooms on the desk were rearranged. That is the user's own order, here
  /// and in the picker; rooms that are not on keep their places in it.
  void _onReorder(List<String> ids) {
    try {
      final settings = ref.read(settingsProvider.notifier);
      settings.setCameraOrder(rearrangedIds(ref.read(roomOrderProvider), ids));
    } catch (e) {
      appLog('UI', 'New order not saved: $e');
    }
  }

  /// The rooms to show, in the user's own order. That order and not the one of
  /// the picker: sorted by use, the faders would change places from one night
  /// to the next.
  ///
  /// While the player has none (just started, or restarting with other stream
  /// settings) they are the chosen rooms, connecting, so that nobody looks at
  /// an empty desk.
  List<CameraAudioState> _roomsOf(AsyncValue<MonitoringState> session) {
    final chosen = ref.watch(cameraNotifierProvider
        .select((s) => s.value?.selectedCameras ?? const <ProtectCamera>[]));
    var rooms = session.value?.cameras ?? const <CameraAudioState>[];
    if (rooms.isEmpty && !session.hasError) {
      rooms = [
        for (final c in chosen)
          CameraAudioState.joining(c).copyWith(
            volume: _lastRooms[c.id]?.volume,
            isMuted: _lastRooms[c.id]?.isMuted,
          ),
      ];
    }
    return inOrderOf(rooms, ref.watch(roomOrderProvider),
        idOf: (c) => c.cameraId);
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
    final look = ref.watch(settingsProvider.select((s) => s.look));
    final ground =
        look == AppLook.plain ? PlainMonitor.paper(Theme.of(context)) : null;
    if (!hasCurrentSession) {
      return _DeskScaffold(
        ground: ground,
        child: CameraPicker(onStart: _onStartPressed),
      );
    }

    final cameras = _roomsOf(monitoringState);
    final props = LiveDeskProps(
      cameras: cameras,
      status: resolveSessionStatus(monitoringState),
      pictures: _picturesOf(cameras),
      onPictures: _setPictures,
      onAddRoom: _openAddPicker,
      onStop: _onStopPressed,
      onRemoveRoom: _onRemoveCamera,
      onReorder: _onReorder,
      picture: _picture,
    );
    return _DeskScaffold(
      ground: ground,
      child: switch (look) {
        AppLook.toy => ToyMonitor(props: props),
        AppLook.plain => PlainMonitor(props: props),
      },
    );
  }
}

/// The screen around the live desk and the picker. Without an app bar nothing else tells the
/// system whether the status bar lies on a light or a dark ground.
class _DeskScaffold extends StatelessWidget {
  const _DeskScaffold({required this.child, this.ground});

  final Widget child;

  /// Null for the ground of the theme.
  final Color? ground;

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
      child: Scaffold(
        backgroundColor: ground,
        body: SafeArea(child: child),
      ),
    );
  }
}
