import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/router/app_router.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/models/room_group.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/help/screens/help_screen.dart';
import 'package:rtsp_mixer/features/landing/models/start_page.dart';
import 'package:rtsp_mixer/features/landing/screens/landing_screen.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_starter.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';
import 'package:rtsp_mixer/features/onboarding/models/setup_gate_state.dart';
import 'package:rtsp_mixer/features/onboarding/providers/setup_gate.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_host_provider.dart';
import 'package:rtsp_mixer/features/peer/screens/host_screen.dart';

import '../../support/async.dart';
import '../onboarding/setup_harness.dart';

/// Where the app opens, and the page that leads everywhere.

Map<String, dynamic> _phone(String id, String name) => ProtectCamera.peer(
      id: id,
      url: 'http://127.0.0.1:1/roomtone/v1/audio.wav?token=t',
      hostId: 'h-$id',
      name: name,
    ).toJson();

Map<String, dynamic> _shed(String id, String name) =>
    ProtectCamera.manual(id: id, url: 'rtsp://10.0.0.9/$id', name: name)
        .toJson();

/// Set up with two cameras by address and one phone; the cameras are on.
Map<String, String> _stored({
  StartPage? page,
  List<String> on = const ['m1', 'm2'],
  Map<String, String> more = const {},
}) =>
    {
      'onboarding_done': 'true',
      'auth_mode': 'manual',
      'manual_cameras':
          jsonEncode([_shed('m1', 'Nursery'), _shed('m2', 'Kitchen')]),
      'peer_cameras': jsonEncode([_phone('p1', 'Old Pixel')]),
      'selected_cameras': jsonEncode(on),
      if (page != null)
        'app_settings': jsonEncode({'startPage': startPageToName(page)}),
      ...more,
    };

