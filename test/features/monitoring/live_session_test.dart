import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/services/audio_handler.dart';
import 'package:rtsp_mixer/features/monitoring/services/session_history_repository.dart';

const _nursery = CameraAudioState(
  cameraId: 'a',
  cameraName: 'Nursery',
  connectionStatus: CameraConnectionStatus.playing,
  activeStreamUrl: 'rtsps://x/a',
);

/// The real notifier with only the native part — opening a player — replaced
/// by a completer per camera, so a test decides when (and how) a connect ends.
class _LiveAudio extends AudioPlayerNotifier {
  final connects = <String, Completer<CameraConnectionStatus>>{};

  @override
  Future<MonitoringState> build() async =>
      const MonitoringState(cameras: [_nursery]);

  void show(List<CameraAudioState> rooms) =>
      state = AsyncData(MonitoringState(cameras: rooms));

  @override
  Future<CameraAudioState> connectCamera(
    ProtectCamera camera, {
    required bool videoPreview,
  }) async {
    final done = connects[camera.id] = Completer<CameraConnectionStatus>();
    final status = await done.future;
    return CameraAudioState(
      cameraId: camera.id,
      cameraName: camera.name ?? 'Camera',
      connectionStatus: status,
      activeStreamUrl: 'rtsps://x/${camera.id}',
      errorMessage: status == CameraConnectionStatus.error ? 'no route' : null,
    );
  }
}

class _Cameras extends CameraNotifier {
  @override
  Future<CameraState> build() async => const CameraState(
        cameras: [
          ProtectCamera(id: 'a', name: 'Nursery', state: 'CONNECTED'),
          ProtectCamera(id: 'b', name: 'Kitchen', state: 'CONNECTED'),
          ProtectCamera(id: 'c', name: 'Workshop', state: 'CONNECTED'),
        ],
        selectedIds: {'a'},
      );
}

