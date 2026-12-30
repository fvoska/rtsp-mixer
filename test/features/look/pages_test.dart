import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/services/update_checker.dart';
import 'package:rtsp_mixer/core/services/update_watch.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/core/widgets/look_page.dart';
import 'package:rtsp_mixer/core/widgets/update_banner.dart';
import 'package:rtsp_mixer/features/about/news.dart';
import 'package:rtsp_mixer/features/about/providers/whats_new_provider.dart';
import 'package:rtsp_mixer/features/about/screens/about_screen.dart';
import 'package:rtsp_mixer/features/about/screens/whats_new_screen.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/cameras/widgets/add_camera_sheet.dart';
import 'package:rtsp_mixer/features/cameras/widgets/hidden_cameras_sheet.dart';
import 'package:rtsp_mixer/features/help/screens/help_screen.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/screens/health_summary_screen.dart';
import 'package:rtsp_mixer/features/monitoring/screens/log_screen.dart';
import 'package:rtsp_mixer/features/monitoring/screens/session_log_screen.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/peer/models/discovered_host.dart';
import 'package:rtsp_mixer/features/peer/models/paired_client.dart';
import 'package:rtsp_mixer/features/peer/models/peer_host_state.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_host_provider.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_pairing_provider.dart';
import 'package:rtsp_mixer/features/peer/screens/host_screen.dart';
import 'package:rtsp_mixer/features/peer/screens/pair_screen.dart';
import 'package:rtsp_mixer/features/peer/services/local_addresses.dart';
import 'package:rtsp_mixer/features/sessions/widgets/night_tape.dart';
import 'package:rtsp_mixer/features/sessions/widgets/plain_sessions.dart';
import 'package:rtsp_mixer/features/settings/screens/appearance_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/camera_settings_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/listening_settings_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/phone_settings_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/settings_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/start_settings_screen.dart';
import 'package:rtsp_mixer/features/transfer/screens/copy_settings_screen.dart';

import '../../support/logging.dart';
import '../plain/plain_harness.dart' show loadPlainFonts;

/// Every page around the monitor, in both looks: nothing overflows, whatever
/// the screen and the text size, and the parts are those of the look.

const _long = 'Kinderschlafzimmer im ersten Stock hinten links neben dem Bad';

class _Auth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      const AuthState.authenticated(host: '192.168.1.1');
}

final _workshop = ProtectCamera.manual(
  id: 'm1',
  url: 'rtsp://10.0.0.7/s',
  name: _long,
  remoteUrl: 'rtsp://me:secret@100.64.0.9:554/stream',
);

class _Cameras extends CameraNotifier {
  @override
  Future<CameraState> build() async =>
      CameraState(cameras: [
        const ProtectCamera(id: 'u', name: 'Door', state: 'CONNECTED'),
        const ProtectCamera(id: 'v', name: _long, state: 'CONNECTED'),
        _workshop,
      ], selectedIds: const {});
}

class _Settings extends SettingsNotifier {
  _Settings(this.look);
  final AppLook look;

  @override
  AppSettings build() =>
      AppSettings(
        look: look,
        streamMode: StreamMode.buffered,
        // So that the colours are unfolded.
        colors: const ThemeColors(ownMain: Color(0xFFCDB8F5)),
      );
}

class _Host extends PeerHostNotifier {
  @override
  PeerHostState build() => PeerHostState(
        loaded: true,
        status: PeerHostStatus.running,
        hostId: 'h',
        name: _long,
        code: '482913',
        addresses: const [
          LocalAddress('192.168.1.20', AddressKind.local),
          LocalAddress('100.101.102.103', AddressKind.vpn),
          LocalAddress('10.121.12.13', AddressKind.mobile),
        ],
        port: 47831,
        micActive: true,
        level: double.nan,
        errorMessage: 'The microphone was taken by another app.',
        lastPairingNote: 'Paired with Pixel 9',
        battery: const BatteryStatus(percent: 18, plugged: false),
        pairedClients: [
          PairedClient(
              id: 'c',
              name: _long,
              tokenHash: 't',
              pairedAt: DateTime(2026, 12, 20, 21, 5)),
        ],
      );
}

class _Pairing extends PeerPairingNotifier {
  @override
  PeerPairingState build() => PeerPairingState(
        scanning: true,
        error: 'Wrong code. Check the other phone and try again.',
        hosts: [
          DiscoveredHost(
            hostId: 'h',
            name: _long,
            address: '192.168.1.20',
            port: 47831,
            protocol: 1,
            lastSeen: DateTime(2026),
          ),
        ],
      );

