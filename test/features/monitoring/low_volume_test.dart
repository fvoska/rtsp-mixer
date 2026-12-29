import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/desk_reading.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_status.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/media_volume_provider.dart';
import 'package:rtsp_mixer/features/monitoring/services/volume_alert.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_monitor.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_monitor.dart';

CameraAudioState _room(String id,
        {bool muted = false,
        CameraConnectionStatus status = CameraConnectionStatus.playing}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: 'Room $id',
      volume: 100,
      isMuted: muted,
      connectionStatus: status,
    );

class _Phone extends MediaVolume {
  _Phone();

  final volumes = StreamController<double?>.broadcast();
  int shown = 0;
  double? now;

  @override
  Stream<double?> get changes => volumes.stream;
  @override
  Future<double?> read() async => now;
  @override
  Future<void> show() async => shown++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('what the phone reports', () {
    const channel = MethodChannel('test/volume');
    const events = EventChannel('test/volume/changes');
    const android =
        MediaVolume(channel: channel, events: events, isAndroid: true);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    test('is a share, and nonsense is nothing', () async {
      for (final (raw, share) in [
        (0.13, 0.13), (1, 1.0), (7.5, 1.0), (-1, 0.0), //
        (null, null), ('x', null), (double.nan, null),
      ]) {
        messenger.setMockMethodCallHandler(channel, (_) async => raw);
        expect(await android.read(), share);
      }
      messenger.setMockMethodCallHandler(
          channel, (_) async => throw PlatformException(code: 'x'));
      expect(await android.read(), isNull);
      await android.show();
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('is not asked for on other systems', () async {
      const other = MediaVolume(channel: channel, isAndroid: false);
      expect(await other.read(), isNull);
      expect(await other.changes.isEmpty, isTrue);
    });

    test('counts below 20 %, unless that is switched off', () async {
      final phone = _Phone();
      final container = ProviderContainer(overrides: [
        storageProvider.overrideWithValue(StorageService.inMemory()),
        mediaVolumeSourceProvider.overrideWithValue(phone),
      ]);
      addTearDown(container.dispose);
      container.listen(lowVolumeProvider, (_, _) {});
      expect(container.read(lowVolumeProvider), isNull);
      for (final (volume, low) in [
        (0.19, 0.19), (0.2, null), (0.0, 0.0), (1.0, null), (null, null), //
      ]) {
        phone.volumes.add(volume);
        await Future<void>.delayed(Duration.zero);
        expect(container.read(lowVolumeProvider), low, reason: '$volume');
      }
      // One that was not reported.
      phone.now = 0.1;
      await container.read(mediaVolumeProvider.notifier).refresh();
      expect(container.read(lowVolumeProvider), 0.1);
      container.read(settingsProvider.notifier).setWarnLowVolume(false);
      expect(container.read(lowVolumeProvider), isNull);
    });
  });

  group('what is said', () {
    DeskReading read(List<CameraAudioState> rooms, double? volume) =>
        DeskReading.of(
            cameras: rooms,
            status: sessionStatusOf(rooms),
            uptime: '4m',
            lowVolume: volume);

    test('a phone turned down is not called listening', () {
      final rooms = [_room('a'), _room('b', muted: true)];
      expect(monitorTitle(rooms), 'Listening');
      expect(monitorTitle(rooms, lowVolume: 0.13), 'Volume is low');
      expect(monitorTitle(rooms, lowVolume: 0), 'Phone is silent');
      final low = read(rooms, 0.13);
      expect((low.title, low.line, low.alert, low.grave, low.turnedDown),
          ('Volume is low', 'Phone is at 13%, turn it up', true, false, true));
      final silent = read(rooms, 0);
      expect((silent.title, silent.grave), ('Phone is silent', true));
      expect(read(rooms, null).title, 'Listening');
    });

    test('a lost room is worse, and muted rooms are meant to be quiet', () {
      final lost = [
        _room('a'),
        _room('b', status: CameraConnectionStatus.reconnecting),
      ];
      expect(monitorTitle(lost, lowVolume: 0), 'Reconnecting…');
      expect(read(lost, 0).title, 'Reconnecting…');
      final muted = [_room('a', muted: true)];
      expect(monitorTitle(muted, lowVolume: 0), 'Paused');
      expect(read(muted, 0).turnedDown, isFalse);
    });

    for (final look in AppLook.values) {
      testWidgets('on the monitor, ${look.name}: a tap shows the slider',
          (tester) async {
        final phone = _Phone();
        final rooms = [_room('a'), _room('b')];
        final props = LiveDeskProps(
          cameras: rooms,
          status: sessionStatusOf(rooms),
          pictures: const {},
          onPictures: (_) {},
          onAddRoom: () {},
          onStop: () {},
          onRemoveRoom: (_) {},
          onReorder: (_) {},
          picture: (_) => null,
        );
        tester.view
          ..physicalSize = const Size(390, 730)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            storageProvider.overrideWithValue(StorageService.inMemory()),
            mediaVolumeSourceProvider.overrideWithValue(phone),
          ],
          child: MaterialApp(
            theme: look == AppLook.toy ? ToyTheme.night : AppTheme.dark,
            home: Scaffold(
              body: look == AppLook.toy
                  ? ToyMonitor(props: props)
                  : PlainMonitor(props: props),
            ),
          ),
        ));
        await tester.pump();
        await tester.tap(find.text('Listening'));
        expect(phone.shown, 0);
        phone.volumes.add(0.07);
        await tester.pump();
        await tester.pump();
        expect(find.text('Phone is at 7%, turn it up'), findsOneWidget);
        await tester.tap(find.text('Volume is low'));
        expect(phone.shown, 1);
        phone.volumes.add(0.6);
        await tester.pump();
        await tester.pump();
        expect(find.text('Listening'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }
  });

  group('the alert', () {
    late List<String> said;
    late bool onScreen;
    late VolumeAlert alert;
    setUp(() {
      said = [];
      onScreen = false;
      alert = VolumeAlert(
        isOnScreen: () => onScreen,
        onFire: (v) => said.add('$v'),
        onOver: () => said.add('over'),
      );
    });

    testWidgets('comes once, after a moment, and goes away again',
        (tester) async {
      alert.update(0.13);
      await tester.pump(const Duration(seconds: 10));
      alert.update(0.07);
      await tester.pump(const Duration(seconds: 11));
      expect(said, ['0.07'], reason: 'the volume it is at by then');
      for (var i = 0; i < 100; i++) {
        alert.update(0.07);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(said, ['0.07']);
      alert.update(null);
      alert.update(null);
      expect(said, ['0.07', 'over']);
      alert.update(0);
      await tester.pump(const Duration(seconds: 21));
      expect(said, ['0.07', 'over', '0.0']);
    });

    testWidgets('not when it was only on the way, nor when someone looks',
        (tester) async {
      alert.update(0.1);
      await tester.pump(const Duration(seconds: 5));
      alert.update(null);
      await tester.pump(const Duration(seconds: 60));
      onScreen = true;
      alert.update(0.1);
      await tester.pump(const Duration(seconds: 60));
      alert.update(null);
      expect(said, isEmpty);
    });
  });
}
