import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rtsp_mixer/core/api/protect_api_client.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/models/app_error.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/router/app_router.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/about/providers/whats_new_provider.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/landing/providers/landing_checks.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_starter.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/onboarding/services/setup_permissions.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_host_provider.dart';
import 'package:rtsp_mixer/features/peer/services/battery_monitor.dart';
import 'package:rtsp_mixer/features/peer/services/mic_capture.dart';
import 'package:rtsp_mixer/features/peer/services/peer_address_resolver.dart';
import 'package:rtsp_mixer/features/transfer/services/settings_link.dart';

/// A console at [goodHost] that takes [goodKey].
class FakeConsole extends ProtectApiClient {
  FakeConsole({List<ProtectCamera>? cameras})
      : cameras = cameras ?? [camera('a', 'Nursery'), camera('b', 'Kitchen')];

  static const goodHost = '10.0.0.1';
  static const goodKey = 'good-key';

  List<ProtectCamera> cameras;
  String? key;

  /// Stops taking any key.
  bool revoked = false;

  @override
  void setApiKey(String key) => this.key = key;

  @override
  Future<bool> verifyConnection(String host) async {
    if (host != goodHost) {
      throw const AppError(
          type: AppErrorType.timeout, message: 'Connection timed out.');
    }
    if (revoked) return false;
    if (key != goodKey) {
      throw const AppError(
          type: AppErrorType.invalidCredentials, message: 'Invalid API key.');
    }
    return true;
  }

  @override
  Future<List<ProtectCamera>> getCameras(String host) async => cameras;

  @override
  Future<Map<String, String>> getRtspsUrls(String host, String id) async =>
      cameras.firstWhere((c) => c.id == id).rtspsStreamUrls;
}

ProtectCamera camera(String id, String name, {bool rtsp = true}) =>
    ProtectCamera(
      id: id,
      name: name,
      state: 'CONNECTED',
      isMicEnabled: true,
      rtspsStreamUrls: rtsp ? {'low': 'rtsps://10.0.0.1:7441/$id'} : const {},
    );

/// Sessions without sound: every selected camera is live at once, or as soon
/// as [connecting] completes.
class FakeAudio extends AudioPlayerNotifier {
  final calls = <String>[];
  Completer<void>? connecting;
  bool startMuted = false;

  @override
  Future<MonitoringState> build() async => const MonitoringState();

  CameraAudioState _live(ProtectCamera c) => CameraAudioState(
        cameraId: c.id,
        cameraName: c.name ?? 'Camera',
        source: c.source,
        volume: 80,
        isMuted: startMuted,
        connectionStatus: CameraConnectionStatus.playing,
        audioLevel: 0.6,
        levelHistory: [for (var i = 0; i < 120; i++) i % 40 > 26 ? 0.8 : 0.08],
      );

  List<ProtectCamera> get _selected =>
      ref.read(cameraNotifierProvider).value?.selectedCameras ?? const [];

  @override
  Future<void> startMonitoring(
      {bool videoPreview = false, bool audible = false}) async {
    calls.add('start');
    if (state.value?.cameras.isNotEmpty ?? false) return;
    await connecting?.future;
    if (audible) startMuted = false;
    state = AsyncData(MonitoringState(cameras: _selected.map(_live).toList()));
  }

  @override
  Future<void> stopMonitoringAndCleanup() async {
    calls.add('stop');
    await ref.read(storageProvider).delete('was_monitoring');
    state = const AsyncData(MonitoringState());
  }

  /// The session as if these rooms were in it.
  void show(List<CameraAudioState> rooms) =>
      state = AsyncData(MonitoringState(cameras: rooms));

  @override
  Future<void> addCameraToSession(String cameraId,
      {bool videoPreview = false}) async {
    calls.add('add $cameraId');
    final all = ref.read(cameraNotifierProvider).value!.cameras;
    state = AsyncData(MonitoringState(cameras: [
      ...?state.value?.cameras,
      _live(all.firstWhere((c) => c.id == cameraId)),
    ]));
  }

  @override
  Future<void> removeCamera(String cameraId) async {
    calls.add('remove $cameraId');
    state = AsyncData(MonitoringState(cameras: [
      for (final c in state.value?.cameras ?? const <CameraAudioState>[])
        if (c.cameraId != cameraId) c,
    ]));
  }
}

class FakeHistory extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async => const SessionHistory();
}

class FakePermissions implements SetupPermissions {
  FakePermissions({this.needed = true});

  @override
  final bool needed;
  bool notification = false;
  bool battery = false;

  /// What the person answers.
  bool grants = true;
  final asked = <String>[];

  @override
  Future<bool> notificationsAllowed() async => notification;
  @override
  Future<bool> batteryAllowed() async => battery;

  @override
  Future<bool> askNotifications() async {
    asked.add('notification');
    return notification = grants;
  }

  @override
  Future<bool> askBattery() async {
    asked.add('battery');
    return battery = grants;
  }
}

class _Battery extends NoBatterySource {
  const _Battery(this.status);
  final BatteryStatus? status;

  @override
  Future<BatteryStatus?> read() async => status;
}

class _FakeMic implements AudioCaptureSource {
  @override
  Future<bool> hasPermission({bool request = true}) async => true;
  @override
  Future<Stream<Uint8List>> start() async => const Stream.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

/// In memory, and without the reinstall check: it asks a plugin for a folder,
/// which never answers in a widget test.
class HarnessStorage extends StorageService {
  HarnessStorage() : super.inMemory();

