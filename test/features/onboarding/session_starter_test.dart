import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_starter.dart';
import 'package:rtsp_mixer/features/monitoring/services/audio_handler.dart';

import 'setup_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SetupHarness> signedIn(String selected) async {
    final app = SetupHarness(stored: {
      ...SetupHarness.consoleUser,
      'was_monitoring': 'true',
      'selected_cameras': selected,
    });
    addTearDown(app.container.dispose);
    await app.container.read(authNotifierProvider.future);
    await app.container.read(cameraNotifierProvider.future);
    await app.container.read(setupAudio.future);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await app.storage.delete('was_monitoring');
    return app;
  }

  test('a start remembers that it runs, a stop forgets it', () async {
    final app = await signedIn('["a"]');
    final starter = app.container.read(sessionStarterProvider);
    expect(await starter.start(), isTrue);
    expect(await app.storage.read('was_monitoring'), 'true');
    await starter.stop();
    expect(await app.storage.read('was_monitoring'), isNull);
    expect(app.player.state.value!.cameras, isEmpty);
  });

  test('nothing selected clears the wish to resume', () async {
    final app = await signedIn('[]');
    expect(app.container.read(authNotifierProvider).value!.resumeMonitoring,
        isTrue);
    expect(await app.container.read(sessionStarterProvider).start(), isFalse);
    expect(app.container.read(authNotifierProvider).value!.resumeMonitoring,
        isFalse);
  });

  test('a stop while connecting wins, and the next start works', () async {
    final app = await signedIn('["a"]');
    final starter = app.container.read(sessionStarterProvider);
    app.player.connecting = Completer();
    final first = starter.start();
    await Future<void>.delayed(Duration.zero);
    final stopped = starter.stop();
    final second = starter.start();
    app.player.connecting!.complete();
    expect(await first, isFalse);
    await stopped;
    expect(await second, isTrue);
    expect(app.player.calls, ['start', 'stop', 'stop', 'start']);
    expect(app.player.state.value!.cameras, hasLength(1));
  });

  test('a second start leaves a running session alone', () async {
    final app = await signedIn('["a"]');
    final starter = app.container.read(sessionStarterProvider);
    expect(await Future.wait([starter.start(), starter.start()]), [true, true]);
    expect(app.player.calls, isNot(contains('stop')));
  });

  test('"Start listening" is never a night of silence', () async {
    final app = await signedIn('["a"]');
    final starter = app.container.read(sessionStarterProvider);
    final handler = await app.container.read(audioHandlerProvider.future);
    app.player.startMuted = true;
    bool muted() => app.player.state.value!.cameras.single.isMuted;

    // Coming back by itself leaves the rooms as they were, and says so.
    await starter.start();
    expect(muted(), isTrue);
    expect(handler.playbackState.value.playing, isFalse);
    expect(handler.mediaItem.value!.title, 'Paused');
    await starter.stop();

    await starter.start(audible: true);
    expect(muted(), isFalse);
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.mediaItem.value!.title, 'Listening');
  });

  test('sound survives a foreground service that fails', () async {
    final app = await signedIn('["a"]');
    final failing = Provider((ref) => SessionStarter(ref,
        keepAlive: (names, {title = ''}) async => throw StateError('no')));
    expect(await app.container.read(failing).start(), isTrue);
    expect(await app.storage.read('was_monitoring'), 'true');
  });
}
