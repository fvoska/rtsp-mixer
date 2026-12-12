import '../monitoring/models/player_state.dart';
import 'control_protocol.dart';

/// [ControlTarget] over the monitoring notifier's state.
///
/// Commands go through the notifier's own `setVolume`/`toggleMute`, the same
/// paths the in-app sliders use, addressed by camera id (the widget never
/// sees indices, which shift when a camera is added or removed).
class MonitoringControlTarget implements ControlTarget {
  MonitoringControlTarget({
    required this.read,
    required this._setVolume,
    required this._toggleMute,
  });

  final MonitoringState? Function() read;
  final void Function(int index, double volume) _setVolume;
  final void Function(int index) _toggleMute;

  List<CameraAudioState> get _cams => read()?.cameras ?? const [];

  @override
  bool get monitoring => _cams.isNotEmpty;

  static String _status(CameraConnectionStatus s) => switch (s) {
    CameraConnectionStatus.playing => 'live',
    CameraConnectionStatus.connecting => 'connecting',
    CameraConnectionStatus.reconnecting => 'reconnecting',
    CameraConnectionStatus.error => 'failed',
    CameraConnectionStatus.idle => 'idle',
  };

  @override
  List<ControlCamera> cameras() => [
    for (final c in _cams)
      ControlCamera(
        id: c.cameraId,
        name: c.cameraName,
        status: _status(c.connectionStatus),
        volume: c.volume,
        muted: c.isMuted,
        // A stale level from before a drop would read as "still hearing".
        level: c.connectionStatus == CameraConnectionStatus.playing
            ? c.audioLevel
            : 0,
      ),
  ];

  int _indexOf(String id) => _cams.indexWhere((c) => c.cameraId == id);

  @override
  bool setVolume(String id, double volume) {
    final i = _indexOf(id);
    if (i < 0) return false;
    _setVolume(i, volume);
    return true;
  }

  @override
  bool toggleMute(String id) {
    final i = _indexOf(id);
    if (i < 0) return false;
    _toggleMute(i);
    return true;
  }
}
