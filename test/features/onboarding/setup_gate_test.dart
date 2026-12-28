import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/onboarding/models/setup_gate_state.dart';
import 'package:rtsp_mixer/features/onboarding/providers/setup_gate.dart';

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

  group('never sees the flow:', () {
    for (final (who, stored) in [
      ('someone with a console', SetupHarness.consoleUser),
      ('someone with RTSP cameras only', SetupHarness.rtspUser),
      ('someone with a paired phone only', SetupHarness.pairedPhone),
      (
        'someone who did without a console and has no cameras left',
        {'auth_mode': 'manual'}
      ),
      (
        'someone who finished it',
        {...SetupHarness.consoleUser, 'onboarding_done': 'true'}
      ),
    ]) {
      test(who, () async {
        final (gate, app) = await start(stored);
        expect(gate.phase, SetupPhase.done);
        expect(await app.flag, 'true');
        expect(
            app.container.read(authNotifierProvider).value!.isAuthenticated,
            isTrue);
      });
    }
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
      final (_, app) = await start(SetupHarness.consoleUser);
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