  @override
  Future<void> startScan() async {}
}

class _Update extends UpdateWatch {
  @override
  UpdateStatus build() => const UpdateStatus(
        currentVersion: '1.17.0',
        latest: AppUpdate(
            version: '1.18.0',
            releaseUrl: 'https://github.com/x/y/releases/tag/v1.18.0'),
      );
}

class _News extends WhatsNew {
  @override
  News? build() => News(version: '10.12.10', items: {
        for (final kind in NewsKind.values)
          kind: ['Sort the camera list', 'Dress up every room, also $_long'],
      });
}

final _started = DateTime(2026, 12, 27, 22, 48);

Session _session({bool ended = true, bool logged = true}) => Session(
      id: 's',
      startedAt: _started,
      endedAt: ended ? _started.add(const Duration(hours: 8)) : null,
      cameras: const [(id: 'n', name: 'Nursery'), (id: 'b', name: _long)],
      events: [
        if (logged)
          for (final (i, type) in HealthEventType.values.indexed)
            HealthEvent(
              timestamp: _started.add(Duration(minutes: i)),
              type: type,
              cameraId: type.name.startsWith('stream') ? 'n' : null,
              cameraName: type.name.startsWith('stream') ? 'Nursery' : null,
              detail: 'attempt 1 (cause=stream_error)',
            ),
      ],
    );

