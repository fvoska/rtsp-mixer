import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/about/news.dart';
import 'package:rtsp_mixer/features/about/providers/whats_new_provider.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';

import '../../support/logging.dart';
import '../onboarding/setup_harness.dart';
import 'news_fixtures.dart';

/// Answers when it is told to.
class _SlowStorage extends HarnessStorage {
  Completer<void>? reads;
  Completer<void>? writes;

  @override
  Future<String?> read(String key) async {
    await reads?.future;
    return super.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await writes?.future;
    return super.write(key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installAppLoggerTestIsolation();
  setUp(() => runVersion('2.3.0'));

  const user = {...SetupHarness.consoleUser, 'onboarding_done': 'true'};

  Future<SetupHarness> start(Map<String, String> stored,
      {Future<String> Function()? changelog, StorageService? storage}) async {
    final app = SetupHarness(
        storage: storage,
        stored: {...user, ...stored},
        changelog: changelog ?? () async => newsChangelog);
    addTearDown(app.container.dispose);
    await app.container.read(authNotifierProvider.future);
    return app;
  }

  Future<bool> take(ProviderContainer c) =>
      c.read(whatsNewProvider.notifier).take();
  Future<String?> last(SetupHarness app) => app.storage.read(kLastVersionKey);

  test('is handed out once after an update', () async {
    final app = await start({kLastVersionKey: '2.1.0'});
    expect(await take(app.container), isTrue);
    final news = app.container.read(whatsNewProvider)!;
    expect(news.version, '2.3.0');
    expect(news.items[NewsKind.added], ['Add C', 'Add B']);
    expect(await last(app), '2.3.0');
    expect(await take(app.container), isFalse);

    final again = await start({kLastVersionKey: (await last(app))!});
    expect(await take(again.container), isFalse);
  });

  test('without a last version tells what the running one brought', () async {
    final app = await start({});
    expect(await take(app.container), isTrue);
    expect(app.container.read(whatsNewProvider)!.items, {
      NewsKind.added: ['Add C'],
    });
  });

  test('says nothing about an update without news, and remembers it',
      () async {
    runVersion('2.0.0');
    final app = await start({kLastVersionKey: '1.9.0'});
    expect(await take(app.container), isFalse);
    expect(await last(app), '2.0.0');
  });

  for (final running in ['2.3.0', '2.2.0', '0.0.0-dev']) {
    test('$running after 2.4.0 is no update', () async {
      runVersion(running);
      final app = await start({kLastVersionKey: '2.4.0'});
      expect(await take(app.container), isFalse);
      expect(await last(app), '2.4.0');
    });
  }

  test('a build without a real version is not taken for the last one',
      () async {
    runVersion('0.0.0-dev');
    final app = await start({});
    expect(await take(app.container), isFalse);
    expect(await last(app), isNull,
        reason: 'the next release would tell the whole changelog');
  });

  final goingOn = {
    'a session': {'was_monitoring': 'true'},
    'sharing the microphone': {
      'peer_host_config': jsonEncode({'hostId': 'x', 'autoResume': true}),
    },
  };
  for (final MapEntry(key: what, value: stored) in goingOn.entries) {
    test('waits for another start while $what goes on', () async {
      final app = await start({kLastVersionKey: '2.1.0', ...stored});
      expect(await take(app.container), isFalse);
      expect(await last(app), '2.1.0');
    });
  }

  test('a session that begins while it loads goes first', () async {
    final text = Completer<String>();
    final app =
        await start({kLastVersionKey: '2.1.0'}, changelog: () => text.future);
    await app.container.read(audioPlayerProvider.future);
    final taking = take(app.container);
    await Future<void>.delayed(Duration.zero);
    app.player
        .show([const CameraAudioState(cameraId: 'a', cameraName: 'Nursery')]);
    text.complete(newsChangelog);
    expect(await taking, isFalse);
    expect(app.container.read(whatsNewProvider), isNull);
    expect(await last(app), '2.1.0');
  });

  test('a session that begins at the last moment goes first', () async {
    final storage = _SlowStorage();
    final text = Completer<String>();
    final app = await start({kLastVersionKey: '2.1.0'},
        changelog: () => text.future, storage: storage);
    await app.container.read(audioPlayerProvider.future);
    final taking = take(app.container);
    await Future<void>.delayed(Duration.zero);
    storage.reads = Completer();
    text.complete(newsChangelog);
    await Future<void>.delayed(Duration.zero);
    app.player
        .show([const CameraAudioState(cameraId: 'a', cameraName: 'Nursery')]);
    storage.reads!.complete();
    expect(await taking, isFalse);
    expect(await last(app), '2.1.0');
  });

  test('is not held up by writing the version down', () async {
    final storage = _SlowStorage();
    final app = await start({kLastVersionKey: '2.1.0'}, storage: storage);
    storage.writes = Completer();
    expect(await take(app.container).timeout(const Duration(seconds: 1)),
        isTrue);
  });

  test('a changelog that cannot be read costs only the page', () async {
    final app = await start({kLastVersionKey: '2.1.0'},
        changelog: () async => throw StateError('gone'));
    expect(await take(app.container), isFalse);
  });

  test('without the version of the app there is nothing to say', () async {
    runVersion('');
    final app = await start({kLastVersionKey: '2.1.0'});
    expect(await take(app.container), isFalse);
    expect(await last(app), '2.1.0');
  });
}
