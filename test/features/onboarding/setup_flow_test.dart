import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';
import 'package:rtsp_mixer/features/onboarding/helpers/setup_again.dart';
import 'package:rtsp_mixer/features/onboarding/screens/setup_screen.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_host_provider.dart';
import 'package:rtsp_mixer/features/peer/screens/host_screen.dart';
import 'package:rtsp_mixer/features/peer/screens/pair_screen.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_channel.dart';
import 'package:rtsp_mixer/features/settings/screens/settings_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel.dart';

import 'setup_harness.dart';

const _look = 'Hear every room from this phone';
const _newLooks = 'Roomtone has two new looks';
const _done = {'onboarding_done': 'true'};
const _source = 'Where is the sound?';
const _console = 'Connect your console';
const _rooms = 'Which rooms?';
const _batteries = 'Put the batteries in';
const _check = 'Make some noise in each\u00a0room';

void main() {
  final monitor = find.byType(MonitoringScreen);

  Future<SetupHarness> open(
    WidgetTester tester, {
    Map<String, String> stored = const {},
    FakeConsole? console,
    FakePermissions? permissions,
  }) async {
    final app = SetupHarness(
        stored: stored, console: console, permissions: permissions);
    await app.open(tester);
    return app;
  }

  /// From the first screen to the list of rooms.
  Future<void> signIn(WidgetTester tester) async {
    await tester.tapOn('Playful');
    await tester.tapOn('UniFi Protect');
    await tester.enterText(tester.field('Console address'), '10.0.0.1');
    await tester.enterText(tester.field('API key'), FakeConsole.goodKey);
    await tester.tapOn('Connect');
  }

  Future<void> toCheck(WidgetTester tester) async {
    await signIn(tester);
    await tester.tapOn('Nursery');
    await tester.tapOn('Kitchen');
    await tester.tapOn('Add 2 rooms');
  }

  testWidgets('a new install goes from the look to listening', (tester) async {
    final app = await open(tester);
    expect(find.text(_look), findsOneWidget);

    await tester.tapOn('Plain');
    expect(app.container.read(settingsProvider).look, AppLook.plain);
    expect(find.text(_source), findsOneWidget);
    expect(find.text('2 of 5'), findsOneWidget);
    await tester.goBack();
    expect(find.text(_look), findsOneWidget);

    await signIn(tester);
    expect(find.text(_rooms), findsOneWidget,
        reason: 'signed in, but the flow is not over');
    expect(app.container.read(authNotifierProvider).value!.isAuthenticated,
        isTrue);
    expect(find.text('Your console has 2 cameras.'), findsOneWidget);
    expect(find.text('Off'), findsNWidgets(2));
    // Nothing chosen: no way on.
    await tester.tapOn('Pick at least one');
    expect(find.text(_rooms), findsOneWidget);

    await tester.tapOn('Nursery');
    expect(find.text('Will listen'), findsOneWidget);
    await tester.tapOn('Add 1 room');
    expect(find.text(_check), findsOneWidget);
    expect(find.byType(ToyChannel), findsOneWidget);
    expect(app.player.state.value!.cameras.single.cameraName, 'Nursery');
    expect(await app.storage.read('was_monitoring'), 'true');
    expect(await app.flag, 'false');

    await tester.tapOn('Start listening');
    expect(monitor, findsOneWidget);
    expect(find.byType(SetupScreen), findsNothing);
    expect(app.location, '/monitoring');
    expect(app.player.calls, isNot(contains('stop')));
    expect(app.player.state.value!.cameras, isNotEmpty);
    expect(await app.flag, 'true');
    await app.close(tester);
  });

  testWidgets('people who use the app land on the monitor', (tester) async {
    for (final stored in [
      SetupHarness.consoleUser,
      SetupHarness.rtspUser,
      SetupHarness.pairedPhone,
    ]) {
      final app = SetupHarness(stored: {...stored, ..._done});
      await app.open(tester);
      expect(app.location, '/monitoring');
      expect(monitor, findsOneWidget);
      await app.close(tester);
    }
  });

  testWidgets('after an update only the look is asked, and only once',
      (tester) async {
    const stored = {
      ...SetupHarness.consoleUser,
      'selected_cameras': '["a"]',
      'app_settings': '{"batterySaverMode":true}',
    };
    for (final (name, look) in [
      ('Playful', AppLook.toy),
      ('Plain', AppLook.plain),
    ]) {
      final app = await open(tester, stored: stored);
      expect(find.text(_newLooks), findsOneWidget);
      expect(monitor, findsNothing);
      await tester.tapOn(name);
      expect(app.location, '/monitoring');
      expect(monitor, findsOneWidget);
      expect(await app.flag, 'true');
      final settings = app.container.read(settingsProvider);
      expect((settings.look, settings.batterySaverMode), (look, true));
      expect(await app.storage.read('selected_cameras'), '["a"]');
      expect(app.container.read(authNotifierProvider).value!.isAuthenticated,
          isTrue);
      await app.close(tester);
    }
  });

  testWidgets('after an update a session that was running just goes on',
      (tester) async {
    final app = await open(tester, stored: const {
      ...SetupHarness.consoleUser,
      'selected_cameras': '["a"]',
      'was_monitoring': 'true',
    });
    expect(app.location, '/monitoring');
    expect(app.player.calls, ['start']);
    expect(await app.flag, 'look');
    await app.close(tester);
  });

  testWidgets('after an update with a refused key: the key, then the look',
      (tester) async {
    final console = FakeConsole()..revoked = true;
    final app =
        await open(tester, stored: SetupHarness.consoleUser, console: console);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text(_console), findsOneWidget);
    expect(find.text('10.0.0.1'), findsOneWidget);
    console.revoked = false;
    await tester.enterText(tester.field('API key'), FakeConsole.goodKey);
    await tester.tapOn('Connect');
    expect(find.text(_newLooks), findsOneWidget);
    await tester.tapOn('Plain');
    expect(app.location, '/monitoring');
    expect(await app.flag, 'true');
    await app.close(tester);
  });

  testWidgets('no other screen shows before storage has answered',
      (tester) async {
    final app = SetupHarness(stored: {...SetupHarness.consoleUser, ..._done});
    await tester.pumpWidget(const SizedBox());
    final seen = <String>{};
    app.router.routerDelegate.addListener(() => seen.add(app.location));
    await app.open(tester);
    expect(seen.difference({'/start', '/monitoring'}), isEmpty);
    await app.close(tester);
  });

  group('connecting', () {
    testWidgets('a wrong address is said under the address', (tester) async {
      final app = await open(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('UniFi Protect');
      await tester.tapOn('Connect');
      expect(find.text('Fill this in'), findsNWidgets(2));

      await tester.enterText(
          tester.field('Console address'), 'https://10.9.9.9/');
      await tester.enterText(tester.field('API key'), 'good-key');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(find.text(_console), findsOneWidget);
      expect(
        find.descendant(
          of: tester.field('Console address'),
          matching: find.textContaining('10.9.9.9 does not answer'),
        ),
        findsOneWidget,
      );
      expect(find.text('https://10.9.9.9/'), findsOneWidget);
      expect(find.text('good-key'), findsOneWidget);

      // Correcting it takes the complaint away, and it works.
      await tester.enterText(tester.field('Console address'), '10.0.0.1');
      await tester.pump();
      expect(find.textContaining('does not answer'), findsNothing);
      await tester.tapOn('Connect');
      expect(find.text(_rooms), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('a wrong key is said under the key, and going back keeps it',
        (tester) async {
      final app = await open(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('UniFi Protect');
      await tester.enterText(tester.field('Console address'), '10.0.0.1');
      await tester.enterText(tester.field('API key'), 'bad');
      await tester.tapOn('Connect');
      expect(
        find.descendant(
          of: tester.field('API key'),
          matching: find.textContaining('does not accept this key'),
        ),
        findsOneWidget,
      );
      await tester.goBack();
      await tester.tapOn('UniFi Protect');
      expect(find.text('10.0.0.1'), findsOneWidget);
      expect(find.textContaining('does not accept'), findsNothing);
      await app.close(tester);
    });

    testWidgets('the log is folded under Details', (tester) async {
      final app = await open(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('UniFi Protect');
      expect(find.byType(SelectableText), findsNothing);
      await tester.tapOn('Details');
      final log = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(log.data, contains('[AUTH]'));
      await app.close(tester);
    });

    testWidgets('a camera by address needs no console', (tester) async {
      final app = await open(tester);
      await tester.tapOn('Plain');
      await tester.tapOn('Another camera');
      await tester.enterText(tester.field('Room name'), 'Workshop');
      await tester.enterText(
          tester.field('Stream address'), 'http://10.0.0.7/');
      await tester.tapOn('Add camera');
      expect(find.textContaining('starts with rtsp://'), findsOneWidget);
      await tester.enterText(
          tester.field('Stream address'), 'rtsp://10.0.0.7/s');
      await tester.tapOn('Add camera');

      expect(find.text(_rooms), findsOneWidget);
      expect(find.text('Workshop'), findsOneWidget);
      expect(find.text('Will listen'), findsOneWidget);
      expect(find.text('Refresh'), findsNothing);
      expect(await app.storage.loadAuthMode(), 'manual');
      await tester.tapOn('Add 1 room');
      expect(find.byType(PlainChannel), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('a console added later keeps the cameras there are, also '
        'when it refuses', (tester) async {
      final app = await open(tester, stored: {
        ...SetupHarness.rtspUser,
        'onboarding_done': 'false',
      });
      expect(find.text('Shed'), findsOneWidget);
      await tester.tapOn('Add another source');
      await tester.tapOn('UniFi Protect');
      await tester.enterText(tester.field('Console address'), '10.0.0.1');
      await tester.enterText(tester.field('API key'), 'bad');
      await tester.tapOn('Connect');
      expect(find.text(_console), findsOneWidget);
      expect(app.container.read(authNotifierProvider).value!.isManualMode,
          isTrue);
      await tester.enterText(
          tester.field('API key'), FakeConsole.goodKey);
      await tester.tapOn('Connect');
      expect(find.text('Shed'), findsOneWidget);
      expect(find.text('Nursery'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('a phone is paired on its own screen', (tester) async {
      final app = await open(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('A spare phone');
      expect(find.byType(PairScreen), findsOneWidget);
      await tester.goBack();
      expect(find.text(_source), findsOneWidget);
      expect(app.container.read(authNotifierProvider).value!.isAuthenticated,
          isFalse);

      await tester.tapOn('A spare phone');
      unawaited(app.container
          .read(cameraNotifierProvider.notifier)
          .addPeerCamera(hostId: 'h', url: 'http://1.2.3.4:1/s', name: 'Attic'));
      await settle(tester);
      app.router.pop();
      await settle(tester);
      expect(find.text(_rooms), findsOneWidget);
      expect(find.text('Attic'), findsOneWidget);
      expect(app.container.read(authNotifierProvider).value!.isManualMode,
          isTrue);
      await app.close(tester);
    });
  });

  group('rooms', () {
    testWidgets('a console without cameras says what to do', (tester) async {
      final console = FakeConsole(cameras: []);
      final app = await open(tester, console: console);
      await signIn(tester);
      expect(find.textContaining('no cameras to show'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Pick at least one'), findsOneWidget);

      console.cameras = [camera('c', 'Porch')];
      await tester.tapOn('Refresh');
      expect(find.text('Porch'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('a camera without RTSP cannot be chosen', (tester) async {
      final app = await open(
        tester,
        console: FakeConsole(cameras: [
          camera('a', 'Nursery'),
          camera('d', 'Front door', rtsp: false),
        ]),
      );
      await signIn(tester);
      expect(find.text('RTSP is off for this camera'), findsOneWidget);
      await tester.tapOn('Front door');
      expect(find.text('Pick at least one'), findsOneWidget);
      await tester.tapOn('Fix this');
      expect(app.location, '/help');
      await tester.goBack();
      expect(find.text(_rooms), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('going back and on again needs no second sign-in',
        (tester) async {
      final app = await open(tester);
      await signIn(tester);
      await tester.goBack();
      expect(find.text(_console), findsOneWidget);
      await tester.goBack();
      await tester.tapOn('Continue without adding');
      expect(find.text(_rooms), findsOneWidget);
      await app.close(tester);
    });
  });

  group('permissions', () {
    testWidgets('each is asked when tapped, and refusing is no dead end',
        (tester) async {
      final permissions = FakePermissions()..grants = false;
      final app = await open(tester, permissions: permissions);
      await toCheck(tester);
      expect(find.text(_batteries), findsOneWidget);
      expect(find.text('5 of 6'), findsOneWidget);
      expect(permissions.asked, isEmpty);

      await tester.tapOn('Allow');
      expect(permissions.asked, ['notification']);
      expect(find.textContaining('nothing tells you when a room drops'),
          findsOneWidget);

      permissions.grants = true;
      await tester.tapOn('Allow', index: 1);
      expect(permissions.asked, ['notification', 'battery']);
      expect(find.text('Allowed'), findsOneWidget);
      await tester.tapOn('Continue anyway');
      expect(find.text(_check), findsOneWidget);
      await tester.goBack();
      expect(find.text(_batteries), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('what was changed in the settings shows on return',
        (tester) async {
      final permissions = FakePermissions();
      final app = await open(tester, permissions: permissions);
      await toCheck(tester);
      expect(find.text('Continue anyway'), findsOneWidget);
      permissions
        ..notification = true
        ..battery = true;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Allowed'), findsNWidgets(2));
      expect(find.text('Continue'), findsOneWidget);
      await app.close(tester);
    });
  });

  group('sound check', () {
    testWidgets('going back stops the session', (tester) async {
      final app = await open(tester);
      await toCheck(tester);
      expect(app.player.state.value!.cameras, hasLength(2));
      await tester.goBack();
      expect(find.text(_rooms), findsOneWidget);
      expect(app.player.calls, ['start', 'stop']);
      expect(app.player.state.value!.cameras, isEmpty);
      expect(await app.storage.read('was_monitoring'), isNull);
      await app.close(tester);
    });

    testWidgets('the system back key does the same', (tester) async {
      final app = await open(tester);
      await toCheck(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(_rooms), findsOneWidget);
      expect(app.player.calls, ['start', 'stop']);
      await app.close(tester);
    });

    testWidgets('going back while the rooms connect leaves nothing behind',
        (tester) async {
      final app = await open(tester);
      app.container.read(setupAudio);
      app.player.connecting = Completer();
      await toCheck(tester);
      // The channels are there, still connecting.
      expect(find.byType(ToyChannel), findsNWidgets(2));
      await tester.goBack();
      app.player.connecting!.complete();
      await settle(tester);
      expect(app.player.calls.last, 'stop');
      expect(app.player.state.value!.cameras, isEmpty);
      expect(await app.storage.read('was_monitoring'), isNull);
      await app.close(tester);
    });

    testWidgets('listening may start while the rooms still connect',
        (tester) async {
      final app = await open(tester);
      app.container.read(setupAudio);
      app.player.connecting = Completer();
      await toCheck(tester);
      await tester.tapOn('Start listening');
      expect(app.location, '/monitoring');
      app.player.connecting!.complete();
      await settle(tester);
      expect(app.player.calls, isNot(contains('stop')));
      expect(await app.storage.read('was_monitoring'), 'true');
      await app.close(tester);
    });

    testWidgets('help opens on top and the sound goes on', (tester) async {
      final app = await open(tester);
      await toCheck(tester);
      await tester.tapOn('I can’t hear a room');
      expect(app.location, '/help');
      await tester.goBack();
      expect(find.text(_check), findsOneWidget);
      expect(app.player.calls, ['start']);
      await app.close(tester);
    });
  });

  group('coming back', () {
    testWidgets('signed in without rooms goes on with the rooms',
        (tester) async {
      final app = await open(tester);
      await signIn(tester);
      await app.reopen(tester);
      expect(find.text(_rooms), findsOneWidget);
      expect(find.text('Nursery'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('not signed in starts over', (tester) async {
      final app = await open(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('UniFi Protect');
      await app.reopen(tester);
      expect(find.text(_look), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('killed during the sound check, the sound comes back',
        (tester) async {
      final app = await open(tester);
      await toCheck(tester);
      await app.reopen(tester);
      expect(app.location, '/monitoring');
      expect(app.player.calls, ['start']);
      expect(app.player.state.value!.cameras, hasLength(2));
      await app.close(tester);
    });
  });

  testWidgets('signing out asks where the sound is, in the same look',
      (tester) async {
    final app = await open(tester, stored: {
      ...SetupHarness.consoleUser,
      ..._done,
      'app_settings': '{"look":"plain"}',
    });
    expect(app.location, '/monitoring');
    unawaited(app.container.read(authNotifierProvider.notifier).logout());
    await settle(tester);
    expect(find.text(_source), findsOneWidget);
    expect(await app.storage.read('app_settings'), contains('plain'));
    app.router.go('/login');
    await settle(tester);
    expect(app.location, '/welcome');
    await app.close(tester);
  });

  testWidgets('a key the console no longer takes is asked for once',
      (tester) async {
    final console = FakeConsole()..revoked = true;
    final app =
        await open(
            tester,
            stored: {...SetupHarness.consoleUser, ..._done},
            console: console);
    expect(app.location, '/monitoring');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text(_console), findsOneWidget);
    expect(find.text('10.0.0.1'), findsOneWidget);
    expect(find.textContaining('no longer accepts'), findsOneWidget);

    console.revoked = false;
    await tester.enterText(tester.field('API key'), FakeConsole.goodKey);
    await tester.tapOn('Connect');
    expect(app.location, '/monitoring');
    await app.close(tester);
  });

  group('this phone is the microphone', () {
    testWidgets('sharing ends the flow; the next start opens there',
        (tester) async {
      final app = await open(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('This phone is the microphone');
      expect(find.byType(HostScreen), findsOneWidget);
      await tester.goBack();
      expect(find.text(_source), findsOneWidget);
      expect(await app.flag, 'false');

      await tester.tapOn('This phone is the microphone');
      await tester.runAsync(
          () => app.container.read(peerHostProvider.notifier).start());
      await settle(tester);
      expect(find.byType(HostScreen), findsOneWidget);
      expect(await app.flag, 'microphone');

      await tester.runAsync(
          () => app.container.read(peerHostProvider.notifier).stop());
      await app.reopen(tester);
      expect(find.byType(HostScreen), findsOneWidget);
      // And from there it can become something else.
      await tester.goBack();
      expect(find.text(_source), findsOneWidget);
      await tester.tapOn('UniFi Protect');
      expect(find.text(_console), findsOneWidget);
      expect(await app.flag, 'false');
      await app.close(tester);
    });
  });

  group('run setup again', () {
    const running = {
      ...SetupHarness.consoleUser,
      ..._done,
      'selected_cameras': '["a"]',
      'was_monitoring': 'true',
    };

    Future<SetupHarness> again(WidgetTester tester) async {
      final app = await open(tester, stored: running);
      expect(app.player.calls, ['start']);
      app.router.go('/settings');
      await settle(tester);
      unawaited(
          showSetupAgain(tester.element(find.byType(SettingsScreen))));
      await settle(tester);
      expect(find.text(_look), findsOneWidget);
      return app;
    }

    testWidgets('going back leaves everything as it was', (tester) async {
      final app = await again(tester);
      await tester.tapOn('Plain');
      await tester.tapOn('Continue without adding');
      await tester.tapOn('Nursery');
      await tester.tapOn('Kitchen');
      await tester.tapOn('Add 1 room');
      expect(app.player.calls, ['start', 'add b', 'remove a']);
      for (var i = 0; i < 4; i++) {
        await tester.goBack();
      }
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(app.location, '/settings');
      expect(app.container.read(settingsProvider).look, AppLook.toy);
      expect(app.container.read(cameraNotifierProvider).value!.selectedIds,
          {'a'});
      expect(app.player.calls, isNot(contains('stop')));
      expect(app.player.state.value!.cameras.map((c) => c.cameraId), ['a']);
      expect(app.container.read(authNotifierProvider).value!.isAuthenticated,
          isTrue);
      await app.close(tester);
    });

    testWidgets('a wrong key does not sign anyone out', (tester) async {
      final app = await again(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('UniFi Protect');
      await tester.enterText(tester.field('Console address'), '10.0.0.1');
      await tester.enterText(tester.field('API key'), 'bad');
      await tester.tapOn('Connect');
      expect(find.textContaining('does not accept'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tester.goBack();
      }
      expect(app.location, '/settings');
      expect(app.player.calls, ['start']);
      await app.close(tester);
    });

    testWidgets('going through ends on the monitor, still playing',
        (tester) async {
      final app = await again(tester);
      await tester.tapOn('Playful');
      await tester.tapOn('Continue without adding');
      await tester.tapOn('Add 1 room');
      await tester.tapOn('Start listening');
      expect(app.location, '/monitoring');
      expect(app.player.calls, ['start']);
      await app.close(tester);
    });
  });
}
