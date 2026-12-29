import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/core/widgets/scan_code.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';
import 'package:rtsp_mixer/features/transfer/screens/scan_settings_screen.dart';
import 'package:rtsp_mixer/features/transfer/services/settings_link.dart';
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

class _Offered implements SettingsOffer {
  _Offered(this.bundle, this.code);
  final SettingsBundle bundle;
  final fetched = Completer<void>();
  bool closed = false;
  @override
  final String code;
  @override
  Future<void> get delivered => fetched.future;
  @override
  Future<void> close() async => closed = true;
}

class _Link extends SettingsLink {
  _Link({this.offline = false});
  final bool offline;
  final offers = <_Offered>[];
  final asked = <SettingsTicket>[];
  final answer = Completer<SettingsBundle>();

  @override
  Future<SettingsOffer> offer(SettingsBundle bundle) async {
    if (offline) throw const SettingsLinkException(LinkTrouble.noNetwork);
    offers.add(_Offered(bundle, 'code ${offers.length}'));
    return offers.last;
  }

  @override
  Future<SettingsBundle> fetch(SettingsTicket ticket) {
    asked.add(ticket);
    return answer.future;
  }
}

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

  testWidgets('one code, shown only when asked for, gone with a change',
      (tester) async {
    final link = _Link();
    final app = SetupHarness(
      console: console(),
      stored: {...SetupHarness.consoleUser, 'onboarding_done': 'true', 'selected_cameras': '["a"]'},
      link: link,
    );
    await app.open(tester);
    app.router.go('/settings');
    await settle(tester);
    await tester.tapOn('Copy settings');
    expect(find.byType(ScanCode), findsNothing);
    expect(link.offers, isEmpty);
    await tester.tapOn('Show QR code');
    expect(tester.widget<ScanCode>(find.byType(ScanCode)).data, 'code 0');
    expect(link.offers[0].bundle.access!.apiKey, FakeConsole.goodKey);
    await tester.tapOn('Include your cameras');
    expect(find.byType(ScanCode), findsNothing);
    expect(link.offers[0].closed, isTrue);
    await tester.tapOn('Show QR code');
    expect(link.offers[1].bundle.access, isNull);

    link.offers[1].fetched.complete();
    await settle(tester);
    expect(find.byType(ScanCode), findsNothing);
    expect(find.textContaining('Sent.'), findsOneWidget);
    expect(link.offers[1].closed, isTrue);

    await tester.tapOn('Show QR code');
    expect(find.textContaining('Sent.'), findsNothing);
    app.router.go('/settings');
    await settle(tester);
    expect(link.offers[2].closed, isTrue, reason: 'left the page');
    await app.close(tester);
  });

  testWidgets('without a WiFi there is no code', (tester) async {
    final app = SetupHarness(
      console: console(),
      stored: {...SetupHarness.consoleUser, 'onboarding_done': 'true', 'selected_cameras': '["a"]'},
      link: _Link(offline: true),
    );
    await app.open(tester);
    app.router.go('/copy');
    await settle(tester);
    await tester.tapOn('Show QR code');
    expect(find.byType(ScanCode), findsNothing);
    expect(find.textContaining('not on a WiFi'), findsOneWidget);
    await app.close(tester);
  });

  group('scanning', () {
    final ticket = SettingsTicket(
      addresses: const ['192.168.1.7'],
      port: 4711,
      id: 'abcdefgh',
      key: Uint8List(SettingsTicket.keyBytes),
    );

    Future<(_Link, List<SettingsBundle?>)> open(WidgetTester tester) async {
      final link = _Link();
      final got = <SettingsBundle?>[];
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => TextButton(
            onPressed: () async => got.add(await context.push('/scan')),
            child: const Text('go'),
          ),
          routes: [
            GoRoute(
              path: 'scan',
              builder: (_, _) => ScanSettingsScreen(
                scanner: ({required hint, required otherwise, required onCode}) =>
                    Column(children: [
                  for (final raw in [
                    ticket.code, 'https://example.com', 'roomtone://settings?v=9', //
                  ])
                    TextButton(
                        onPressed: () => onCode(raw),
                        child: Text(raw, maxLines: 1)),
                ]),
              ),
            ),
          ],
        ),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsLinkProvider.overrideWithValue(link)],
        child: MaterialApp.router(theme: ToyTheme.night, routerConfig: router),
      ));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      return (link, got);
    }

    testWidgets('one code brings the settings', (tester) async {
      final (link, got) = await open(tester);
      await tester.tap(find.byType(TextButton).at(1));
      await tester.pump();
      expect(link.asked, isEmpty, reason: 'not one of ours');
      await tester.tap(find.byType(TextButton).at(0));
      await tester.pump();
      expect(link.asked.single.port, 4711);
      expect(find.textContaining('Getting the settings'), findsOneWidget);
      link.answer.complete(_sent());
      await tester.pumpAndSettle();
      expect(got.single!.selected, {'b', 'm1'});
    });

    testWidgets('says why nothing came, and lets one scan again',
        (tester) async {
      final (link, got) = await open(tester);
      await tester.tap(find.byType(TextButton).at(0));
      await tester.pump();
      link.answer.completeError(
          const SettingsLinkException(LinkTrouble.unreachable));
      await tester.pumpAndSettle();
      expect(find.textContaining('same WiFi'), findsOneWidget);
      await tester.tap(find.text('Scan again'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton).at(2));
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot be read'), findsOneWidget);
      expect(got, isEmpty);
    });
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
