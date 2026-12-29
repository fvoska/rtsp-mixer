// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/landing/widgets/running_rooms.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_starter.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_chart.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel_tape.dart';

import '../onboarding/setup_harness.dart';

/// What the card of a running session tells about each room.

CameraAudioState _room(
  String id,
  String name, {
  double level = 0.05,
  bool muted = false,
  double silence = 0,
  BatteryStatus? battery,
  CameraConnectionStatus status = CameraConnectionStatus.playing,
}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: name,
      isMuted: muted,
      connectionStatus: status,
      audioLevel: level,
      silenceDuration: silence,
      hostBattery: battery,
      levelHistory: [for (var i = 0; i < 240; i++) i < 230 ? 0.05 : level],
      levelSamples: 240,
    );

final _a = _room('a', 'Nursery', level: 0.9);
final _b = _room('b', 'Big kid room');
final _c = _room('c', 'Guest room', muted: true);

void main() {
  setUpAll(loadSetupFonts);

  Future<SetupHarness> listening(
    WidgetTester tester,
    List<CameraAudioState> rooms, {
    AppLook look = AppLook.toy,
    Size size = const Size(390, 844),
    double textScale = 1,
    void Function(SettingsNotifier settings)? settings,
  }) async {
    final app = SetupHarness(
      stored: {
        ...SetupHarness.consoleUser,
        'onboarding_done': 'true',
        'selected_cameras': '["a","b"]',
        'app_settings': '{"startPage":"landing"}',
      },
      console: FakeConsole(cameras: [
        camera('a', 'Nursery'),
        camera('b', 'Big kid room'),
        camera('c', 'Guest room'),
      ]),
      permissions: FakePermissions(needed: false)
        ..notification = true
        ..battery = true,
    );
    await app.open(tester, size: size, textScale: textScale, look: look);
    await app.container.read(sessionStarterProvider).start();
    settings?.call(app.container.read(settingsProvider.notifier));
    app.container.read(sessionHistoryProvider.notifier).state = AsyncData(
        SessionHistory(
            current: Session(
                id: 's',
                startedAt: DateTime.now().subtract(const Duration(hours: 1)),
                endedAt: null,
                cameras: const [],
                events: const [])));
    app.player.show(rooms);
    app.router.go('/landing');
    await settle(tester);
    return app;
  }

  final card = find.byType(RunningRooms);
  Finder inCard(String text) =>
      find.descendant(of: card, matching: find.text(text));
  Finder bars() => find.descendant(of: card, matching: find.byType(RoomBars));

  for (final look in AppLook.values) {
    group('the running session in ${look.name}', () {
      testWidgets('tells how loud each room is', (tester) async {
        final app = await listening(tester, [_a, _b], look: look);
        expect(inCard('Nursery'), findsOneWidget);
        expect(inCard('Loud'), findsOneWidget);
        expect(inCard('Big kid room'), findsOneWidget);
        expect(inCard('Quiet'), findsOneWidget);
        expect(bars(), findsNWidgets(2));

        app.player.show([_a.copyWith(audioLevel: 0.05), _b]);
        await settle(tester);
        expect(inCard('Quiet'), findsNWidgets(2));
        await app.close(tester);
      });

      testWidgets('marks a muted room like the monitor does', (tester) async {
        final app = await listening(tester, [_b, _c], look: look);
        expect(inCard('Muted'), findsOneWidget);
        expect(inCard('Quiet'), findsNWidgets(2));
        final mark = look == AppLook.toy ? MaskingTape : PlainPaper;
        expect(find.descendant(of: card, matching: find.byType(mark)),
            findsOneWidget);
        await app.close(tester);
      });

      testWidgets('says what is wrong instead of old sound', (tester) async {
        final app = await listening(
            tester,
            [
              _room('a', 'Nursery',
                  status: CameraConnectionStatus.reconnecting),
              _room('b', 'Big kid room', silence: 42),
              _room('c', 'Guest room', status: CameraConnectionStatus.error),
            ],
            look: look);
        expect(inCard('Reconnecting…'), findsOneWidget);
        expect(inCard('No sound for 42s'), findsOneWidget);
        expect(inCard('Camera unreachable'), findsOneWidget);
        expect(bars(), findsNothing);
        await app.close(tester);
      });

      testWidgets('has no bars while the meter rests', (tester) async {
        final app = await listening(tester, [_a, _c],
            look: look, settings: (s) => s.setBatterySaverMode(true));
        expect(inCard('Live, meter resting'), findsOneWidget);
        expect(inCard('Muted'), findsOneWidget);
        expect(bars(), findsNothing);
        await app.close(tester);
      });

      testWidgets('fits every screen', (tester) async {
        final rooms = [
          _a,
          _room('b', 'The room at the end of the long corridor', muted: true),
          _room('c', 'Reconnectingestroomever',
              status: CameraConnectionStatus.reconnecting),
          _room('d', 'Old Pixel',
              battery: const BatteryStatus(percent: 9, plugged: false)),
        ];
        for (final size in const [Size(320, 480), Size(844, 390), Size(1280, 800)]) {
          for (final scale in [1.0, 1.3, 2.0]) {
            final app = await listening(tester, rooms,
                look: look, size: size, textScale: scale);
            expect(tester.takeException(), isNull, reason: '$size x$scale');
            expect(bars(), findsNWidgets(3), reason: '$size x$scale');
            await app.close(tester);
          }
        }
      });
    });
  }

  testWidgets('the rooms are in the order of the monitor', (tester) async {
    final app = await listening(tester, [_a, _b, _c],
        settings: (s) => s.setCameraOrder(['c', 'a', 'b']));
    double top(String name) => tester.getTopLeft(inCard(name)).dy;
    expect(top('Guest room'), lessThan(top('Nursery')));
    expect(top('Nursery'), lessThan(top('Big kid room')));
    await app.close(tester);
  });

  testWidgets('the bars of all rooms end together', (tester) async {
    final app = await listening(tester, [_b, _c]);
    expect(tester.getTopRight(bars().first).dx,
        tester.getTopRight(bars().last).dx);
    expect(tester.widget<RoomBars>(bars().first).step,
        tester.widget<RoomBars>(bars().last).step,
        reason: 'a second is as wide in every room');
    await app.close(tester);
  });

  testWidgets('all words end at the same edge', (tester) async {
    for (final look in AppLook.values) {
      final app = await listening(
          tester,
          [
            _b,
            _room('a', 'Nursery', status: CameraConnectionStatus.reconnecting),
          ],
          look: look);
      expect(tester.getTopRight(inCard('Reconnecting…')).dx,
          moreOrLessEquals(tester.getTopRight(inCard('Quiet')).dx, epsilon: 1));
      await app.close(tester);
    }
  });

  testWidgets('it is one button that reads out the rooms', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await listening(tester, [_a, _c]);
    final label = find.bySemanticsLabel(RegExp(
        r'^In progress\. .*Nursery: Loud\. Guest room, muted: Room is quiet$'));
    expect(label, findsOneWidget);
    await tester.tap(inCard('Nursery'));
    await settle(tester);
    expect(find.byType(MonitoringScreen), findsOneWidget);
    semantics.dispose();
    await app.close(tester);
  });
}