  @override
  Future<void> ensureFreshInstallChecked() async {}
}

/// The whole app but its sound: the real router, storage in memory.
class SetupHarness {
  SetupHarness({
    Map<String, String> stored = const {},
    FakeConsole? console,
    FakePermissions? permissions,
    this.link = const SettingsLink(),
    this.phonesAnswer = false,
    this.battery,
    this.changelog,
    StorageService? storage,
  })  : console = console ?? FakeConsole(),
        permissions = permissions ?? FakePermissions(needed: false),
        storage = storage ?? HarnessStorage() {
    for (final e in stored.entries) {
      this.storage.write(e.key, e.value);
    }
    container = _container();
  }

  final FakeConsole console;
  final FakePermissions permissions;
  final StorageService storage;
  final SettingsLink link;

  /// Whether paired phones are there when the landing page asks.
  final bool phonesAnswer;

  /// Of this phone.
  final BatteryStatus? battery;

  /// Instead of the one in the app.
  final Future<String> Function()? changelog;
  final audio = <FakeAudio>[];
  late ProviderContainer container;

  static const consoleUser = {
    'host': FakeConsole.goodHost,
    'api_key': FakeConsole.goodKey,
    'auth_mode': 'unifi',
  };

  static final rtspUser = {
    'auth_mode': 'manual',
    'manual_cameras': jsonEncode([
      ProtectCamera.manual(id: 'm1', url: 'rtsp://10.0.0.9/x', name: 'Shed')
          .toJson(),
    ]),
  };

  static final pairedPhone = {
    'peer_cameras': jsonEncode([
      ProtectCamera.peer(
              id: 'p1', url: 'http://10.0.0.8:1/s', hostId: 'h', name: 'Attic')
          .toJson(),
    ]),
  };

  FakeAudio get player => audio.last;

  ProviderContainer _container() => ProviderContainer(overrides: [
        if (changelog case final changelog?)
          changelogSourceProvider.overrideWithValue(changelog),
        storageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWithValue(console),
        audioPlayerProvider.overrideWith(() {
          audio.add(FakeAudio());
          return audio.last;
        }),
        sessionHistoryProvider.overrideWith(FakeHistory.new),
        setupPermissionsProvider.overrideWithValue(permissions),
        settingsLinkProvider.overrideWithValue(link),
        sessionStarterProvider.overrideWith((ref) => SessionStarter(
              ref,
              keepAlive: (names, {title = ''}) async {},
            )),
        audioCaptureSourceProvider.overrideWithValue(_FakeMic()),
        // Plugins and sockets never answer in a widget test.
        batterySourceProvider.overrideWithValue(_Battery(battery)),
        onMobileDataProvider.overrideWithValue(() async => false),
        peerAddressResolverProvider.overrideWithValue((phone) async =>
            phonesAnswer ? PeerSighting(phone.defaultStreamUrl!) : null),
        phoneStatusProvider.overrideWithValue((_) async => {
              'battery': {'percent': 84, 'plugged': true},
            }),
        peerHostOptionsProvider.overrideWithValue(PeerHostOptions(
          bindAddress: InternetAddress.loopbackIPv4,
          httpPort: 0,
          discoveryPort: 0,
          useForegroundService: false,
        )),
      ]);

  GoRouter get router => container.read(appRouterProvider);
  String get location =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;
  Future<String?> get flag => storage.read('onboarding_done');

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool still = true,
    bool light = false,
    AppLook? look,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Loaded before the first frame, so the theme does not change under it.
    container.read(settingsProvider);
    await tester.pump();
    if (look != null) {
      container.read(settingsProvider.notifier).setLook(look);
    }
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: Consumer(builder: (context, ref, _) {
        final (look, colors) =
            ref.watch(settingsProvider.select((s) => (s.look, s.colors)));
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: switch ((look == AppLook.toy, light)) {
            (true, true) => ToyTheme.dayFor(colors),
            (true, false) => ToyTheme.darkFor(oled: false, colors: colors),
            (false, true) => AppTheme.lightFor(colors),
            (false, false) => AppTheme.darkFor(oled: false, colors: colors),
          },
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: still,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
        );
      }),
    ));
    await settle(tester);
  }

  /// Like closing the app and opening it again.
  Future<void> reopen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    container = _container();
    await open(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    // The check of the stored key waits two seconds.
    await tester.pump(const Duration(seconds: 20));
  }
}

/// Lets futures and route transitions finish. Not pumpAndSettle: a spinner or
/// a channel never comes to rest.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

extension SetupTester on WidgetTester {
  Future<void> tapOn(String text, {int index = 0}) async {
    // A field that was just typed into still scrolls itself into sight.
    for (var i = 0; i < 4; i++) {
      await pump(const Duration(milliseconds: 60));
    }
    var target = find.text(text);
    // Below the end of what is scrolled into sight.
    if (target.evaluate().length <= index) {
      target = find.text(text, skipOffstage: false);
    }
    target = target.at(index);
    await ensureVisible(target);
    await pump();
    await tap(target);
    await settle(this);
  }

  Future<void> goBack() async {
    await tap(find.byTooltip('Back').last);
    await settle(this);
  }

  Finder field(String label) => find.descendant(
        of: find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first,
        matching: find.byType(TextFormField),
      );
}

/// Reading it creates the player before a test sets it up.
final setupAudio = audioPlayerProvider;

/// The app's own fonts, so that sizes mean something. The test font is as
/// wide as it is high.
Future<void> loadSetupFonts() async {
  const files = {
    'M PLUS Rounded 1c': 'MPLUSRounded1c-',
    'Nunito Sans': 'NunitoSans-',
    'Outfit': 'Outfit-',
  };
  for (final MapEntry(key: family, value: prefix) in files.entries) {
    final loader = FontLoader(family);
    for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
      if (!f.path.contains(prefix)) continue;
      final bytes = f.readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
