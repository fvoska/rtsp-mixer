import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../logging/app_logger.dart';
import 'key_value_backend.dart';

/// Linux storage: secrets in the desktop keyring, everything else in
/// `~/.config/roomtone/config.json`.
///
/// Replaces flutter_secure_storage on Linux. That plugin keeps every value in
/// ONE keyring item and rewrites the whole JSON blob on each write; in the app
/// a write read the blob back empty and wiped the saved login (see quick task
/// 261212-lnx). Here each secret is its own keyring item, so no write can
/// clobber another, and plain configuration lives in an XDG config file.

/// Keys whose values can carry credentials: the Unifi API key, manual RTSP
/// URLs (may embed `user:password@`), paired-phone URLs (bearer token), and the
/// Google token with the key of the backups.
const sensitiveStorageKeys = {
  'api_key',
  'manual_cameras',
  'peer_cameras',
  'google_backup',
};

/// `$XDG_CONFIG_HOME/roomtone`, falling back to `~/.config/roomtone`.
Directory linuxConfigDirectory([Map<String, String>? env]) {
  final e = env ?? Platform.environment;
  final xdg = e['XDG_CONFIG_HOME'];
  final base = (xdg != null && xdg.isNotEmpty) ? xdg : '${e['HOME']}/.config';
  return Directory('$base/roomtone');
}

/// String key/value map persisted as one JSON file.
///
/// Loaded once, then served from memory. Writes are serialised and atomic
/// (temp file + rename) so a crash mid-write leaves the old file intact. The
/// folder is 0700 and the file 0600: it holds console addresses and camera
/// names, nothing secret, but nothing other users need either.
class JsonFileStore implements KeyValueBackend {
  JsonFileStore(this.file);

  final File file;
  Future<Map<String, String>>? _loading;
  Future<void>? _pendingPersist;
  Future<void> _lastPersist = Future.value();

  /// Single-flight: every caller shares one load, so two early writes can't
  /// each read the file and lose the other's change.
  Future<Map<String, String>> _load() => _loading ??= _readFile();

  Future<Map<String, String>> _readFile() async {
    try {
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          return {
            for (final e in decoded.entries)
              if (e.key is String && e.value is String)
                e.key as String: e.value as String,
          };
        }
      }
    } catch (e) {
      // A corrupt file must not block startup: start empty, the next write
      // replaces it.
      appLog('STORAGE', 'config file unreadable, starting empty: $e');
    }
    return <String, String>{};
  }

  /// Applies [change] in memory at once, then persists. Writes coalesce: at
  /// most one disk write is queued, and it saves whatever the map holds when
  /// it runs, so a dragged volume slider costs a few writes, not hundreds.
  Future<void> _mutate(void Function(Map<String, String> map) change) async {
    final map = await _load();
    change(map);
    final pending = _pendingPersist;
    if (pending != null) return pending; // queued write will include this
    final run = _lastPersist.catchError((_) {}).then((_) {
      // From here on, further changes need a write of their own.
      _pendingPersist = null;
      return _persist(Map.of(map));
    });
    _pendingPersist = run;
    _lastPersist = run;
    return run;
  }

  Future<void> _persist(Map<String, String> map) async {
    final dir = file.parent;
    if (!await dir.exists()) await dir.create(recursive: true);
    await _chmod('700', dir.path);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(map),
      flush: true,
    );
    await _chmod('600', tmp.path);
    await tmp.rename(file.path);
  }

  static Future<void> _chmod(String mode, String path) async {
    final r = await Process.run('chmod', [mode, path]);
    if (r.exitCode != 0) throw FileSystemException('chmod $mode failed', path);
  }

  @override
  Future<String?> read(String key) async => (await _load())[key];

  @override
  Future<void> write(String key, String value) =>
      _mutate((m) => m[key] = value);

  @override
  Future<void> delete(String key) => _mutate((m) => m.remove(key));

  @override
  Future<void> deleteAll() => _mutate((m) => m.clear());
}

class SecretToolResult {
  const SecretToolResult(this.exitCode, this.stdout, this.stderr);
  final int exitCode;
  final String stdout;
  final String stderr;
}

typedef SecretToolRunner =
    Future<SecretToolResult> Function(List<String> args, {String? stdin});

class KeyringException implements Exception {
  KeyringException(this.message);
  final String message;
  @override
  String toString() => 'KeyringException: $message';
}

