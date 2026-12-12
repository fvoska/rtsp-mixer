import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/linux_storage.dart';

/// In-memory stand-in for `secret-tool`, keyed the way the real one is.
class FakeSecretTool {
  final items = <String, String>{};
  final calls = <List<String>>[];
  bool broken = false;

  Future<SecretToolResult> call(List<String> args, {String? stdin}) async {
    calls.add(args);
    if (broken) return const SecretToolResult(1, '', 'secret-tool: locked');
    String keyOf() => args[args.indexOf('key') + 1];
    switch (args.first) {
      case 'store':
        expect(args, containsAllInOrder(['application', 'roomtone']));
        items[keyOf()] = stdin!;
        return const SecretToolResult(0, '', '');
      case 'lookup':
        final v = items[keyOf()];
        return v == null
            ? const SecretToolResult(1, '', '')
            : SecretToolResult(0, v, '');
      case 'clear':
        if (args.contains('key')) {
          items.remove(keyOf());
        } else {
          items.clear();
        }
        return const SecretToolResult(0, '', '');
    }
    fail('unexpected secret-tool call $args');
  }
}

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('roomtone-cfg-'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('JsonFileStore', () {
    File file() => File('${dir.path}/roomtone/config.json');

    test('round-trips values and persists across instances', () async {
      final a = JsonFileStore(file());
      await a.write('host', '192.168.1.1');
      await a.write('auth_mode', 'unifi');
      expect(await a.read('host'), '192.168.1.1');

      final b = JsonFileStore(file());
      expect(await b.read('host'), '192.168.1.1');
      expect(await b.read('auth_mode'), 'unifi');
      expect(await b.read('missing'), isNull);
    });

    test('writes plain JSON a person can read', () async {
      await JsonFileStore(file()).write('host', 'h');
      expect(jsonDecode(file().readAsStringSync()), {'host': 'h'});
    });

    test('folder is 700 and file is 600', () async {
      await JsonFileStore(file()).write('host', 'h');
      expect(file().parent.statSync().mode & 0x1FF, 0x1C0); // 0700
      expect(file().statSync().mode & 0x1FF, 0x180); // 0600
    });

    test('concurrent writes all land', () async {
      final s = JsonFileStore(file());
      await Future.wait([
        for (var i = 0; i < 20; i++) s.write('k$i', 'v$i'),
      ]);
      final fresh = JsonFileStore(file());
      for (var i = 0; i < 20; i++) {
        expect(await fresh.read('k$i'), 'v$i');
      }
    });

    test('delete and deleteAll', () async {
      final s = JsonFileStore(file());
      await s.write('a', '1');
      await s.write('b', '2');
      await s.delete('a');
      expect(await JsonFileStore(file()).read('a'), isNull);
      expect(await JsonFileStore(file()).read('b'), '2');
      await s.deleteAll();
      expect(await JsonFileStore(file()).read('b'), isNull);
    });

    test('a corrupt file reads as empty instead of throwing', () async {
      file().parent.createSync(recursive: true);
      file().writeAsStringSync('{not json');
      final s = JsonFileStore(file());
      expect(await s.read('host'), isNull);
      await s.write('host', 'h');
      expect(await JsonFileStore(file()).read('host'), 'h');
    });
  });

  group('KeyringStore', () {
    test('stores one keyring item per key', () async {
      final tool = FakeSecretTool();
      final k = KeyringStore(run: tool.call);
      await k.write('api_key', 'secret-1');
      await k.write('peer_cameras', '[]');
      expect(tool.items, {'api_key': 'secret-1', 'peer_cameras': '[]'});
      expect(await k.read('api_key'), 'secret-1');
      expect(await k.read('manual_cameras'), isNull);
    });

    test('delete clears one item, deleteAll clears every roomtone item',
        () async {
      final tool = FakeSecretTool();
      final k = KeyringStore(run: tool.call);
      await k.write('api_key', 'a');
      await k.write('peer_cameras', 'b');
      await k.delete('api_key');
      expect(tool.items.keys, ['peer_cameras']);
      await k.deleteAll();
      expect(tool.items, isEmpty);
      expect(tool.calls.last, ['clear', 'application', 'roomtone']);
    });

    test('a failing secret-tool throws so the caller can fall back', () async {
      final tool = FakeSecretTool()..broken = true;
      final k = KeyringStore(run: tool.call);
      expect(() => k.write('api_key', 'a'), throwsA(isA<KeyringException>()));
      expect(() => k.read('api_key'), throwsA(isA<KeyringException>()));
    });
  });

  group('LinuxStorageBackend', () {
    late FakeSecretTool tool;
    late LinuxStorageBackend backend;
    File file() => File('${dir.path}/roomtone/config.json');

    setUp(() {
      tool = FakeSecretTool();
      backend = LinuxStorageBackend(
        keyring: KeyringStore(run: tool.call),
        config: JsonFileStore(file()),
      );
    });

    test('sensitive keys go to the keyring, never the config file', () async {
      await backend.write('api_key', 'secret');
      await backend.write('manual_cameras', '[{"url":"rtsp://u:p@h"}]');
      await backend.write('peer_cameras', '[{"token":"t"}]');
      await backend.write('host', '192.168.1.1');

      expect(tool.items.keys,
          unorderedEquals(['api_key', 'manual_cameras', 'peer_cameras']));
      final onDisk = file().readAsStringSync();
      expect(onDisk, isNot(contains('secret')));
      expect(onDisk, isNot(contains('rtsp://')));
      expect(jsonDecode(onDisk), {'host': '192.168.1.1'});

      expect(await backend.read('api_key'), 'secret');
      expect(await backend.read('host'), '192.168.1.1');
    });

    test('writing a config key never touches the keyring items', () async {
      await backend.write('api_key', 'secret');
      for (final k in ['was_monitoring', 'app_settings', 'mix_state']) {
        await backend.write(k, 'x');
      }
      expect(await backend.read('api_key'), 'secret');
    });

    test('keyring failure keeps sensitive values in memory, config on disk',
        () async {
      tool.broken = true;
      await backend.write('api_key', 'secret');
      await backend.write('host', 'h');
      expect(await backend.read('api_key'), 'secret');
      expect(await JsonFileStore(file()).read('host'), 'h');
      expect(file().readAsStringSync(), isNot(contains('secret')));
    });

    test('deleteAll clears both stores', () async {
      await backend.write('api_key', 'secret');
      await backend.write('host', 'h');
      await backend.deleteAll();
      expect(tool.items, isEmpty);
      expect(await backend.read('host'), isNull);
      expect(await backend.read('api_key'), isNull);
    });
  });

  test('configDirectory honours XDG_CONFIG_HOME, else ~/.config', () {
    expect(
      linuxConfigDirectory({'XDG_CONFIG_HOME': '/x/cfg', 'HOME': '/h'}).path,
      '/x/cfg/roomtone',
    );
    expect(linuxConfigDirectory({'HOME': '/h'}).path, '/h/.config/roomtone');
    expect(
      linuxConfigDirectory({'XDG_CONFIG_HOME': '', 'HOME': '/h'}).path,
      '/h/.config/roomtone',
    );
  });
}
