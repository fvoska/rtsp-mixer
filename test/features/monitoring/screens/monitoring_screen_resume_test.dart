import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';

class _FakeAudio extends AudioPlayerNotifier {
  @override
  Future<MonitoringState> build() async => const MonitoringState(cameras: []);
}

class _FakeSession extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async => const SessionHistory();
}

class _ResumingAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      AuthState.authenticated(host: 'h', resumeMonitoring: true);
}

class _FakeCameras extends CameraNotifier {
  @override
  Future<CameraState> build() async => const CameraState(cameras: [
        ProtectCamera(id: 'fiona', name: 'Fiona', state: 'CONNECTED'),
      ]);
}

void main() {
  // Regression: was_monitoring=true but the camera selection was lost (seen on
  // Linux when storage dropped keys). startMonitoring() bails on an empty
  // selection, but the resume flag stayed set, so the screen sat on
  // "Connecting…" with a spinner forever.
  testWidgets('resume with no selected cameras falls back to the picker',
      (tester) async {
    final storage = StorageService.inMemory();
    await storage.write('was_monitoring', 'true');
    final container = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(storage),
      audioPlayerProvider.overrideWith(() => _FakeAudio()),
      sessionHistoryProvider.overrideWith(() => _FakeSession()),
      authNotifierProvider.overrideWith(() => _ResumingAuth()),
      cameraNotifierProvider.overrideWith(() => _FakeCameras()),
    ]);
    addTearDown(container.dispose);
    await container.read(authNotifierProvider.future);
    await container.read(cameraNotifierProvider.future);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: MonitoringScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(container.read(authNotifierProvider).value!.resumeMonitoring,
        isFalse);
    expect(await storage.read('was_monitoring'), isNull);
    expect(find.text('Choose cameras to monitor'), findsOneWidget);
    expect(find.text('Connecting...'), findsNothing);
  });
}
