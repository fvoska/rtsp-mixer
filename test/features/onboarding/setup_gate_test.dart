import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/about/providers/whats_new_provider.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/onboarding/models/setup_gate_state.dart';
import 'package:rtsp_mixer/features/onboarding/providers/setup_gate.dart';

import '../about/news_fixtures.dart';
import 'setup_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What a start with [stored] on the phone leads to.
  Future<(SetupGateState, SetupHarness)> start(
      Map<String, String> stored) async {
    final app = SetupHarness(stored: stored);
    addTearDown(app.container.dispose);
    app.container.listen(setupGateProvider, (_, _) {});
    expect(app.container.read(setupGateProvider).phase, SetupPhase.deciding);
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return (app.container.read(setupGateProvider), app);
  }

  const chosen = {'selected_cameras': '["a"]'};
  const listening = {'was_monitoring': 'true'};

  test('a fresh install starts with the look', () async {
    final (gate, app) = await start({});
    expect(gate.phase, SetupPhase.open);
    expect(gate.entry.step, SetupStep.look);
    expect(await app.flag, 'false');
  });

  const done = {'onboarding_done': 'true'};
  final people = [
    ('a console', SetupHarness.consoleUser),
    ('RTSP cameras only', SetupHarness.rtspUser),
    ('a paired phone only', SetupHarness.pairedPhone),
    ('no console and no cameras left', {'auth_mode': 'manual'}),
  ];

  group('set up in this version, never sees the flow:', () {
    for (final (who, stored) in people) {
      test(who, () async {
        final (gate, app) = await start({...stored, ...done});
        expect(gate.phase, SetupPhase.done);
        expect(await app.flag, 'true');
      });
    }
  });

  group('after an update from before the looks,', () {
    for (final (who, stored) in people) {
      test('someone with $who is only asked for the look', () async {
        final (gate, app) = await start(stored);
        expect(gate.phase, SetupPhase.open);
        expect(gate.entry.step, SetupStep.look);
        expect(gate.entry.onlyLook, isTrue);
        expect(await app.flag, 'look', reason: 'asked again if closed here');
        expect(
            app.container.read(authNotifierProvider).value!.isAuthenticated,
            isTrue);

        app.container.read(setupGateProvider.notifier).finish();
        await Future<void>.delayed(Duration.zero);
        expect(app.container.read(setupGateProvider).phase, SetupPhase.done);
        expect(await app.flag, 'true');
      });
    }

    test('a running session goes first, the question waits', () async {
      const before = {
        ...SetupHarness.consoleUser,
        ...chosen,
      };
      final (gate, app) = await start({...before, ...listening});
      expect(gate.phase, SetupPhase.done);
      expect(await app.flag, 'look');

      final (next, _) = await start({...before, 'onboarding_done': 'look'});
      expect(next.phase, SetupPhase.open);
      expect(next.entry.onlyLook, isTrue);
    });

    test('a look chosen in Settings meanwhile answers the question', () async {
      final (_, app) = await start(
          {...SetupHarness.consoleUser, ...chosen, ...listening});
      app.container.read(settingsProvider.notifier).setLook(AppLook.plain);
      await Future<void>.delayed(Duration.zero);
      expect(await app.flag, 'true');
    });
  });

  group('the version that ran last', () {
    setUp(() => runVersion('2.3.0'));
    Future<String?> last(SetupHarness app) => app.storage.read(kLastVersionKey);

    test('is written down by a fresh install', () async {
      final (_, app) = await start({});
      expect(await last(app), '2.3.0');
    });

    test('stays unknown while someone who updated is asked for the look',
        () async {
      final (_, app) = await start(SetupHarness.consoleUser);
      expect(await last(app), isNull);
    });

    test('is still known after signing out', () async {
      final (_, app) = await start(
          {...SetupHarness.consoleUser, ...done, kLastVersionKey: '2.3.0'});
      await app.container.read(authNotifierProvider.notifier).logout();
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(await last(app), '2.3.0');
    });
  });

  group('left half-way:', () {
    const begun = {'onboarding_done': 'false'};
    test('not signed in starts over', () async {
      final (gate, _) = await start(begun);
      expect((gate.phase, gate.entry.step), (SetupPhase.open, SetupStep.look));
    });

    test('signed in goes on with the rooms', () async {
      final (gate, _) = await start({...SetupHarness.consoleUser, ...begun});
      expect((gate.phase, gate.entry.step), (SetupPhase.open, SetupStep.rooms));
    });

    test('a phone paired without the sign-in saved goes on with the rooms',
        () async {
      final (gate, app) = await start({...SetupHarness.pairedPhone, ...begun});
      expect((gate.phase, gate.entry.step), (SetupPhase.open, SetupStep.rooms));
      expect(app.container.read(authNotifierProvider).value!.isManualMode,
          isTrue);
    });

    test('a session that was running outranks the setup', () async {
      final (gate, app) = await start(
          {...SetupHarness.consoleUser, ...begun, ...chosen, ...listening});
      expect(gate.phase, SetupPhase.done);
      expect(await app.flag, 'true');
      expect(
          app.container.read(authNotifierProvider).value!.resumeMonitoring,
          isTrue);
    });
  });

  group('microphone phones:', () {
    final used = {
      'peer_host_config': jsonEncode({'hostId': 'x', 'autoResume': false,
        'paired': [{'id': 'm', 'name': 'Monitor', 'tokenHash': 'h', 'pairedAt': 0}]}),
    };
    test('one from before this version is recognised', () async {
      final (gate, app) = await start(used);
      expect(gate.phase, SetupPhase.microphone);
      expect(await app.flag, 'microphone');
    });

    test('the config every install gets does not make one', () async {
      final (gate, _) = await start({
        'peer_host_config':
            jsonEncode({'hostId': 'x', 'autoResume': false, 'paired': []}),
      });
      expect(gate.phase, SetupPhase.open);
    });
  });

  test('a lost key asks for the source again, not for the look', () async {
    final (gate, _) = await start({'onboarding_done': 'true'});
    expect((gate.phase, gate.entry.step), (SetupPhase.open, SetupStep.source));
  });

  test('broken storage does not lock anyone out', () async {
    final (gate, _) = await start({
      ...SetupHarness.consoleUser,
      ...listening,
      'onboarding_done': 'false',
      'selected_cameras': 'not json',
    });
    expect(gate.phase, SetupPhase.done);
  });

  group('signing in from inside', () {
    test('a refusal leaves the sign-in that was there', () async {
      final (_, app) = await start({...SetupHarness.consoleUser, ...done});
      final gate = app.container.read(setupGateProvider.notifier);
      final refused = await gate.signIn(FakeConsole.goodHost, 'wrong');
      expect(refused!.errorType!.name, 'invalidCredentials');
      final auth = app.container.read(authNotifierProvider).value!;
      expect(auth.host, FakeConsole.goodHost);
      expect(app.console.key, FakeConsole.goodKey);
      expect(app.container.read(setupGateProvider).phase, SetupPhase.done);
    });

    test('a success opens nothing by itself', () async {
      final (_, app) = await start({});
      final gate = app.container.read(setupGateProvider.notifier);
      expect(await gate.signIn(FakeConsole.goodHost, FakeConsole.goodKey),
          isNull);
      expect(app.container.read(setupGateProvider).phase, SetupPhase.open);
      expect(await app.flag, 'false');
    });
  });
}
