import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/camera_sort.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/cameras/widgets/camera_picker.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';

ProtectCamera consoleCamera(String id, String name,
        {bool rtsp = true, String state = 'CONNECTED'}) =>
    ProtectCamera(
      id: id,
      name: name,
      state: state,
      rtspsStreamUrls: rtsp ? {'low': 'rtsps://192.168.1.1:7441/$id'} : const {},
    );

ProtectCamera addressCamera(String id, String name) => ProtectCamera.manual(
      id: id,
      name: name,
      url: 'rtsp://admin:hunter2@192.168.1.50:554/stream',
    );

ProtectCamera phoneCamera(String id, String name) => ProtectCamera.peer(
      id: id,
      name: name,
      hostId: 'host-$id',
      url: 'http://192.168.1.23:8765/roomtone/v1/audio?token=s3cret',
    );

class PickerCameras extends CameraNotifier {
  PickerCameras(this.initial);

  final CameraState initial;
  final loads = <String?>[];
  final removed = <String>[];
  final added = <({String url, String? name, String? remoteUrl})>[];

  /// What the console answers the next time it is asked.
  List<ProtectCamera>? answer;

  @override
  Future<CameraState> build() async => initial;

  void put(AsyncValue<CameraState> value) => state = value;

  void show(List<ProtectCamera> cameras) => state = AsyncData(CameraState(
        cameras: cameras,
        selectedIds: state.value?.selectedIds ?? const {},
      ));

  @override
  Future<void> loadCameras([String? host, String? fallbackHost]) async {
    loads.add(host);
    if (answer != null) show(answer!);
  }

  @override
  Future<void> addManualCamera({
    required String url,
    String? name,
    String? remoteUrl,
  }) async =>
      added.add((url: url, name: name, remoteUrl: remoteUrl));

  @override
  Future<void> removeLocalCamera(String cameraId) async {
    removed.add(cameraId);
    show([
      for (final c in state.value!.cameras)
        if (c.id != cameraId) c,
    ]);
  }
}

class _Auth extends AuthNotifier {
  _Auth(this.console);
  final bool console;

  @override
  Future<AuthState> build() async => console
      ? AuthState.authenticated(host: 'console', resumeMonitoring: false)
      : const AuthState.manual();
}

class _History extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async => const SessionHistory();
}

class Picker {
  Picker(this.container, this.cameras, this.starts);

  final ProviderContainer container;
  final PickerCameras cameras;

  /// The rooms that were switched on at each press of the start button.
  final List<Set<String>> starts;

  Set<String> get chosen =>
      container.read(cameraNotifierProvider).value!.selectedIds;
}

/// The Monitor tab without a session, inside the bars it lives between.
Future<Picker> pumpPicker(
  WidgetTester tester, {
  List<ProtectCamera> cameras = const [],
  Set<String>? chosen,
  AsyncValue<CameraState>? state,
  AppLook look = AppLook.toy,
  ThemeData? theme,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool console = true,
  bool still = false,
  CameraSort sort = CameraSort.alphabetical,
  StorageService? storage,
  Future<void> Function()? onStart,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final notifier = PickerCameras(CameraState(
    cameras: cameras,
    selectedIds: chosen ?? {for (final c in cameras) c.id},
  ));
  final container = ProviderContainer(overrides: [
    storageProvider.overrideWithValue(storage ?? StorageService.inMemory()),
    authNotifierProvider.overrideWith(() => _Auth(console)),
    cameraNotifierProvider.overrideWith(() => notifier),
    sessionHistoryProvider.overrideWith(_History.new),
  ]);
  addTearDown(container.dispose);
  await container.read(authNotifierProvider.future);
  await container.read(cameraNotifierProvider.future);
  if (state != null) notifier.put(state);
  container.read(settingsProvider);
  await tester.pump();
  container.read(settingsProvider.notifier)
    ..setLook(look)
    ..setCameraSort(sort);

  final starts = <Set<String>>[];
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => Scaffold(
        body: SafeArea(
          child: CameraPicker(
            onStart: () async {
              starts.add(
                  container.read(cameraNotifierProvider).value!.selectedIds);
              await onStart?.call();
            },
          ),
        ),
        bottomNavigationBar: const SizedBox(height: 68),
      ),
    ),
    GoRoute(
        path: '/pair', builder: (_, _) => const Scaffold(body: Text('PAIR'))),
    GoRoute(
        path: '/help', builder: (_, _) => const Scaffold(body: Text('HELP'))),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: theme ??
          (look == AppLook.toy ? ToyTheme.night : AppTheme.dark),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: still,
        ),
        child: child!,
      ),
    ),
  ));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return Picker(container, notifier, starts);
}
