import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/backup/models/settings_backup.dart';
import 'package:rtsp_mixer/features/backup/services/backup_lock.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';

final _night = DateTime(2026, 12, 27, 22, 48);

Session _session(String id, {String? detail, bool ended = true}) => Session(
      id: id,
      startedAt: _night,
      endedAt: ended ? _night.add(const Duration(hours: 8)) : null,
      cameras: const [(id: 'n', name: 'Nursery')],
      events: [
        HealthEvent(
          timestamp: _night,
          type: HealthEventType.streamError,
          cameraId: 'n',
          cameraName: 'Nursery',
          detail: detail,
        ),
      ],
    );

final _bundle = SettingsBundle(
  settings: const AppSettings(look: AppLook.plain),
  selected: const {'n', 'm1'},
  access: CameraAccess(
    host: '10.20.30.40',
    apiKey: 'very-secret-key',
    remoteHost: 'console.example.net',
    cameras: [
      ProtectCamera.manual(
          id: 'm1', url: 'rtsp://me:pw123@shed.local:554/x', name: 'Shed'),
    ],
  ),
);

/// All a stranger could read.
String _open(Uint8List file) => utf8.decode(gzip.decode(file));

void main() {
  late BackupKey key;
  setUpAll(() async => key = await BackupKey.cheap('correct horse'));

  group('the lock', () {
    test('opens with the same password only', () async {
      final made = await BackupKey.fromPassword('correct horse');
      final box = LockedBox.fromJson(
          jsonDecode(jsonEncode((await made.seal([1, 2, 3])).toJson())))!;
      final again = await BackupKey.fromPassword('correct horse', box: box);
      expect(await again.open(box), [1, 2, 3]);
      final wrong = await BackupKey.fromPassword('correct horsf', box: box);
      expect(await wrong.open(box), isNull);
      expect(await BackupKey.fromJson(jsonDecode(jsonEncode(made.toJson())))!
          .open(box), [1, 2, 3]);
    });

    test('is new every time, and notices a change', () async {
      final a = await key.seal([1, 2, 3]), b = await key.seal([1, 2, 3]);
      expect(a.data, isNot(b.data));
      a.data[13] ^= 1;
      expect(await key.open(a), isNull);
      final one = await BackupKey.fromPassword('x' * 8,
          cost: const LockCost(memory: 8, passes: 1));
      final two = await BackupKey.fromPassword('x' * 8,
          cost: const LockCost(memory: 8, passes: 1));
      expect(one.salt, isNot(two.salt));
    });

    test('refuses a box that would keep the phone busy', () async {
      final json = (await key.seal([1])).toJson();
      expect(LockedBox.fromJson(json), isNotNull);
      for (final bad in [
        {'memory': 1 << 30},
        {'passes': 1 << 30},
        {'passes': 0},
        {'memory': 'a'},
        {'salt': ''},
        {'data': '%'},
        {'kdf': 'none'},
      ]) {
        expect(LockedBox.fromJson({...json, ...bad}), isNull, reason: '$bad');
      }
    });
  });

  group('a backup', () {
    test('brings everything back with the password', () async {
      final file = await SettingsBackup.write(
          bundle: _bundle, sessions: [_session('abc')], key: key);
      final backup = SettingsBackup.tryParse(file)!;
      expect(backup.settings.settings, _bundle.settings);
      expect(backup.settings.access, isNull);
      expect(backup.settings.selected, isEmpty);
      expect(backup.sessions.single.id, 'abc');
      expect(backup.sessions.single.events.single.cameraName, 'Nursery');
      final opened = (await backup.unlock(key))!;
      expect(opened.toJson(), _bundle.toJson());
      expect(
          await backup.unlock(
              await BackupKey.cheap('something else', box: backup.locked)),
          isNull);
    });

    test('shows nobody where the cameras are', () async {
      final sessions = [
        for (final (i, detail) in const [
          'Failed to open rtsps://10.20.30.40:7441/AbCdEfGhIjKlMnOp?enableSrtp.',
          'tcp: Connection to 10.0.0.7:554 failed',
          'Failed to resolve hostname SHED.local: Name or service not known',
          'no route to fe80::1c2:3ff:fe4:5%wlan0',
          'rtsp://me:pw123@shed.local/x',
          'console.example.net: timed out',
        ].indexed)
          _session('s$i', detail: detail),
      ];
      for (final k in [key, null]) {
        final text = _open(await SettingsBackup.write(
            bundle: _bundle, sessions: sessions, key: k));
        for (final secret in [
          '10.20.30.40', '10.0.0.7', 'fe80', 'shed.local', 'SHED.local', //
          'pw123', 'very-secret-key', 'AbCdEf', 'console.example.net',
        ]) {
          expect(text, isNot(contains(secret)));
        }
        expect(text, contains('Failed to resolve hostname ***: Name'));
      }
    });

    test('has no cameras without a password', () async {
      final backup = SettingsBackup.tryParse(
          await SettingsBackup.write(bundle: _bundle, sessions: const []))!;
      expect(backup.locked, isNull);
      expect(await backup.unlock(key), isNull);
    });

    test('keeps words that only look like addresses', () {
      for (final fine in [
        'attempt 1 (cause=stream_error)',
        'missed 4.5 s of sound',
        'silent since 22:48:01',
        '2 cameras',
      ]) {
        expect(withoutAddresses(fine, const ['10.0.0.1']), fine);
      }
    });

    test('takes only finished sessions with a harmless id', () async {
      final file = await SettingsBackup.write(bundle: _bundle, sessions: [
        _session('fine'),
        _session('running', ended: false),
        _session('../../etc'),
      ]);
      expect(SettingsBackup.tryParse(file)!.sessions.map((s) => s.id),
          ['fine']);
    });

    test('is null for anything else, and never throws', () async {
      List<int> packed(Object? json) => gzip.encode(utf8.encode(jsonEncode(json)));
      final fine = jsonDecode(_open(
              await SettingsBackup.write(bundle: _bundle, sessions: const [])))
          as Map<String, dynamic>;
      expect(SettingsBackup.tryParse(packed(fine)), isNotNull);
      for (final bad in [
        <int>[],
        utf8.encode('hello'),
        _bundle.toFile(),
        packed([]),
        packed({...fine, 'version': 2}),
        packed({...fine, 'app': 'other'}),
        packed({...fine, 'settings': 3}),
      ]) {
        expect(SettingsBackup.tryParse(bad), isNull);
      }
      expect(SettingsBackup.tryParse(packed({...fine, 'sessions': [1, {}]}))!
          .sessions, isEmpty);
    });

    test('that unpacks to far too much is refused', () {
      final bomb = gzip.encode(Uint8List(200 * 1024 * 1024));
      expect(bomb.length, lessThan(SettingsBackup.maxBytes));
      expect(SettingsBackup.tryParse(bomb), isNull);
    });
  });
}
