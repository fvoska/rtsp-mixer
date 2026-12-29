import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';

SettingsBundle _bundle({int cameras = 1, bool access = true}) => SettingsBundle(
      settings: const AppSettings(
          look: AppLook.plain,
          levelThreshold: 0.4,
          cameraOrder: ['b', 'a'],
          qualities: {'a': 'high'}),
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

  test('keeps an activity trigger as high as the slider goes', () {
    double read(double level) => SettingsBundle.tryParse(utf8.encode(jsonEncode({
          'app': 'roomtone',
          'version': 1,
          'settings': {'levelThreshold': level},
        })))!
            .settings
            .levelThreshold;
    expect(read(0.95), 0.95);
    expect(read(5), 0.95);
  });
}
