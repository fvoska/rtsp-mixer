import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/cameras/widgets/camera_picker.dart';
import 'package:rtsp_mixer/features/cameras/widgets/picker_button.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';
import 'package:rtsp_mixer/features/monitoring/widgets/live_desk.dart';
import 'package:rtsp_mixer/features/onboarding/services/setup_permissions.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_monitor.dart';

final _log = <String>[];

class _Audio extends AudioPlayerNotifier {
  _Audio(this.connected);

  /// When the cameras are up.
  final Future<void> connected;

  @override
  Future<MonitoringState> build() async => const MonitoringState();

  @override
  Future<void> startMonitoring(
      {bool videoPreview = false, bool audible = false}) async {
    _log.add('start');
    await connected;
    state = const AsyncData(MonitoringState(cameras: [
      CameraAudioState(
        cameraId: 'c0',
        cameraName: 'Nursery',
        connectionStatus: CameraConnectionStatus.playing,
      ),
    ]));
  }

  @override
  Future<void> stopMonitoringAndCleanup() async {
    _log.add('stop');
    ref.read(authNotifierProvider.notifier).clearResumeFlag();
    state = const AsyncData(MonitoringState());
  }
}

class _Session extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async => const SessionHistory();
}

class _Auth extends AuthNotifier {
  _Auth(this.resume);
  final bool resume;
  @override
  Future<AuthState> build() async =>
      AuthState.authenticated(host: 'h', resumeMonitoring: resume);
}

class _Cameras extends CameraNotifier {
  @override
  Future<CameraState> build() async => const CameraState(
        cameras: [
          ProtectCamera(
            id: 'c0',
            name: 'Nursery',
            state: 'CONNECTED',
            rtspsStreamUrls: {'low': 'rtsps://h:7441/x'},
          ),
        ],
        selectedIds: {'c0'},
      );
}

class _Settings extends SettingsNotifier {
  _Settings(this.look);
  final AppLook look;
  @override
  AppSettings build() => AppSettings(look: look);
}

class _Permissions implements SetupPermissions {
  const _Permissions({required this.allowed});
  final bool allowed;

  @override
  bool get needed => true;
  @override
  Future<bool> notificationsAllowed() async => allowed;
  @override
  Future<bool> batteryAllowed() async => allowed;
  @override
  Future<bool> askNotifications() async {
    _log.add('ask notifications');
    return false;
  }

  @override
  Future<bool> askBattery() async {
    _log.add('ask battery');
    return false;
  }
}

Future<void> _pump(
  WidgetTester tester, {
  bool resume = false,
  bool allowed = false,
  AppLook look = AppLook.plain,
  Brightness brightness = Brightness.dark,
  Future<void>? connected,
}) async {
  _log.clear();
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: [
    storageProvider.overrideWithValue(StorageService.inMemory()),
    settingsProvider.overrideWith(() => _Settings(look)),
    audioPlayerProvider.overrideWith(() => _Audio(connected ?? Future.value())),
    sessionHistoryProvider.overrideWith(_Session.new),
    authNotifierProvider.overrideWith(() => _Auth(resume)),
    cameraNotifierProvider.overrideWith(_Cameras.new),
    setupPermissionsProvider.overrideWithValue(_Permissions(allowed: allowed)),
  ]);
  addTearDown(container.dispose);
  await container.read(authNotifierProvider.future);
  await container.read(cameraNotifierProvider.future);
  final dark = brightness == Brightness.dark;
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: look == AppLook.plain
          ? (dark ? AppTheme.dark : AppTheme.light)
          : (dark ? ToyTheme.night : ToyTheme.day),
      home: const MonitoringScreen(),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final look in AppLook.values) {
    for (final brightness in Brightness.values) {
      testWidgets('${look.name} ${brightness.name}: idle has no app bar',
          (tester) async {
        await _pump(tester, look: look, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(CameraPicker), findsOneWidget);
        if (look == AppLook.plain) {
          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
          expect(
              scaffold.backgroundColor,
              PlainMonitor.paper(
                  Theme.of(tester.element(find.byType(CameraPicker)))));
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('nothing is asked before Start, and a refusal still starts',
      (tester) async {
    await _pump(tester);
    expect(_log, isEmpty);
    await tester.tap(find.byType(StartButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_log, ['ask notifications', 'ask battery', 'start']);
  });

  testWidgets('what is allowed is not asked for', (tester) async {
    await _pump(tester, allowed: true);
    await tester.tap(find.byType(StartButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_log, ['start']);
  });

  testWidgets('resuming asks for nothing', (tester) async {
    await _pump(tester, resume: true);
    expect(_log, ['start']);
  });

  testWidgets('Stop while the cameras connect stays stopped', (tester) async {
    final connected = Completer<void>();
    await _pump(tester, resume: true, connected: connected.future);
    await tester.tap(find.bySemanticsLabel('Stop'));
    await tester.pump(const Duration(milliseconds: 100));
    connected.complete();
    await tester.pump(const Duration(milliseconds: 100));
    // Once more for what the overtaken start brought up.
    expect(_log, ['start', 'stop', 'stop']);
    expect(find.text('Which rooms?'), findsOneWidget);
    expect(find.byType(LiveDesk), findsNothing);
  });
}