/// One keyring item per key, through `secret-tool` (ships with libsecret).
///
/// Items carry the attributes `application=roomtone key=<key>`, so they show
/// up readably in Seahorse and `secret-tool search application roomtone`.
class KeyringStore implements KeyValueBackend {
  KeyringStore({SecretToolRunner? run}) : _run = run ?? _runSecretTool;

  final SecretToolRunner _run;

  static const _app = ['application', 'roomtone'];

  static Future<SecretToolResult> _runSecretTool(
    List<String> args, {
    String? stdin,
  }) async {
    final p = await Process.start('secret-tool', args);
    final out = p.stdout.transform(utf8.decoder).join();
    final err = p.stderr.transform(utf8.decoder).join();
    if (stdin != null) p.stdin.write(stdin);
    await p.stdin.close();
    final code = await p.exitCode;
    return SecretToolResult(code, await out, await err);
  }

  Future<SecretToolResult> _call(List<String> args, {String? stdin}) async {
    final r = await _run(args, stdin: stdin);
    // `lookup` exits 1 with no stderr for "not found"; anything on stderr
    // (locked keyring, no Secret Service) is a real failure.
    if (r.exitCode != 0 && r.stderr.trim().isNotEmpty) {
      throw KeyringException('secret-tool ${args.first}: ${r.stderr.trim()}');
    }
    return r;
  }

  @override
  Future<String?> read(String key) async {
    final r = await _call(['lookup', ..._app, 'key', key]);
    return r.exitCode == 0 ? r.stdout : null;
  }

  @override
  Future<void> write(String key, String value) async {
    final r = await _call([
      'store',
      '--label=Roomtone: $key',
      ..._app,
      'key',
      key,
    ], stdin: value);
    if (r.exitCode != 0) throw KeyringException('secret-tool store failed');
  }

  @override
  Future<void> delete(String key) async {
    await _call(['clear', ..._app, 'key', key]);
  }

  @override
  Future<void> deleteAll() async {
    await _call(['clear', ..._app]);
  }
}

/// Routes [sensitiveStorageKeys] to the keyring and the rest to the config
/// file.
///
/// A keyring failure (no `secret-tool`, locked keyring) is logged once and the
/// secrets are kept in memory for this run, so the user can still log in and
/// listen; configuration keeps persisting regardless. Config-file failures
/// propagate, and StorageService falls back as it does on other platforms.
class LinuxStorageBackend implements KeyValueBackend {
  LinuxStorageBackend({required this.keyring, required this.config});

  /// The real thing: `~/.config/roomtone/config.json` + secret-tool.
  factory LinuxStorageBackend.system() => LinuxStorageBackend(
    keyring: KeyringStore(),
    config: JsonFileStore(File('${linuxConfigDirectory().path}/config.json')),
  );

  final KeyValueBackend keyring;
  final KeyValueBackend config;

  final _memorySecrets = <String, String>{};
  bool _keyringBroken = false;

  void _keyringFailed(Object e) {
    if (!_keyringBroken) {
      appLog(
        'STORAGE',
        'keyring unavailable, keeping secrets in memory for this run: $e',
      );
    }
    _keyringBroken = true;
  }

  @override
  Future<String?> read(String key) async {
    if (!sensitiveStorageKeys.contains(key)) return config.read(key);
    if (_keyringBroken) return _memorySecrets[key];
    try {
      return await keyring.read(key);
    } catch (e) {
      _keyringFailed(e);
      return _memorySecrets[key];
    }
  }

  @override
  Future<void> write(String key, String value) async {
    if (!sensitiveStorageKeys.contains(key)) return config.write(key, value);
    if (!_keyringBroken) {
      try {
        await keyring.write(key, value);
        return;
      } catch (e) {
        _keyringFailed(e);
      }
    }
    _memorySecrets[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (!sensitiveStorageKeys.contains(key)) return config.delete(key);
    _memorySecrets.remove(key);
    if (_keyringBroken) return;
    try {
      await keyring.delete(key);
    } catch (e) {
      _keyringFailed(e);
    }
  }

  @override
  Future<void> deleteAll() async {
    _memorySecrets.clear();
    if (!_keyringBroken) {
      try {
        await keyring.deleteAll();
      } catch (e) {
        _keyringFailed(e);
      }
    }
    await config.deleteAll();
  }
}
