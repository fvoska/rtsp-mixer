import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';

// Fakes: stub each notifier's build() so no platform channels / disk / players
// are touched. build() overrides drop the real side effects (ref.listen /
// onDispose / secure storage) which are irrelevant to rendering the live view.
class _FakeAudio extends AudioPlayerNotifier {
  _FakeAudio(this._s);
  final MonitoringState _s;
  @override
  Future<MonitoringState> build() async => _s;
}

class _Settings extends SettingsNotifier {
  _Settings(this._look);
  final AppLook _look;
  @override
  AppSettings build() => AppSettings(look: _look);
}

class _FakeSession extends SessionHistoryNotifier {
  _FakeSession(this._h);
  final SessionHistory _h;
  @override
  Future<SessionHistory> build() async => _h;
}

class _FakeAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      AuthState.authenticated(host: 'h', resumeMonitoring: false);
}

class _FakeCameras extends CameraNotifier {
  _FakeCameras(this._s);
  final CameraState _s;
  @override
  Future<CameraState> build() async => _s;
}

Future<void> _pumpLive(
  WidgetTester tester,
  List<CameraAudioState> cams, {
  double widthDp = 800,
  List<ProtectCamera>? allCameras,
  AppLook look = AppLook.plain,
}) async {
  tester.view.physicalSize = Size(widthDp * 2, 2000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() => tester.view.reset());

  final session = Session.start(
    cameras: cams.map((c) => (id: c.cameraId, name: c.cameraName)).toList(),
  );
  // Default the camera list to the in-session cameras so the add-picker has a
  // consistent superset; tests that exercise the picker pass a wider list.
  final cameras = allCameras ??
      cams
          .map((c) => ProtectCamera(
              id: c.cameraId, name: c.cameraName, state: 'CONNECTED'))
          .toList();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(look)),
        audioPlayerProvider
            .overrideWith(() => _FakeAudio(MonitoringState(cameras: cams))),
        sessionHistoryProvider
            .overrideWith(() => _FakeSession(SessionHistory(current: session))),
        authNotifierProvider.overrideWith(() => _FakeAuth()),
        cameraNotifierProvider.overrideWith(
            () => _FakeCameras(CameraState(cameras: cameras))),
      ],
      child: const MaterialApp(home: MonitoringScreen()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  const fiona = CameraAudioState(
    cameraId: 'fiona',
    cameraName: 'Fiona',
    connectionStatus: CameraConnectionStatus.playing,
    activeQuality: 'low',
    activeStreamUrl: 'rtsps://x/low',
    availableQualities: {'low': 'a', 'medium': 'b', 'high': 'c'},
  );
  const porch = CameraAudioState(
    cameraId: 'porch',
    cameraName: 'Porch',
    connectionStatus: CameraConnectionStatus.playing,
    activeQuality: 'high',
    activeStreamUrl: 'rtsps://x/high',
    availableQualities: {'high': 'c'},
  );
  const third = CameraAudioState(
    cameraId: 'third',
    cameraName: 'Backyard',
    connectionStatus: CameraConnectionStatus.playing,
    activeQuality: 'low',
    availableQualities: {'low': 'a'},
  );

  void expectClean(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    // No gray RenderErrorBox in the body.
    expect(find.byType(ErrorWidget), findsNothing);
  }

  for (final look in AppLook.values) {
    group(appLookLabel(look), () {
      // Regression: a runtime TypeError in the live view painted the whole
      // body as a gray RenderErrorBox while audio kept playing.
      testWidgets('renders two live Unifi cameras without throwing',
          (tester) async {
        await _pumpLive(tester, [fiona, porch], look: look);
        expectClean(tester);
        expect(find.text('Fiona'), findsOneWidget);
        expect(find.text('Porch'), findsOneWidget);
      });

      testWidgets('renders a mixed Unifi + manual mix without throwing',
          (tester) async {
        const manual = CameraAudioState(
          cameraId: 'manual',
          cameraName: 'Nursery',
          connectionStatus: CameraConnectionStatus.playing,
          activeQuality: 'stream',
          activeStreamUrl: 'rtsp://192.168.1.50:554/stream',
          availableQualities: {'stream': 'rtsp://192.168.1.50:554/stream'},
          isManual: true,
        );
        await _pumpLive(tester, [fiona, manual], look: look);
        expectClean(tester);
      });

      testWidgets('tolerates a camera with a blank quality key',
          (tester) async {
        const blank = CameraAudioState(
          cameraId: 'blank',
          cameraName: 'Blank',
          connectionStatus: CameraConnectionStatus.playing,
          activeQuality: '',
          activeStreamUrl: 'rtsps://x/blank',
          availableQualities: {'': 'a', 'low': 'b'},
        );
        await _pumpLive(tester, [blank], look: look);
        expectClean(tester);
        await tester.tap(find.bySemanticsLabel('More options for Blank'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Quality'));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Standard'), findsOneWidget);
        expectClean(tester);
      });

      for (final w in [340.0, 360.0, 411.0]) {
        testWidgets('header and channels fit at ${w}dp', (tester) async {
          await _pumpLive(tester, [fiona, porch], widthDp: w, look: look);
          expectClean(tester);
          await _pumpLive(tester, [fiona, porch, third],
              widthDp: w, look: look);
          expectClean(tester);
        });
      }

      // The header must never overstate stream health: "Listening" and "live"
      // are reserved for an all-live mix.
      testWidgets('says "Listening" only while every camera is live',
          (tester) async {
        await _pumpLive(tester, [fiona, porch], look: look);
        expect(find.text('Listening'), findsOneWidget);
        expect(find.textContaining('all rooms live'), findsOneWidget);
        for (final (status, words) in const [
          (CameraConnectionStatus.reconnecting, 'Reconnecting…'),
          (CameraConnectionStatus.error, 'Stream failed'),
          (CameraConnectionStatus.connecting, 'Connecting…'),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await _pumpLive(
              tester, [fiona, porch.copyWith(connectionStatus: status)],
              look: look);
          expect(find.textContaining('Listening'), findsNothing);
          expect(find.textContaining('rooms live'), findsNothing);
          expect(find.text(words), findsWidgets);
          expect(
              find.text(status == CameraConnectionStatus.connecting
                  ? 'Porch is connecting'
                  : 'Porch is off'),
              findsOneWidget);
        }
      });
    });
  }

  final allCameras = [
    const ProtectCamera(id: 'fiona', name: 'Fiona', state: 'CONNECTED'),
    const ProtectCamera(id: 'porch', name: 'Porch', state: 'CONNECTED'),
    const ProtectCamera(id: 'backyard', name: 'Backyard', state: 'CONNECTED'),
  ];
  final warning = find.textContaining('More than two rooms');

  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Add a room'));
    await tester.pumpAndSettle();
    expectClean(tester);
  }

  testWidgets('add picker lists only cameras not already in the session, and '
      'warns about a third one', (tester) async {
    await _pumpLive(tester, [fiona, porch], allCameras: allCameras);
    expect(warning, findsNothing);
    await openPicker(tester);
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('Backyard'), findsOneWidget);
    expect(warning, findsOneWidget);
  });

  testWidgets('add picker is sorted like the camera list, and can change that',
      (tester) async {
    await _pumpLive(tester, [fiona], allCameras: allCameras);
    await openPicker(tester);
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('Porch'), lessThan(y('Backyard')));
    await tester.tap(find.text('Your order'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'A to Z'));
    await tester.pumpAndSettle();
    expect(y('Backyard'), lessThan(y('Porch')));
  });

  testWidgets('add picker does not warn about a second camera',
      (tester) async {
    await _pumpLive(tester, [fiona], allCameras: allCameras);
    await openPicker(tester);
    expect(find.byType(ListTile), findsNWidgets(2));
    expect(warning, findsNothing);
  });

  testWidgets('add picker says so when every camera plays already',
      (tester) async {
    await _pumpLive(tester, [fiona, porch]);
    await openPicker(tester);
    expect(find.text('All cameras are already in this session.'),
        findsOneWidget);
    expect(warning, findsNothing);
  });
}
