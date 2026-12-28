import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_status.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_monitor.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';

class _NoSession extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async => const SessionHistory();
}

/// Pins that the busiest screen of the Plain look builds in every theme, with
/// its pictures on and off.
void main() {
  const states = <String, CameraAudioState>{
    'live': CameraAudioState(
      cameraId: 'c',
      cameraName: 'Nursery',
      connectionStatus: CameraConnectionStatus.playing,
      audioLevel: 0.8,
      levelHistory: [0.2, 0.7, 0.4],
      availableQualities: {'high': 'a', 'low': 'b'},
      activeQuality: 'high',
    ),
    'reconnecting': CameraAudioState(
      cameraId: 'c',
      cameraName: 'Nursery',
      connectionStatus: CameraConnectionStatus.reconnecting,
    ),
    'error': CameraAudioState(
      cameraId: 'c',
      cameraName: 'Nursery',
      connectionStatus: CameraConnectionStatus.error,
      errorMessage: 'Stream failed',
    ),
  };

  for (final theme in {
    'light': AppTheme.light,
    'dark': AppTheme.dark,
    'darkOled': AppTheme.darkOled,
  }.entries) {
    for (final state in states.entries) {
      testWidgets('${state.key} room builds cleanly under ${theme.key}',
          (tester) async {
        for (final pictures in [<String>{}, {'c'}]) {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                storageProvider.overrideWithValue(StorageService.inMemory()),
                sessionHistoryProvider.overrideWith(_NoSession.new),
              ],
              child: MaterialApp(
                theme: theme.value,
                home: Scaffold(
                  body: PlainMonitor(
                    props: LiveDeskProps(
                      cameras: [state.value],
                      status: sessionStatusOf([state.value]),
                      pictures: pictures,
                      onPictures: (_) {},
                      onAddRoom: () {},
                      onStop: () {},
                      onRemoveRoom: (_) {},
            onReorder: (_) {},
                      picture: (_) => const Placeholder(),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
