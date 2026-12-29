import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/peer/helpers/peer_urls.dart';
import 'package:rtsp_mixer/features/peer/models/discovered_host.dart';
import 'package:rtsp_mixer/features/peer/models/pairing_payload.dart';
import 'package:rtsp_mixer/features/peer/models/peer_host_state.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_host_provider.dart';
import 'package:rtsp_mixer/features/peer/providers/peer_pairing_provider.dart';
import 'package:rtsp_mixer/features/peer/services/battery_monitor.dart';
import 'package:rtsp_mixer/features/peer/services/local_addresses.dart';
import 'package:rtsp_mixer/features/peer/services/mic_capture.dart';
import 'package:rtsp_mixer/features/peer/services/peer_address_resolver.dart';
import 'package:rtsp_mixer/features/peer/services/peer_finder.dart';
import 'package:rtsp_mixer/features/peer/services/peer_host_server.dart';
import 'package:rtsp_mixer/features/peer/services/peer_level_poller.dart';
import 'package:rtsp_mixer/features/peer/services/peer_pairing_client.dart';
import 'package:rtsp_mixer/features/peer/services/wav_stream.dart';

import '../../support/async.dart';

/// Phone to phone without a common Wi-Fi: every address is told, remembered
/// and tried, and the sound gets smaller.

DiscoveredHost _host(String id, String address, {bool mobile = false}) =>
    DiscoveredHost(
      hostId: id,
      name: 'Attic',
      address: address,
      port: 47831,
      protocol: 1,
      onMobileData: mobile,
      lastSeen: DateTime(2026),
    );

/// Answers for [hosts] by address, after their delay.
PeerProbe _network(Map<String, (String id, int ms)> hosts,
        {List<String>? asked}) =>
    (address, port) async {
      asked?.add('$address:$port');
      final host = hosts[address];
      if (host == null || port != 47831) return null;
      await Future<void>.delayed(Duration(milliseconds: host.$2));
      return _host(host.$1, address);
    };