class _MemoryRepo extends SessionHistoryRepository {
  @override
  Future<({Session? current, List<Session> past})> load() async =>
      (current: null, past: const <Session>[]);
  @override
  Future<void> save({Session? current, required List<Session> past}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late _LiveAudio audio;
  late StorageService storage;

  List<CameraAudioState> cameras() =>
      container.read(audioPlayerProvider).value!.cameras;
  List<String> ids() => cameras().map((c) => c.cameraId).toList();
  Set<String> selected() =>
      container.read(cameraNotifierProvider).value!.selectedIds;

  /// Let queued microtasks and zero timers run (the add is queued).
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

  setUp(() async {
    storage = StorageService.inMemory();
    container = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(storage),
      audioPlayerProvider.overrideWith(() => audio = _LiveAudio()),
      cameraNotifierProvider.overrideWith(_Cameras.new),
      sessionHistoryRepositoryProvider.overrideWithValue(_MemoryRepo()),
    ]);
    container.listen(audioPlayerProvider, (_, _) {});
    await container.read(audioPlayerProvider.future);
    await container.read(cameraNotifierProvider.future);
    await container.read(sessionHistoryProvider.future);
    await container.read(audioHandlerProvider.future);
    await container
        .read(sessionHistoryProvider.notifier)
        .beginSession([(id: 'a', name: 'Nursery')]);
  });

  tearDown(() => container.dispose());

  group('the quality of a picture', () {
    CameraAudioState room(String id, {String from = 'home'}) =>
        CameraAudioState(
          cameraId: id,
          cameraName: id,
          connectionStatus: CameraConnectionStatus.playing,
          errorMessage: 'mic is off',
          activeQuality: 'low',
          activeStreamUrl: '$from/low',
          availableQualities: const {
            'low': 'home/low',
            'medium': 'home/medium',
            'high': 'home/high',
          },
          remoteQualities: const {
            'low': 'vpn/low',
            'medium': 'vpn/medium',
            'high': 'vpn/high',
          },
        );
    SettingsNotifier settings() => container.read(settingsProvider.notifier);

    setUp(() => audio.show([room('a'), room('b')]));

    test('Auto shows the best, and the sound stays where it is', () {
      expect(audio.pictureSource('a'), 'home/high');
      final card = cameras().first;
      expect(card.pictureQuality, 'high');
      expect(card.activeQuality, 'low');
      expect(card.activeStreamUrl, 'home/low');
      expect(card.connectionStatus, CameraConnectionStatus.playing);
      expect(card.errorMessage, 'mic is off');
    });

    test('Auto is low while battery saver is on, a choice is a choice', () {
      settings()
        ..setBatterySaverMode(true)
        ..setQuality('b', 'high');
      expect(audio.pictureSource('a'), 'home/low');
      expect(audio.pictureSource('b'), 'home/high');
      settings().setBatterySaverMode(false);
      expect(audio.pictureSource('a'), 'home/high');
    });

    test('a choice applies to its own room and ends with Auto', () {
      settings().setQuality('a', 'medium');
      expect(audio.pictureSource('a'), 'home/medium');
      expect(audio.pictureSource('b'), 'home/high');
      settings().setQuality('a', null);
      expect(audio.pictureSource('a'), 'home/high');
    });

    test('sound lost in one room makes the pictures of all on Auto small', () {
      settings().setQuality('b', 'high');
      expect(audio.pictureSource('a'), 'home/high');
      audio.recordMissed('b', 6);
      expect(audio.pictureSource('a'), 'home/low');
      expect(audio.pictureSource('b'), 'home/high');
    });

    test('begins small right after sound was lost, and from outside', () {
      audio.show([room('a', from: 'vpn'), room('b')]);
      expect(audio.pictureSource('a'), 'vpn/low');
      audio.recordMissed('a', 6);
      expect(audio.pictureSource('b'), 'home/low');
    });

    test('a room that left has none', () {
      expect(audio.pictureSource('gone'), isNull);
    });
  });

  group('starting', () {
    setUp(() async {
      container.read(cameraNotifierProvider.notifier).toggleCamera('b');
      await audio.stopMonitoringAndCleanup();
    });

    test('a stop while connecting opens no further room', () async {
      final start = audio.startMonitoring();
      await settle();
      expect(audio.connects.keys, ['a']);
      final stop = audio.stopMonitoringAndCleanup();
      audio.connects['a']!.complete(CameraConnectionStatus.playing);
      await Future.wait([start, stop]);
      expect(audio.connects.keys, ['a']);
      expect(cameras(), isEmpty);
    });

    test('two starts at once open every room once', () async {
      final opened = <String>[];
      final starts = [audio.startMonitoring(), audio.startMonitoring()];
      for (final id in ['a', 'b']) {
        await settle();
        opened.add(audio.connects.keys.last);
        audio.connects[id]!.complete(CameraConnectionStatus.playing);
      }
      await Future.wait(starts);
      expect(opened, ['a', 'b']);
      expect(ids(), ['a', 'b']);
    });
  });

  group('starting shows every room at once', () {
    late Future<void> start;

    setUp(() async {
      container.read(cameraNotifierProvider.notifier).toggleCamera('b');
      await audio.stopMonitoringAndCleanup();
      await storage.write('mix_state',
          '{"a":{"volume":30,"muted":true},"b":{"volume":55,"muted":true}}');
    });

    Future<void> begin({bool audible = false}) async {
      start = audio.startMonitoring(audible: audible);
      await settle();
    }

    void done(String id) =>
        audio.connects[id]!.complete(CameraConnectionStatus.playing);

    test('connecting, with volume and mute of last time', () async {
      await begin();
      expect(ids(), ['a', 'b']);
      expect(cameras().map((c) => c.connectionStatus),
          everyElement(CameraConnectionStatus.connecting));
      expect(cameras().map((c) => c.volume), [30, 55]);
      expect(cameras().map((c) => c.isMuted), [true, true]);

      done('a');
      await settle();
      expect(cameras().map((c) => c.isLive), [true, false]);
      expect(cameras().first.volume, 30);
      done('b');
      await start;
      expect(cameras().every((c) => c.isLive), isTrue);
    });

    test('in the order the user gave them', () async {
      container.read(settingsProvider.notifier).setCameraOrder(['b', 'a']);
      await begin();
      expect(ids(), ['b', 'a']);
      done('b');
      await settle();
      done('a');
      await start;
      expect(ids(), ['b', 'a']);
    });

    test('a room removed before its turn is never opened', () async {
      await begin();
      await audio.removeCamera('b');
      done('a');
      await start;
      expect(ids(), ['a']);
      expect(audio.connects.keys, ['a']);
    });

    test('a room removed while it connects stays gone', () async {
      await begin();
      await audio.removeCamera('a');
      expect(ids(), ['b']);
      done('a');
      await settle();
      done('b');
      await start;
      expect(ids(), ['b']);
    });

    test('a room added meanwhile joins after the others', () async {
      await begin();
      final add = audio.addCameraToSession('c');
      expect(ids(), ['a', 'b', 'c']);
      for (final id in ['a', 'b', 'c']) {
        done(id);
        await settle();
      }
      await Future.wait([start, add]);
      expect(cameras().every((c) => c.isLive), isTrue);
    });

    test('all muted becomes audible, unless muted again meanwhile', () async {
      await begin(audible: true);
      expect(cameras().map((c) => c.isMuted), [false, false]);
      audio.muteAll();
      done('a');
      await settle();
      done('b');
      await start;
      expect(cameras().map((c) => c.isMuted), [true, true]);
    });

    test('a stop takes every card away', () async {
      await begin();
      final stop = audio.stopMonitoringAndCleanup();
      done('a');
      await Future.wait([start, stop]);
      expect(ids(), isEmpty);
      expect(audio.connects.keys, ['a']);
    });
  });

  group('adding a camera to a live session', () {
    test('its card is there at once, connecting, next to untouched ones',
        () async {
      final add = audio.addCameraToSession('b');

      // No await in between: the card must not wait for the stream.
      expect(ids(), ['a', 'b']);
      expect(cameras().last.cameraName, 'Kitchen');
      expect(
          cameras().last.connectionStatus, CameraConnectionStatus.connecting);
      expect(identical(cameras().first, _nursery), isTrue);

      await settle();
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await add;
      expect(ids(), ['a', 'b']);
      expect(cameras().last.isLive, isTrue);
      expect(cameras().last.activeStreamUrl, 'rtsps://x/b');
    });

    test('it can be muted and turned down before it has a player', () async {
      final add = audio.addCameraToSession('b');
      await settle();
      audio.setVolume(1, 40);
      audio.toggleMute(1);
      expect(cameras().last.volume, 40);
      expect(cameras().last.isMuted, isTrue);
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await add;
      expect(cameras().last.isLive, isTrue);
      expect(cameras().last.volume, 40);
      expect(cameras().last.isMuted, isTrue);
    });

    test('a second add shows up while the first is still connecting',
        () async {
      final first = audio.addCameraToSession('b');
      final second = audio.addCameraToSession('c');
      expect(ids(), ['a', 'b', 'c']);

      await settle();
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await first;
      await settle();
      audio.connects['c']!.complete(CameraConnectionStatus.playing);
      await second;
      expect(cameras().every((c) => c.isLive), isTrue);
    });

    test('adding the same camera twice opens it once', () async {
      final first = audio.addCameraToSession('b');
      final again = audio.addCameraToSession('b');
      expect(ids(), ['a', 'b']);
      await settle();
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await Future.wait([first, again]);
      expect(ids(), ['a', 'b']);
    });

    test('a failed connect keeps the card and says why', () async {
      await storage.write('mix_state', '{"b":{"volume":40,"muted":false}}');
      final add = audio.addCameraToSession('b');
      await settle();
      audio.connects['b']!.complete(CameraConnectionStatus.error);
      await add;
      expect(cameras().last.isError, isTrue);
      expect(cameras().last.errorMessage, 'no route');
      expect(cameras().last.volume, 40);
    });

    test('the saved volume and mute are restored', () async {
      await storage.write('mix_state', '{"b":{"volume":30,"muted":true}}');
      final add = audio.addCameraToSession('b');
      await settle();
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await add;
      expect(cameras().last.volume, 30);
      expect(cameras().last.isMuted, isTrue);
    });

    test('selection and session record it straight away', () async {
      unawaited(audio.addCameraToSession('b'));
      expect(selected(), {'a', 'b'});
      expect(
        container
            .read(sessionHistoryProvider)
            .value!
            .current!
            .cameras
            .map((c) => c.name),
        ['Nursery', 'Kitchen'],
      );
    });

    test('is ignored without a live session', () async {
      await audio.removeCamera('a');
      await audio.addCameraToSession('b');
      expect(ids(), isEmpty);
      expect(audio.connects, isEmpty);
    });
  });

  group('removing a camera', () {
    test('while it is still connecting, it stays gone', () async {
      final add = audio.addCameraToSession('b');
      await settle();
      await audio.removeCamera('b');
      expect(ids(), ['a']);
      expect(selected(), {'a'});

      // The connect finishes late: it must not resurrect the card.
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await add;
      expect(ids(), ['a']);
    });

    test('before its turn to connect comes, it is never opened', () async {
      final first = audio.addCameraToSession('b');
      final second = audio.addCameraToSession('c');
      await settle();
      await audio.removeCamera('c');
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await Future.wait([first, second]);
      expect(ids(), ['a', 'b']);
      expect(audio.connects.keys, ['b']);
    });
  });

  test('Stop abandons a camera that is still connecting', () async {
    final add = audio.addCameraToSession('b');
    await settle();
    final stop = audio.stopMonitoringAndCleanup();
    expect(ids(), ['a'], reason: 'the joining card goes at once');

    audio.connects['b']!.complete(CameraConnectionStatus.error);
    await Future.wait([add, stop]);
    expect(ids(), isEmpty);
    expect(selected(), {'a', 'b'}, reason: 'still picked for next time');
  });

  group('notification label', () {
    String? label() =>
        container.read(audioHandlerProvider).value!.mediaItem.value?.artist;

    test('follows cameras added to and removed from the session', () async {
      final add = audio.addCameraToSession('b');
      await settle();
      expect(label(), 'Monitoring: Nursery, Kitchen');
      audio.connects['b']!.complete(CameraConnectionStatus.playing);
      await add;
      await audio.removeCamera('b');
      await settle();
      expect(label(), 'Monitoring: Nursery');
    });
  });

  group('mergePolledLevels', () {
    const live = CameraAudioState(
      cameraId: 'a',
      cameraName: 'Nursery',
      connectionStatus: CameraConnectionStatus.playing,
      volume: 70,
    );
    final polled = {
      'a': live.copyWith(audioLevel: 0.6, levelHistory: const [0.6]),
    };

    test('writes the reading onto the latest state', () {
      final latest = MonitoringState(cameras: [live.copyWith(volume: 20)]);
      final merged = mergePolledLevels(latest, polled).cameras.single;
      expect(merged.audioLevel, 0.6);
      expect(merged.levelHistory, [0.6]);
      expect(merged.volume, 20, reason: 'a change made mid-poll must survive');
    });

    test('keeps a camera added while the poll was reading', () {
      const added = CameraAudioState(
        cameraId: 'b',
        cameraName: 'Kitchen',
        connectionStatus: CameraConnectionStatus.connecting,
      );
      final merged = mergePolledLevels(
          const MonitoringState(cameras: [live, added]), polled);
      expect(merged.cameras.map((c) => c.cameraId), ['a', 'b']);
    });

    test('does not bring back a camera removed while it was reading', () {
      expect(mergePolledLevels(const MonitoringState(), polled).cameras,
          isEmpty);
    });

    test('leaves a camera alone that dropped while it was reading', () {
      final dropped = live.copyWith(
          connectionStatus: CameraConnectionStatus.reconnecting);
      final merged =
          mergePolledLevels(MonitoringState(cameras: [dropped]), polled);
      expect(merged.cameras.single.isReconnecting, isTrue);
      expect(merged.cameras.single.audioLevel, 0.0);
    });
  });
}
