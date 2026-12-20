import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/desktop_control/monitoring_control_target.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';

void main() {
  CameraAudioState cam(
    String id,
    CameraConnectionStatus s, {
    double volume = 80,
    bool muted = false,
    double level = 0.5,
  }) => CameraAudioState(
    cameraId: id,
    cameraName: id.toUpperCase(),
    connectionStatus: s,
    volume: volume,
    isMuted: muted,
    audioLevel: level,
  );

  test('maps camera state for the widget', () {
    final t = MonitoringControlTarget(
      read: () => MonitoringState(
        cameras: [
          cam('a', CameraConnectionStatus.playing, volume: 72, level: 0.3),
          cam('b', CameraConnectionStatus.connecting),
          cam('c', CameraConnectionStatus.reconnecting, muted: true),
          cam('d', CameraConnectionStatus.error),
          cam('e', CameraConnectionStatus.idle),
        ],
      ),
      setVolume: (_, _) {},
      toggleMute: (_) {},
    );
    expect(t.monitoring, isTrue);
    final cams = t.cameras();
    expect(cams.map((c) => c.status), [
      'live',
      'connecting',
      'reconnecting',
      'failed',
      'idle',
    ]);
    expect(cams.first.name, 'A');
    expect(cams.first.volume, 72);
    expect(cams.first.level, 0.3);
    expect(cams[2].muted, isTrue);
  });

  test('a camera that is not live reports no level', () {
    final t = MonitoringControlTarget(
      read: () => MonitoringState(
        cameras: [cam('a', CameraConnectionStatus.reconnecting, level: 0.9)],
      ),
      setVolume: (_, _) {},
      toggleMute: (_) {},
    );
    expect(t.cameras().single.level, 0);
  });

  test('no session means not monitoring', () {
    final t = MonitoringControlTarget(
      read: () => null,
      setVolume: (_, _) {},
      toggleMute: (_) {},
    );
    expect(t.monitoring, isFalse);
    expect(t.cameras(), isEmpty);
  });

  test('commands resolve the camera id to its index', () {
    final calls = <String>[];
    final t = MonitoringControlTarget(
      read: () => MonitoringState(
        cameras: [
          cam('a', CameraConnectionStatus.playing),
          cam('b', CameraConnectionStatus.playing),
        ],
      ),
      setVolume: (i, v) => calls.add('vol $i $v'),
      toggleMute: (i) => calls.add('mute $i'),
    );
    expect(t.setVolume('b', 40), isTrue);
    expect(t.toggleMute('a'), isTrue);
    expect(t.setVolume('zzz', 40), isFalse);
    expect(calls, ['vol 1 40.0', 'mute 0']);
  });
}
