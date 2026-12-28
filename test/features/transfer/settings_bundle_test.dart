import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';

SettingsBundle _bundle({int cameras = 1, bool access = true}) => SettingsBundle(
      settings: const AppSettings(
          look: AppLook.plain, levelThreshold: 0.4, cameraOrder: ['b', 'a']),
      dresses: const {
        'a': ChannelDress(plastic: ToyPlastic.pink, emoji: '🦊'),
      },
      views: const {'a': VideoView(scale: 2, centerX: 0.4, centerY: 0.6)},
      selected: const {'a', 'm0'},
      access: access
          ? CameraAccess(
              host: '192.168.1.1',
              apiKey: 'top-secret-key',
              remoteHost: 'console.ts.net',
              cameras: [
                for (var i = 0; i < cameras; i++)
                  ProtectCamera.manual(
                    id: 'm$i',
                    url: 'rtsp://user:pass$i@10.0.0.$i:554/stream${i * 7919}',
                    name: 'Room $i',
                  ),
              ],
            )
          : null,
    );

void _same(SettingsBundle? read, SettingsBundle sent) {
  expect(jsonEncode(read!.toJson()), jsonEncode(sent.toJson()));
  expect(read.settings, sent.settings);
}

void main() {
  test('a file holds everything', () {
    final sent = _bundle(cameras: 2);
    final read = SettingsBundle.tryParse(sent.toFile());
    _same(read, sent);
    expect(read!.dresses['a']!.emoji, '🦊');
    expect(read.access!.cameras.last.defaultStreamUrl, contains('pass1@'));
  });

  test('without the cameras nothing secret is in it', () {
    final text = utf8.decode(_bundle(access: false).toFile());
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('192.168')));
    expect(SettingsBundle.tryParse(utf8.encode(text))!.access, isNull);
  });

  test('codes are put together in any order, seen more than once', () {
    for (final n in [0, 1, 40]) {
      final sent = _bundle(cameras: n);
      final codes = BundleCodes.encode(sent);
      expect(codes.length, n == 40 ? greaterThan(1) : anything);
      for (final code in codes) {
        expect(code.length, lessThan(560), reason: 'easy to scan');
      }
      final collector = BundleCollector();
      SettingsBundle? read;
      for (final code in [...codes.reversed, codes.first]) {
        read ??= collector.add(code);
      }
      _same(read, sent);
    }
  });

  test('codes of two phones are not mixed', () {
    final one = BundleCodes.encode(_bundle(cameras: 40));
    final two = BundleCodes.encode(_bundle(cameras: 41));
    final collector = BundleCollector()
      ..add(one[0])
      ..add(one[1]);
    expect(collector.seen, 2);
    collector.add(two[0]);
    expect(collector.seen, 1);
  });

  test('anything else a scanner sees is ignored', () {
    final collector = BundleCollector();
    for (final raw in [
      null, '', 'WIFI:S:home;;', 'https://example.com',
      'roomtone://pair?v=1&id=x&h=1.2.3.4&p=1&c=2', 'roomtone://settings',
      'roomtone://settings?t=a&i=0&n=1&d=x',
      'roomtone://settings?t=a&i=1&n=100000&d=x', 'roomtone://settings?%', //
    ]) {
      expect(collector.add(raw), isNull);
    }
    expect(collector.seen, 0);
    expect(collector.failed, isFalse);
  });

  String code(List<int> packed, {String? id}) {
    final data = base64Url.encode(packed).replaceAll('=', '');
    id ??= sha256.convert(utf8.encode(data)).toString().substring(0, 12);
    return 'roomtone://settings?t=$id&i=1&n=1&d=$data';
  }

  test('damaged codes, other content and a zip bomb say that they failed', () {
    final good = zlib.encode(_bundle().toFile());
    for (final bad in [
      code(good, id: 'deadbeef0000'),
      code([1, 2, 3]),
      code(zlib.encode(utf8.encode('{"app":"other"}'))),
      code(zlib.encode(List.filled(80 * 1024 * 1024, 0))),
    ]) {
      if (bad.length > 200000) continue;
      final collector = BundleCollector();
      expect(collector.add(bad), isNull);
      expect(collector.failed, isTrue);
    }
    expect(BundleCollector().add(code(good)), isNotNull);
  });

  test('a file that makes no sense gives null, never an exception', () {
    for (final text in [
      '', '[]', '{}', '{"app":"roomtone"}',
      '{"app":"roomtone","version":99,"settings":{}}',
      '{"app":"roomtone","version":1,"settings":[]}',
      '{"app":"roomtone","version":1,"settings":{"levelThreshold":"x"}}', //
    ]) {
      expect(SettingsBundle.tryParse(utf8.encode(text)), isNull, reason: text);
    }
    expect(SettingsBundle.tryParse([0xff, 0xfe]), isNull);
    expect(SettingsBundle.tryParse(List.filled(SettingsBundle.maxBytes + 1, 32)),
        isNull);
  });

  test('takes only what can be a camera, and values the sliders have', () {
    final read = SettingsBundle.tryParse(utf8.encode(jsonEncode({
      'app': 'roomtone',
      'version': 1,
      'settings': {'audioBufferSeconds': 9999, 'levelThreshold': -3},
      'access': {
        'host': '10.0.0.1',
        'cameras': [
          {'id': 'a', 'url': 'file:///data/secret'},
          {'id': 'b', 'url': 'rtsp://10.0.0.2/s', 'remoteUrl': 'edl://x'},
          {'id': 3, 'url': 'rtsp://x'},
          'nonsense',
        ],
      },
    })))!;
    expect(read.settings.audioBufferSeconds, 1.0);
    expect(read.settings.levelThreshold, 0.05);
    expect(read.access!.hasConsole, isFalse, reason: 'no key, no console');
    expect(read.access!.cameras.single.id, 'b');
    expect(read.access!.cameras.single.remoteUrl, isNull);
  });
}