final _pages = <String, Widget Function()>{
  'cameras to show': () => const Scaffold(body: HiddenCamerasSheet()),
  'settings': () => const SettingsScreen(),
  'appearance': () => const AppearanceScreen(),
  'listening settings': () => const ListeningSettingsScreen(),
  'camera settings': () => const CameraSettingsScreen(),
  'phone settings': () => const PhoneSettingsScreen(),
  'start settings': () => const StartSettingsScreen(),
  'session': () => HealthSummaryScreen(session: _session()),
  'running session': () =>
      HealthSummaryScreen(session: _session(ended: false), running: true),
  'logs': () => const LogScreen(),
  'session log': () => SessionLogScreen(session: _session(), running: true),
  'help': () => const HelpScreen(),
  'about': () => const AboutScreen(),
  'what is new': () => const WhatsNewScreen(),
  'microphone': () => const HostScreen(),
  'pairing': () => const PairScreen(),
  'copy settings': () => const CopySettingsScreen(),
  'update strip': () =>
      const Scaffold(body: Column(children: [Spacer(), UpdateBanner()])),
  'add camera': () => Scaffold(
        body: AddCameraSheet(
          cameras: [
            _workshop,
            const ProtectCamera(id: 'u', name: 'Door', state: 'CONNECTED'),
          ],
          showSource: true,
          isThird: true,
          onPick: (_) {},
        ),
      ),
};

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required ThemeData theme,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final toy = theme.extension<ToyColors>() != null;
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      storageProvider.overrideWithValue(StorageService.inMemory()),
      authNotifierProvider.overrideWith(_Auth.new),
      cameraNotifierProvider.overrideWith(_Cameras.new),
      settingsProvider
          .overrideWith(() => _Settings(toy ? AppLook.toy : AppLook.plain)),
      peerHostProvider.overrideWith(_Host.new),
      peerPairingProvider.overrideWith(_Pairing.new),
      whatsNewProvider.overrideWith(_News.new),
      updateWatchProvider.overrideWith(_Update.new),
    ],
    child: MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: page,
    ),
  ));
  // A spinner on the pairing page never settles.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  installAppLoggerTestIsolation();
  setUpAll(() async {
    await loadPlainFonts();
    // Real widths: the test font is far wider than any letter.
    final toy = FontLoader(ToyTheme.family);
    for (final weight in ['Bold', 'ExtraBold', 'Black']) {
      toy.addFont(File('assets/fonts/MPLUSRounded1c-$weight.ttf')
          .readAsBytes()
          .then(ByteData.sublistView));
    }
    await toy.load();
  });
  setUp(() => PackageInfo.setMockInitialValues(
        appName: 'Roomtone',
        packageName: 'x',
        version: '1.17.0',
        buildNumber: '26',
        buildSignature: '',
      ));

  final themes = {'playful': ToyTheme.day, 'plain': AppTheme.dark};

  for (final MapEntry(key: name, value: page) in _pages.entries) {
    for (final MapEntry(key: look, value: theme) in themes.entries) {
      testWidgets('$name fits every screen in $look', (tester) async {
        appLog('AUDIO', 'a line that is longer than a narrow phone is wide');
        for (final size in const [
          Size(320, 480),
          Size(390, 844),
          Size(844, 390),
          Size(1280, 800),
        ]) {
          for (final scale in [1.0, 2.0]) {
            await _pump(tester, page(),
                theme: theme, size: size, textScale: scale);
            expect(tester.takeException(), isNull, reason: '$size x$scale');
          }
        }
      });
    }
  }

  for (final MapEntry(key: look, value: theme) in themes.entries) {
    testWidgets('the update strip reads from the left in $look',
        (tester) async {
      final words = find.textContaining('1.18.0');
      for (final width in const [320.0, 360.0, 412.0, 840.0]) {
        for (final scale in [1.0, 1.15, 1.3, 2.0]) {
          await _pump(tester, _pages['update strip']!(),
              theme: theme, size: Size(width, 800), textScale: scale);
          final reason = '$width x$scale';
          final strip = tester.getRect(find.byType(UpdateBanner));
          final inset = theme == ToyTheme.day ? 28.0 : 16.0;
          expect(tester.getRect(words).left, strip.left + inset,
              reason: reason);
          expect(tester.getRect(words).right,
              lessThanOrEqualTo(strip.right - inset),
              reason: reason);
          // The keys stand beside the words unless large text needs the room.
          final close = tester.getRect(find.byType(IconButton));
          expect(strip.right - close.right, inset - 12, reason: reason);
          if (scale <= 1.15 && width >= 360 || scale == 1) {
            expect(tester.getRect(words).center.dy, close.center.dy,
                reason: reason);
          }
        }
      }
    });
  }

  testWidgets('groups are panels in Playful and lines in Plain',
      (tester) async {
    await _pump(tester, const SettingsScreen(), theme: ToyTheme.night);
    expect(find.byType(LookPanel), findsWidgets);
    await _pump(tester, const SettingsScreen(), theme: AppTheme.light);
    expect(find.byType(LookPanel), findsNothing);
  });

  testWidgets('a page behind another has a way back, a tab has none',
      (tester) async {
    await _pump(tester, const SettingsScreen(), theme: ToyTheme.night);
    expect(find.byTooltip('Back'), findsNothing);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const HelpScreen()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(HelpScreen), findsNothing);
  });

  testWidgets('a session shows the same picture as its tab', (tester) async {
    await _pump(tester, HealthSummaryScreen(session: _session()),
        theme: ToyTheme.night);
    expect(find.byType(NightTape), findsOneWidget);
    await _pump(tester, HealthSummaryScreen(session: _session()),
        theme: AppTheme.dark);
    expect(find.byType(PlainNight), findsOneWidget);
  });

  testWidgets('a session without a log is not called quiet', (tester) async {
    await _pump(tester, HealthSummaryScreen(session: _session(logged: false)),
        theme: ToyTheme.night);
    expect(find.textContaining('nobody can tell'), findsOneWidget);
    expect(find.textContaining('No drops'), findsNothing);
  });

  testWidgets('settings never show the password of a camera', (tester) async {
    await _pump(tester, const CameraSettingsScreen(), theme: ToyTheme.night);
    expect(find.text('rtsp://100.64.0.9:554/stream'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
  });

  testWidgets('coloured words can be read on their ground', (tester) async {
    for (final theme in [
      ToyTheme.day, ToyTheme.night, ToyTheme.nightOled, //
      AppTheme.light, AppTheme.dark, AppTheme.darkOled,
    ]) {
      for (final tag in ['ERROR', 'FGS', 'LIFECYCLE', 'UI', 'AUDIO']) {
        appLog(tag, 'x');
      }
      await _pump(tester, const LogScreen(), theme: theme);
      final page = tester.element(find.text('Logs'));
      final ground = page.isToy ? LookDisplay.ground(page) : page.pageGround;
      for (final tag in ['ERROR', 'FGS', 'LIFECYCLE', 'UI', 'AUDIO']) {
        final line = tester.widget<Text>(find.textContaining('[$tag]').first);
        expect(_contrast(line.style!.color!, ground), greaterThan(4.5),
            reason: '$tag on $ground');
      }
      await _pump(tester, const HostScreen(), theme: theme);
      final battery = find.textContaining('not charging');
      expect(
        _contrast(tester.widget<Text>(battery).style!.color!,
            LookDisplay.ground(tester.element(battery))),
        greaterThan(4.5),
      );
    }
  });
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
}
