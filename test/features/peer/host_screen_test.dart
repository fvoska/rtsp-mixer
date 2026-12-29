import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/peer/models/peer_host_state.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_host_provider.dart';
import 'package:rtsp_mixer/features/peer/screens/host_screen.dart';
import 'package:rtsp_mixer/features/peer/services/local_addresses.dart';
import 'package:rtsp_mixer/features/peer/services/mic_capture.dart';
import 'package:rtsp_mixer/features/peer/widgets/pairing_qr.dart';

class _FakeMic implements AudioCaptureSource {
  StreamController<Uint8List>? controller;
  @override
  Future<bool> hasPermission({bool request = true}) async => true;
  @override
  Future<Stream<Uint8List>> start() async {
    controller = StreamController<Uint8List>();
    return controller!.stream;
  }

  @override
  Future<void> stop() async => controller?.close();
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('host screen starts sharing, shows code + QR, and stops',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.reset());
    final container = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(StorageService()),
      audioCaptureSourceProvider.overrideWithValue(_FakeMic()),
      peerHostOptionsProvider.overrideWithValue(PeerHostOptions(
        bindAddress: InternetAddress.loopbackIPv4,
        httpPort: 0,
        discoveryPort: 0,
        useForegroundService: false,
      )),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.dark, home: const HostScreen()),
    ));
    // Config load is async (in-memory storage) — let it settle.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Start sharing microphone'), findsOneWidget);
    expect(find.text('Phone camera'), findsWidgets);

    // Start via the notifier under runAsync (real sockets), then let the UI
    // catch up.
    await tester.runAsync(() => container.read(peerHostProvider.notifier).start());
    await tester.pump();
    final state = container.read(peerHostProvider);
    expect(state.isRunning, isTrue);
    expect(find.text('Stop sharing'), findsOneWidget);
    expect(find.text('Pairing code'), findsOneWidget);
    // The formatted code ("123 456") is on screen.
    final shown = '${state.code.substring(0, 3)} ${state.code.substring(3)}';
    expect(find.text(shown), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('127.0.0.1:${state.port}'), findsOneWidget);
    expect(find.text('No phone has paired yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => container.read(peerHostProvider.notifier).stop());
    await tester.pump();
    expect(find.text('Start sharing microphone'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('shows a code only when somebody can use it', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.reset());
    const vpn = LocalAddress('100.64.0.1', AddressKind.vpn);
    const mobile = LocalAddress('10.77.0.5', AddressKind.mobile);
    for (final (addresses, words) in const [
      (<LocalAddress>[], 'not on a network yet'),
      ([mobile], 'only has mobile data'),
      ([vpn, mobile], '100.64.0.1:47831 (VPN)'),
    ]) {
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          peerHostProvider.overrideWith(() => _Host(addresses)),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const HostScreen()),
      ));
      await tester.pump();
      expect(find.textContaining(words), findsOneWidget);
      final code = find.byType(PairingQr);
      expect(code, addresses.contains(vpn) ? findsOneWidget : findsNothing);
      if (addresses.contains(vpn)) {
        expect(tester.widget<PairingQr>(code).payload.addresses,
            ['100.64.0.1', '10.77.0.5']);
      }
    }
  });
}

class _Host extends PeerHostNotifier {
  _Host(this.addresses);
  final List<LocalAddress> addresses;

  @override
  PeerHostState build() => PeerHostState(
        loaded: true,
        status: PeerHostStatus.running,
        hostId: 'h',
        code: '123456',
        port: 47831,
        addresses: addresses,
      );
}