class _Mic implements AudioCaptureSource {
  @override
  Future<bool> hasPermission({bool request = true}) async => true;
  @override
  Future<Stream<Uint8List>> start() async =>
      StreamController<Uint8List>().stream;
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _Client extends PeerPairingClient {
  _Client(this.probe);
  final PeerProbe probe;
  final codesSentTo = <String>[];

  @override
  Future<DiscoveredHost?> fetchInfo(String address, int port) =>
      probe(address, port);

  @override
  Future<PairResult> pair({
    required String address,
    required int port,
    required String code,
    required String clientId,
    required String clientName,
  }) async {
    codesSentTo.add(address);
    return const PairResult.success(
      token: 'tok',
      hostId: 'h',
      hostName: 'Attic',
      addresses: ['192.168.1.20', '100.64.0.1'],
    );
  }
}

int _fromUlaw(int u) {
  u = ~u & 0xFF;
  final magnitude = (((u & 0x0F) << 3) + 0x84) << ((u & 0x70) >> 4);
  return (u & 0x80) != 0 ? 0x84 - magnitude : magnitude - 0x84;
}

void main() {
  group('addresses', () {
    test('are told apart by their interface, unknown ones count as local', () {
      for (final (name, kind) in [
        ('wlan0', AddressKind.local),
        ('ap0', AddressKind.local),
        ('swlan0', AddressKind.local),
        ('eth0', AddressKind.local),
        ('something0', AddressKind.local),
        ('tun0', AddressKind.vpn),
        ('tailscale0', AddressKind.vpn),
        ('Tailscale', AddressKind.vpn),
        ('wg0', AddressKind.vpn),
        ('utun4', AddressKind.vpn),
        ('rmnet_data2', AddressKind.mobile),
        ('v4-rmnet_data1', AddressKind.mobile),
        ('ccmni1', AddressKind.mobile),
      ]) {
        expect(addressKindOf(name), kind, reason: name);
      }
    });

    test('Wi-Fi goes first, then the VPN, the mobile network last', () {
      expect(
        [
          for (final a in sortedAddresses(const [
            LocalAddress('10.77.0.5', AddressKind.mobile),
            LocalAddress('100.64.0.1', AddressKind.vpn),
            LocalAddress('10.0.0.3', AddressKind.local),
            LocalAddress('192.168.1.20', AddressKind.local),
          ]))
            a.address,
        ],
        ['192.168.1.20', '10.0.0.3', '100.64.0.1', '10.77.0.5'],
      );
    });

    test('what another phone says is only taken when it is an address', () {
      expect(knownAddresses(['10.0.0.1', 'evil.example', 7, '', '10.0.0.1']),
          ['10.0.0.1']);
      expect(knownAddresses('10.0.0.1'), isEmpty);
      expect(knownAddresses([for (var i = 0; i < 50; i++) '10.0.0.$i']),
          hasLength(8));
    });

    test('the page knows whether anybody can get in', () {
      PeerHostState on(List<LocalAddress> a) => PeerHostState(addresses: a);
      const wifi = LocalAddress('192.168.1.2', AddressKind.local);
      const vpn = LocalAddress('100.64.0.1', AddressKind.vpn);
      const mobile = LocalAddress('10.77.0.5', AddressKind.mobile);
      expect(on(const []).isReachable, isFalse);
      expect(on(const [mobile]).isReachable, isFalse);
      expect(on(const [mobile]).onMobileData, isTrue);
      expect(on(const [vpn, mobile]).isReachable, isTrue);
      expect(on(const [vpn, mobile]).onMobileData, isTrue);
      // Many phones keep a mobile address while they are on the Wi-Fi.
      expect(on(const [wifi, mobile]).onMobileData, isFalse);
    });
  });

  group('the QR code', () {
    const payload = PairingPayload(
      hostId: 'h',
      hostName: 'Attic',
      address: '192.168.1.20',
      others: ['100.64.0.1', '10.77.0.5'],
      port: 47831,
      code: '123456',
    );

    test('carries every address', () {
      expect(PairingPayload.tryParse('$payload')!.addresses,
          ['192.168.1.20', '100.64.0.1', '10.77.0.5']);
    });

    test('without them, from an older version, is still good', () {
      final old = PairingPayload.tryParse(
          'roomtone://pair?v=1&id=h&n=A&h=10.0.0.2&p=47831&c=123456')!;
      expect(old.addresses, ['10.0.0.2']);
      expect(
          PairingPayload.tryParse(
                  'roomtone://pair?v=1&id=h&h=10.0.0.2&p=1&c=1&a=,,x.y,')!
              .others,
          isEmpty);
    });
  });

  group('finding a phone', () {
    test('takes the address that answers with the right id', () async {
      final found = await findPeer(
        hostId: 'h',
        addresses: ['10.77.0.5', '192.168.1.20', '100.64.0.1'],
        ports: [47831],
        // Somebody else has the same address at the hotel.
        probe: _network({'10.77.0.5': ('other', 0), '100.64.0.1': ('h', 20)}),
      );
      expect(found?.address, '100.64.0.1');
    });

    test('at home prefers the Wi-Fi, even when the VPN answers first',
        () async {
      final found = await findPeer(
        hostId: 'h',
        addresses: ['192.168.1.20', '100.64.0.1'],
        ports: [47831],
        probe: _network({'192.168.1.20': ('h', 80), '100.64.0.1': ('h', 0)}),
      );
      expect(found?.address, '192.168.1.20');
    });

    test('gives up at once when nobody is there, and in time otherwise',
        () async {
      final clock = Stopwatch()..start();
      expect(
        await findPeer(
            hostId: 'h',
            addresses: ['10.0.0.1'],
            ports: [1],
            probe: _network({})),
        isNull,
      );
      expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
      expect(
        await findPeer(
          hostId: 'h',
          addresses: ['10.0.0.1'],
          ports: [1],
          timeout: const Duration(milliseconds: 50),
          probe: (_, _) => Completer<DiscoveredHost?>().future,
        ),
        isNull,
      );
    });

    test('a phone paired at home is found through its VPN address', () async {
      final asked = <String>[];
      final seen = await resolvePeer(
        ProtectCamera.peer(
          id: 'p',
          hostId: 'h',
          url: 'http://192.168.1.20:50123/roomtone/v1/audio.wav?token=t',
          addresses: const ['192.168.1.20', '100.64.0.1'],
        ),
        targets: () async => const [],
        probe: _network({'100.64.0.1': ('h', 0)}, asked: asked),
      );
      // Also when the app got its usual port back in the meantime.
      expect(seen?.url,
          'http://100.64.0.1:47831/roomtone/v1/audio.wav?token=t');
      expect(asked, contains('100.64.0.1:50123'));
    });
  });

  group('the small format', () {
    test('is asked for in the address and only there', () {
      const url = 'http://100.64.0.1:47831/roomtone/v1/audio.wav?token=a%2Bb';
      final lean = peerUrlInFormat(url, lean: true);
      expect(isLeanPeerUrl(lean), isTrue);
      expect(isLeanPeerUrl(url), isFalse);
      expect(peerUrlInFormat(lean, lean: false), url);
      expect(peerStatusUrlFromStream(lean), peerStatusUrlFromStream(url));
      expect(peerUrlInFormat('rtsp://10.0.0.1/x', lean: true),
          'rtsp://10.0.0.1/x');
      expect(isLeanPeerUrl(null), isFalse);
    });

    test('is µ-law: silence, the extremes, and close to what went in', () {
      expect(ulawFromPcm16(0), 0xFF);
      expect(ulawFromPcm16(32767), 0x80);
      expect(ulawFromPcm16(-32768), 0x00);
      for (var s = -32000; s <= 32000; s += 37) {
        final back = _fromUlaw(ulawFromPcm16(s));
        expect((back - s).abs(), lessThanOrEqualTo(math.max(8, s.abs() ~/ 16)),
            reason: '$s came back as $back');
      }
    });

    test('takes chunks that end in the middle of a sample', () {
      final pcm = Uint8List.fromList(
          [for (var i = 0; i < 200; i++) (i * 73) & 0xFF]);
      final whole = UlawEncoder().convert(pcm);
      final parts = UlawEncoder();
      final pieces = [
        ...parts.convert(pcm.sublist(0, 7)),
        ...parts.convert(pcm.sublist(7, 8)),
        ...parts.convert(Uint8List(0)),
        ...parts.convert(pcm.sublist(8, 101)),
        ...parts.convert(pcm.sublist(101)),
      ];
      expect(whole, hasLength(100));
      expect(pieces, whole);
    });

    test('is what the host sends when asked, half as much', () async {
      final audio = StreamController<Uint8List>.broadcast();
      final server = PeerHostServer(
        hostId: 'h',
        hostName: () => 'Attic',
        pairingCode: () => '123456',
        isTokenValid: (t) => t == 't',
        issueToken: (_, _) async => 't',
        audio: audio.stream,
        currentLevel: () => 0,
        currentAddresses: () => ['192.168.1.20', '100.64.0.1'],
        onMobileData: () => true,
      );
      addTearDown(audio.close);
      addTearDown(server.stop);
      final port = await server.start(
          bindAddress: InternetAddress.loopbackIPv4, preferredPort: 0);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      Future<List<int>> listen({required bool lean}) async {
        final req = await client.getUrl(Uri.parse(peerUrlInFormat(
            peerStreamUrl('127.0.0.1', port, 't'),
            lean: lean)));
        final got = <int>[];
        final sub = (await req.close()).listen(got.addAll);
        final want = 44 + (lean ? 1600 : 3200);
        await waitFor(() => server.connectionCount == 1, reason: 'connected');
        audio.add(Uint8List(3200));
        await waitFor(() => got.length >= want, reason: 'sound arrives');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await sub.cancel();
        await waitFor(() => server.connectionCount == 0, reason: 'gone');
        return got;
      }

      final small = await listen(lean: true);
      expect(small, hasLength(44 + 1600));
      final header = ByteData.sublistView(Uint8List.fromList(small), 0, 44);
      expect(header.getUint16(20, Endian.little), kWavMulaw);
      expect(header.getUint32(28, Endian.little), 16000);
      expect(header.getUint16(34, Endian.little), 8);
      expect(small.skip(44), everyElement(0xFF));
      expect(await listen(lean: false), hasLength(44 + 3200));

      // Where else it can be reached is only for those who may listen.
      final info = await PeerPairingClient().fetchInfo('127.0.0.1', port);
      expect(info!.onMobileData, isTrue);
      final open = await client.getUrl(Uri.parse(peerInfoUrl('127.0.0.1', port)));
      expect(await utf8.decodeStream(await open.close()),
          isNot(contains('100.64')));
      final status = await PeerLevelPoller.fetchStatus(
          peerStatusUrl('127.0.0.1', port, 't'), const Duration(seconds: 2));
      expect(status!['addresses'], ['192.168.1.20', '100.64.0.1']);
      expect(status['mobile'], isTrue);
      final paired = await PeerPairingClient().pair(
          address: '127.0.0.1',
          port: port,
          code: '123456',
          clientId: 'c',
          clientName: 'c');
      expect(paired.addresses, ['192.168.1.20', '100.64.0.1']);
    });
  });

  test('news from a phone is passed on once', () async {
    var addresses = ['192.168.1.20'];
    final told = <(List<String>, bool)>[];
    final poller = PeerLevelPoller(
      interval: const Duration(milliseconds: 5),
      onTold: (_, a, mobile) => told.add((a, mobile)),
      fetch: (_, _) async =>
          {'level': 0.1, 'addresses': addresses, 'mobile': addresses.length > 1},
    );
    addTearDown(poller.stopAll);
    poller.start('p', 'http://x/status');
    await waitFor(() => told.isNotEmpty, reason: 'first news');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(told, hasLength(1));
    addresses = ['100.64.0.1', '10.77.0.5'];
    await waitFor(() => told.length == 2, reason: 'second news');
    expect(told.last.$2, isTrue);
    expect(poller.isOnMobileData('p'), isTrue);
  });

  test('a VPN that is switched on while sharing shows up', () async {
    var now = const [LocalAddress('10.77.0.5', AddressKind.mobile)];
    final c = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(StorageService.inMemory()),
      audioCaptureSourceProvider.overrideWithValue(_Mic()),
      batterySourceProvider.overrideWithValue(const NoBatterySource()),
      peerHostOptionsProvider.overrideWithValue(PeerHostOptions(
        httpPort: 0,
        discoveryPort: 0,
        announce: false,
        useForegroundService: false,
        addresses: () async => now,
        addressInterval: const Duration(milliseconds: 10),
      )),
    ]);
    addTearDown(c.dispose);
    await c.read(peerHostProvider.notifier).start();
    expect(c.read(peerHostProvider).isReachable, isFalse);
    now = const [
      LocalAddress('100.64.0.1', AddressKind.vpn),
      LocalAddress('10.77.0.5', AddressKind.mobile),
    ];
    await waitFor(() => c.read(peerHostProvider).isReachable,
        reason: 'the VPN address is noticed');
    expect(c.read(peerHostProvider).addresses, now);
  });

  group('pairing with a QR code', () {
    late ProviderContainer c;
    late _Client client;
    late StorageService storage;

    void set(PeerProbe probe) {
      client = _Client(probe);
      storage = StorageService.inMemory();
      c = ProviderContainer(overrides: [
        storageProvider.overrideWithValue(storage),
        peerPairingClientProvider.overrideWithValue(client),
      ]);
      addTearDown(c.dispose);
      c.listen(peerPairingProvider, (_, _) {});
    }

    const payload = PairingPayload(
      hostId: 'h',
      hostName: 'Attic',
      address: '10.77.0.5',
      others: ['100.64.0.1'],
      port: 47831,
      code: '123456',
    );

    test('uses the address that works and remembers all of them', () async {
      set(_network({'10.77.0.5': ('stranger', 0), '100.64.0.1': ('h', 5)}));
      await c.read(cameraNotifierProvider.future);
      expect(await c.read(peerPairingProvider.notifier).pairWithPayload(payload),
          isTrue);
      expect(client.codesSentTo, ['100.64.0.1'],
          reason: 'nobody else gets to see the code');
      final phone = c.read(cameraNotifierProvider).value!.cameras.single;
      expect(phone.defaultStreamUrl, startsWith('http://100.64.0.1:47831/'));
      expect(phone.peerAddresses, ['192.168.1.20', '100.64.0.1']);
      expect((await storage.loadPeerCameras()).single['peerAddresses'],
          ['192.168.1.20', '100.64.0.1']);
    });

    test('says what is missing when no address answers', () async {
      set(_network({}));
      expect(await c.read(peerPairingProvider.notifier).pairWithPayload(payload),
          isFalse);
      expect(client.codesSentTo, isEmpty);
      final state = c.read(peerPairingProvider);
      expect(state.pairing, isFalse);
      expect(state.error, contains('Tailscale'));
    });
  });
}
