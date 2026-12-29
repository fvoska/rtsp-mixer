import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/monitoring/models/output_loss.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/services/audio_handler.dart';

/// The handler pushes to BaseAudioHandler's own streams, so it is safe to
/// exercise without `AudioService.init` (see the note on audioHandlerProvider).
final _probe = Provider<MonitoringAudioHandler>(
  (ref) => MonitoringAudioHandler(ref),
);

void main() {
  late ProviderContainer container;
  late MonitoringAudioHandler handler;

  setUp(() {
    container = ProviderContainer();
    handler = container.read(_probe);
  });

  tearDown(() => container.dispose());

  group('lock-screen media item', () {
    test('camera names land in the subtitle with the healthy title', () {
      handler.setCameraNames(['Neo', 'Porch']);
      expect(handler.mediaItem.value?.title, 'Listening');
      expect(handler.mediaItem.value?.artist, 'Monitoring: Neo, Porch');
    });

    test('a status title replaces "Listening" and keeps the camera names', () {
      handler.setCameraNames(['Neo']);
      handler.setStatusTitle('Reconnecting…');
      expect(handler.mediaItem.value?.title, 'Reconnecting…');
      expect(handler.mediaItem.value?.artist, 'Monitoring: Neo');
    });

    test('a camera-list change preserves the current status title', () {
      handler.setStatusTitle('Stream failed');
      handler.setCameraNames(['Neo', 'Porch']);
      expect(handler.mediaItem.value?.title, 'Stream failed');
      expect(handler.mediaItem.value?.artist, 'Monitoring: Neo, Porch');
    });

    test('an unchanged title emits nothing (the 1s poll calls this)', () async {
      handler.setCameraNames(['Neo']);
      final emissions = <String?>[];
      final sub = handler.mediaItem.listen((item) => emissions.add(item?.title));
      addTearDown(sub.cancel);
      // The BehaviorSubject replays the current value first.
      await Future<void>.delayed(Duration.zero);
      expect(emissions, ['Listening']);

      handler.setStatusTitle('Listening');
      await Future<void>.delayed(Duration.zero);
      expect(emissions, ['Listening']);

      handler.setStatusTitle('Connecting…');
      await Future<void>.delayed(Duration.zero);
      expect(emissions, ['Listening', 'Connecting…']);
    });
  });
  group('pause and stop', () {
    late _Rooms rooms;

    setUp(() async {
      container.dispose();
      rooms = _Rooms();
      container = ProviderContainer(overrides: [
        audioPlayerProvider.overrideWith(() => rooms),
      ]);
      await container.read(audioPlayerProvider.future);
      handler = container.read(_probe)..setPlaying();
    });

    List<bool> muted() =>
        [for (final c in rooms.state.value!.cameras) c.isMuted];

    test('the notification offers a stop of its own', () {
      final stop = handler.playbackState.value.controls.last;
      expect(stop.action, MediaAction.custom);
      expect(stop.customAction?.name, MonitoringAudioHandler.stopAction);
    });

    test('its stop ends monitoring at once, also with a car connected',
        () async {
      handler.guard.present({'car'});
      await handler.customAction(MonitoringAudioHandler.stopAction);
      expect(rooms.stops, 1);
    });

    test('a stop key without any device ends monitoring as before', () async {
      await handler.stop();
      await pumpEventQueue();
      expect(rooms.stops, 1);
    });

    test('the goodbye of a car leaves the rooms as they were', () async {
      handler.guard.present({'car'});
      await handler.click();
      expect(muted(), [true, true]);
      await handler.stop();
      handler.guard.disconnected({'car'});
      expect(muted(), [false, true], reason: 'Porch was muted before');
      expect(handler.playbackState.value.playing, isTrue);
      expect(rooms.stops, 0);
    });

    test('"go quiet": a late pause key does not turn the sound back on',
        () async {
      container
          .read(settingsProvider.notifier)
          .setOutputLoss(OutputLoss.goQuiet);
      handler.guard.present({'buds'});
      handler.guard.disconnected({'buds'});
      expect(muted(), [true, true]);
      expect(handler.playbackState.value.playing, isFalse);
      await handler.click();
      expect(muted(), [true, true]);
      await handler.play();
      expect(muted(), [false, false]);
      handler.guard.reset();
    });

    test('the play state follows mutes made anywhere', () async {
      handler = await container.read(audioHandlerProvider.future);
      await rooms.republishStatus();
      await handler.click();
      expect(handler.playbackState.value.playing, isFalse);
      // Turned on again in the app, not with a key.
      rooms.toggleMute(0);
      await rooms.republishStatus();
      expect(handler.playbackState.value.playing, isTrue);
      await handler.click();
      expect(muted(), [true, true], reason: 'the key pauses, as expected');
      handler.guard.reset();
    });

    test('a pause from the notification is meant, whatever leaves next',
        () async {
      handler.guard.present({'car'});
      await handler.pause();
      handler.guard.disconnected({'car'});
      expect(muted(), [true, true]);
      handler.guard.reset();
    });
  });
}

class _Rooms extends AudioPlayerNotifier {
  int stops = 0;

  @override
  Future<MonitoringState> build() async => const MonitoringState(cameras: [
        CameraAudioState(
          cameraId: 'neo',
          cameraName: 'Neo',
          connectionStatus: CameraConnectionStatus.playing,
        ),
        CameraAudioState(
          cameraId: 'porch',
          cameraName: 'Porch',
          connectionStatus: CameraConnectionStatus.playing,
          isMuted: true,
        ),
      ]);

  @override
  void toggleMute(int cameraIndex) {
    final now = state.value!, camera = now.cameras[cameraIndex];
    state = AsyncData(now.copyWithCamera(
        cameraIndex, camera.copyWith(isMuted: !camera.isMuted)));
  }

  @override
  Future<void> stopMonitoringAndCleanup() async => stops++;
}
