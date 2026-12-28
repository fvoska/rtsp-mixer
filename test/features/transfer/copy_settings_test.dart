import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/widgets/scan_code.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';
import 'package:rtsp_mixer/features/transfer/services/settings_transfer.dart';

import '../../support/logging.dart';
import '../onboarding/setup_harness.dart';

final _shed = ProtectCamera.manual(
    id: 'm1', url: 'rtsp://me:pw@10.0.0.9/x', name: 'Shed');

SettingsBundle _sent({
  String host = FakeConsole.goodHost,
  bool console = true,
  bool access = true,
}) =>
    SettingsBundle(
      settings: const AppSettings(look: AppLook.plain, cameraOrder: ['b', 'a']),
      dresses: const {'a': ChannelDress(plastic: ToyPlastic.grape)},
      selected: const {'b', 'm1'},
      access: access
          ? CameraAccess(
              host: console ? host : null,
              apiKey: console ? FakeConsole.goodKey : null,
              cameras: [_shed],
            )
          : null,
    );

void main() {
  installAppLoggerTestIsolation();
  setUpAll(loadSetupFonts);

  FakeConsole console() => FakeConsole(
      cameras: [camera('a', 'Nursery'), camera('b', 'Kitchen')]);

  Future<bool> apply(
      WidgetTester tester, SetupHarness app, SettingsBundle bundle) async {
    final done =
        app.container.read(settingsTransferProvider).apply(bundle);
    await settle(tester);
    return done;
  }

  testWidgets('what one phone gives makes another one the same',
      (tester) async {
    final one = SetupHarness(
      console: console(),
      stored: {...SetupHarness.consoleUser, 'onboarding_done': 'true', 'selected_cameras': '["b"]'},
    );
    await one.open(tester, look: AppLook.plain);
    one.container
        .read(channelDressProvider.notifier)
        .setDress('b', const ChannelDress(emoji: '🐻'));
    late SettingsBundle bundle;
    bundle = await one.container
        .read(settingsTransferProvider)
        .collect(withCameras: true);
    expect(bundle.access!.apiKey, FakeConsole.goodKey);
    await one.close(tester);

    final two = SetupHarness(console: console());
    await two.open(tester);
    expect(await apply(tester, two, bundle), isTrue);
    final c = two.container;
    expect(c.read(authNotifierProvider).value!.isAuthenticated, isTrue);
    expect(c.read(settingsProvider).look, AppLook.plain);
    expect(c.read(channelDressProvider)['b']!.emoji, '🐻');
    final cameras = c.read(cameraNotifierProvider).value!;
    expect(cameras.cameras.map((c) => c.name), ['Nursery', 'Kitchen']);
    expect(cameras.selectedIds, {'b'});
    expect(await two.storage.read('api_key'), FakeConsole.goodKey);
    await two.close(tester);
  });

  testWidgets('cameras left out stay secret, phones are never given',
      (tester) async {
    final app = SetupHarness(console: console(), stored: {
      ...SetupHarness.consoleUser, 'onboarding_done': 'true',
      ...SetupHarness.pairedPhone,
      'selected_cameras': '["a","p1"]',
    });
    await app.open(tester);
    app.container
        .read(channelDressProvider.notifier)
        .setDress('p1', const ChannelDress());
    final transfer = app.container.read(settingsTransferProvider);
    final open = await transfer.collect(withCameras: true);
    expect(open.selected, {'a'});
    expect(open.dresses, isEmpty);
    expect(open.access!.cameras, isEmpty);
    final shut = await transfer.collect(withCameras: false);
    expect(shut.access, isNull);
    expect(shut.selected, isEmpty);
    await app.close(tester);
  });

  testWidgets('cameras added here stay, the same one is not there twice',
      (tester) async {
    final app = SetupHarness(console: console(), stored: {
      ...SetupHarness.pairedPhone,
      'auth_mode': 'manual',
      'manual_cameras': '[{"id":"old","state":"CONNECTED","source":"manual",'
          '"rtspsStreamUrls":{"stream":"rtsp://me:pw@10.0.0.9/x"}},'
          '{"id":"own","state":"CONNECTED","source":"manual",'
          '"rtspsStreamUrls":{"stream":"rtsp://10.0.0.77/x"}}]',
      'selected_cameras': '["own","p1"]',
    });
    await app.open(tester);
    expect(await apply(tester, app, _sent(console: false)), isTrue);
    final cameras = app.container.read(cameraNotifierProvider).value!;
    expect(cameras.cameras.map((c) => c.id), ['own', 'm1', 'p1']);
    expect(cameras.selectedIds, {'m1', 'own', 'p1'});
    expect(app.container.read(authNotifierProvider).value!.isManualMode, isTrue);
    await app.close(tester);
  });

  testWidgets('another console takes the place of the old one',
      (tester) async {
    final app = SetupHarness(console: console(), stored: {
      'host': '10.9.9.9',
      'api_key': 'other',
      'auth_mode': 'unifi',
      'cached_cameras': '[{"id":"z","name":"Old","state":"CONNECTED"}]',
    });
    await app.open(tester);
    final transfer = app.container.read(settingsTransferProvider);
    expect(transfer.replacesConsole(_sent()), isTrue);
    expect(await apply(tester, app, _sent()), isTrue);
    expect(app.container.read(authNotifierProvider).value!.host,
        FakeConsole.goodHost);
    expect(
      app.container.read(cameraNotifierProvider).value!.cameras.map((c) => c.id),
      isNot(contains('z')),
    );
    expect(transfer.replacesConsole(_sent()), isFalse);
    await app.close(tester);
  });

  testWidgets('nothing changes while listening', (tester) async {
    final app = SetupHarness(
      console: console(),
      stored: {...SetupHarness.consoleUser, 'onboarding_done': 'true', 'selected_cameras': '["a"]'},
    );
    await app.open(tester);
    app.player.state = const AsyncData(MonitoringState(cameras: [
      CameraAudioState(cameraId: 'a', cameraName: 'Nursery'),
    ]));
    final before = app.container.read(settingsProvider);
    expect(await apply(tester, app, _sent()), isFalse);
    expect(app.container.read(settingsProvider), before);
    app.router.go('/settings');
    await settle(tester);
    await tester.tapOn('Copy settings');
    expect(find.textContaining('Stop listening first'), findsOneWidget);
    expect(
      tester
          .widget<ButtonStyleButton>(find.ancestor(
              of: find.text('Scan QR code'),
              matching: find.bySubtype<ButtonStyleButton>()))
          .onPressed,
      isNull,
    );
    await app.close(tester);
  });

  testWidgets('the code is shown only when asked for, and goes with a change',
      (tester) async {
    final app = SetupHarness(
      console: console(),
      stored: {...SetupHarness.consoleUser, 'onboarding_done': 'true', 'selected_cameras': '["a"]'},
    );
    await app.open(tester);
    app.router.go('/settings');
    await settle(tester);
    await tester.tapOn('Copy settings');
    expect(find.byType(ScanCode), findsNothing);
    await tester.tapOn('Show QR code');
    final code = tester.widget<ScanCode>(find.byType(ScanCode)).data;
    expect(BundleCollector().add(code)!.access!.apiKey, FakeConsole.goodKey);
    await tester.tapOn('Include your cameras');
    expect(find.byType(ScanCode), findsNothing);
    await tester.tapOn('Show QR code');
    final open = tester.widget<ScanCode>(find.byType(ScanCode)).data;
    expect(BundleCollector().add(open)!.access, isNull);
    await app.close(tester);
  });

  testWidgets('a new phone is set up from another one', (tester) async {
    final app = SetupHarness(console: console());
    await app.open(tester);
    await tester.tapOn('Playful');
    await tester.tapOn('Copy from a phone that has Roomtone');
    expect(app.location, '/copy/scan');
    app.router.pop(_sent());
    await settle(tester);
    expect(find.text('Use these settings?'), findsOneWidget);
    expect(find.textContaining(FakeConsole.goodHost), findsOneWidget);
    await tester.tapOn('Use them');
    expect(find.text('Which rooms?'), findsOneWidget);
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('Shed'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('saying no changes nothing', (tester) async {
    final app = SetupHarness(console: console());
    await app.open(tester);
    await tester.tapOn('Playful');
    await tester.tapOn('Copy from a phone that has Roomtone');
    app.router.pop(_sent());
    await settle(tester);
    await tester.tapOn('Cancel');
    expect(app.container.read(authNotifierProvider).value!.isAuthenticated,
        isFalse);
    expect(find.text('Where is the sound?'), findsOneWidget);
    await app.close(tester);
  });
}