void main() {
  Future<SetupHarness> open(WidgetTester tester, Map<String, String> stored,
      {Size size = const Size(390, 844), double textScale = 1, AppLook? look})
  async {
    final app = SetupHarness(stored: stored);
    await app.open(tester, size: size, textScale: textScale, look: look);
    return app;
  }

  CameraState rooms(SetupHarness app) =>
      app.container.read(cameraNotifierProvider).value!;

  group('the app opens', () {
    testWidgets('with the home cameras unless told otherwise', (tester) async {
      final app = await open(tester, _stored());
      expect(app.location, '/monitoring');
      expect(rooms(app).selectedIds, {'m1', 'm2'});
      expect(app.player.calls, isEmpty, reason: 'ready, but not started');
      await app.close(tester);
    });

    testWidgets('with the rooms of the group that was chosen for it',
        (tester) async {
      var app = await open(tester, _stored(page: StartPage.phones));
      expect(app.location, '/monitoring');
      expect(rooms(app).selectedIds, {'p1'});
      expect(await app.storage.loadSelectedCameraIds(), ['p1']);
      await app.close(tester);

      app = await open(
          tester,
          _stored(
              on: ['p1'], more: {'rooms_cameras': '["m2","gone"]'}));
      expect(rooms(app).selectedIds, {'m2'});
      await app.close(tester);
    });

    testWidgets('without touching the rooms of someone who mixes both',
        (tester) async {
      final app = await open(tester, _stored(on: ['m1', 'p1']));
      expect(rooms(app).selectedIds, {'m1', 'p1'});
      await app.close(tester);
    });

    testWidgets('with what is on when there is nothing else to offer',
        (tester) async {
      // Never listened to a camera; an update must not switch the phone off.
      final app = await open(tester, _stored(on: ['p1']));
      expect(rooms(app).selectedIds, {'p1'});
      await app.close(tester);
    });

    testWidgets('as a microphone that waits, the landing page behind it',
        (tester) async {
      final app = await open(tester, _stored(page: StartPage.microphone));
      expect(find.byType(HostScreen), findsOneWidget);
      expect(app.container.read(peerHostProvider).isRunning, isFalse);
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(app.location, '/landing');
      await app.close(tester);
    });

    testWidgets('on the landing page', (tester) async {
      final app = await open(tester, _stored(page: StartPage.landing));
      expect(app.location, '/landing');
      expect(find.byType(LandingScreen), findsOneWidget);
      expect(find.text('Roomtone'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('where it was when a session was running', (tester) async {
      for (final page in StartPage.values) {
        final app = await open(tester,
            _stored(page: page, on: ['m1'], more: {'was_monitoring': 'true'}));
        expect(app.location, '/monitoring', reason: page.name);
        expect(app.player.calls, ['start'], reason: page.name);
        expect(rooms(app).selectedIds, {'m1'}, reason: page.name);
        await app.close(tester);
      }
    });

    test('as a microphone again when it was sharing', () async {
      final app = SetupHarness(
          stored: _stored(page: StartPage.landing, more: {
        'peer_host_config': jsonEncode({'hostId': 'x', 'autoResume': true}),
      }));
      addTearDown(app.container.dispose);
      app.container.listen(setupGateProvider, (_, _) {});
      await waitFor(
          () => app.container.read(setupGateProvider).phase == SetupPhase.done,
          reason: 'the app knows where to open');
      expect(app.container.read(setupGateProvider).opening, Opening.microphone);
    });
  });

  test('only the start follows the setting', () {
    String? to(String path, Opening opening) =>
        redirectFor(SetupPhase.done, Uri.parse(path), opening: opening);
    expect(to('/start', Opening.landing), '/landing');
    expect(to('/start', Opening.microphone), '/landing/microphone');
    expect(to('/monitoring', Opening.landing), isNull);
    expect(to('/welcome', Opening.landing), '/monitoring');
    expect(redirectFor(SetupPhase.open, Uri.parse('/landing')), '/welcome');
  });

  test('an unknown start page is the home cameras', () {
    expect(AppSettings.fromJson(const {}).startPage, StartPage.cameras);
    expect(AppSettings.fromJson(const {'startPage': 7}).startPage,
        StartPage.cameras);
    for (final page in StartPage.values) {
      final settings = AppSettings(startPage: page);
      expect(AppSettings.fromJson(settings.toJson()), settings);
    }
  });

  group('the landing page', () {
    test('greets by the time of day', () {
      String at(int hour, [int minute = 0]) =>
          landingGreeting(DateTime(2026, 12, 30, hour, minute));
      expect(at(4, 59), 'Ready for tonight?');
      expect(at(5), 'Good morning');
      expect(at(11, 59), 'Good morning');
      expect(at(12), 'Ready for nap time?');
      expect(at(16, 59), 'Ready for nap time?');
      expect(at(17), 'Ready for tonight?');
      expect(at(0), 'Ready for tonight?');
    });

    testWidgets('leads to the rooms of both groups, which stay apart',
        (tester) async {
      final app = await open(tester, _stored(page: StartPage.landing));
      expect(find.text('Nursery, Kitchen'), findsOneWidget);
      // Nothing listens at its address.
      expect(find.text('Old Pixel does not answer'), findsOneWidget);

      await tester.tap(find.text('Paired phones'));
      await settle(tester);
      expect(app.location, '/monitoring');
      expect(rooms(app).selectedIds, {'p1'});
      expect(find.text('Start listening to 1 room'), findsOneWidget);
      expect(app.player.calls, isEmpty);

      await tester.tap(find.text('Home'));
      await settle(tester);
      expect(find.text('Nursery, Kitchen'), findsOneWidget);
      await tester.tap(find.text('Home cameras'));
      await settle(tester);
      expect(rooms(app).selectedIds, {'m1', 'm2'});
      await app.close(tester);
    });

    testWidgets('tells which phone is there, and what this one lacks',
        (tester) async {
      final app = SetupHarness(
        stored: _stored(page: StartPage.landing),
        phonesAnswer: true,
        battery: const BatteryStatus(percent: 41, plugged: false),
      );
      await app.open(tester);
      expect(find.text('Old Pixel, battery 84% · charging'), findsOneWidget);
      expect(find.text('Not charging, battery at 41%'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('leads to the microphone in one tap', (tester) async {
      final app = await open(tester, _stored(page: StartPage.landing));
      await tester.tap(find.text('Use this phone as the microphone'));
      await settle(tester);
      expect(find.text('Start sharing microphone'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('offers no other rooms while a session runs', (tester) async {
      final app = await open(tester, _stored(page: StartPage.landing));
      await app.container.read(sessionStarterProvider).start();
      await app.container.read(cameraNotifierProvider.notifier).rememberRooms();
      app.container.invalidate(authNotifierProvider);
      await settle(tester);
      expect(find.text('Home cameras'), findsNothing);
      expect(find.text('Paired phones'), findsNothing);
      expect(find.text('Use this phone as the microphone'), findsOneWidget);
      await tester.tap(find.text('Connecting to your rooms'));
      await settle(tester);
      expect(find.byType(MonitoringScreen), findsOneWidget);
      expect(rooms(app).selectedIds, {'m1', 'm2'});
      await app.close(tester);
    });

    testWidgets('leads to pairing when there is no phone yet', (tester) async {
      final app = await open(tester,
          _stored(page: StartPage.landing, more: {'peer_cameras': '[]'}));
      await tester.tap(find.text('Paired phones'));
      await settle(tester);
      expect(app.location, '/pair');
      await app.container.read(cameraNotifierProvider.notifier).addPeerCamera(
          hostId: 'new',
          url: 'http://127.0.0.1:1/roomtone/v1/audio.wav?token=t',
          name: 'Attic');
      app.router.pop();
      await settle(tester);
      expect(app.location, '/monitoring');
      expect(rooms(app).selectedCameras.single.name, 'Attic');
      expect(rooms(app).roomsOf(RoomGroup.cameras), {'m1', 'm2'},
          reason: 'the new phone did not join the cameras');
      await app.close(tester);
    });

    testWidgets('warns of permissions, and asks for them', (tester) async {
      final permissions = FakePermissions();
      final app = SetupHarness(
          stored: _stored(page: StartPage.landing), permissions: permissions);
      await app.open(tester);
      final row = find.text('Android may stop Roomtone');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await settle(tester);
      expect(permissions.asked, ['battery']);
      expect(row, findsNothing);
      expect(find.text('Notifications are off'), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('has nothing to say when all is well', (tester) async {
      final app = SetupHarness(
          stored: _stored(page: StartPage.landing),
          permissions: FakePermissions()
            ..notification = true
            ..battery = true);
      await app.open(tester);
      expect(find.text('Before you go to sleep'), findsNothing);
      await app.close(tester);
    });

    for (final look in AppLook.values) {
      testWidgets('fits every screen in ${look.name}', (tester) async {
        for (final size in const [
          Size(320, 480),
          Size(844, 390),
          Size(1280, 800),
        ]) {
          for (final scale in [1.0, 2.0]) {
            final app = SetupHarness(
                stored: _stored(page: StartPage.landing),
                permissions: FakePermissions());
            await app.open(tester, size: size, textScale: scale, look: look);
            expect(tester.takeException(), isNull, reason: '$size x$scale');
            expect(find.byType(LandingScreen), findsOneWidget);
            await app.close(tester);
          }
        }
      });
    }
  });

  testWidgets('the guide for holidays opens by itself', (tester) async {
    final app = await open(tester, _stored(page: StartPage.landing));
    app.router.push('/help?topic=away');
    await settle(tester);
    expect(find.byType(HelpScreen), findsOneWidget);
    expect(find.textContaining('Install Tailscale'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the setting is remembered', (tester) async {
    var app = await open(tester, _stored());
    app.router.go('/settings/start');
    await settle(tester);
    final choice = find.text('To choose each time');
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await settle(tester);
    await app.reopen(tester);
    expect(app.location, '/landing');
    await app.close(tester);
  });
}
