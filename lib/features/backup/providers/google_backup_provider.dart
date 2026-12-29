import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/models/session.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../../monitoring/providers/video_views_provider.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../../transfer/services/settings_transfer.dart';
import '../models/google_backup_state.dart';
import '../models/settings_backup.dart';
import '../services/backup_lock.dart';
import '../services/drive_backups.dart';
import '../services/google_access.dart';

typedef KeyMaker = Future<BackupKey> Function(String password,
    {LockedBox? box});

/// Replaced in widget tests, where nothing on another isolate ever finishes.
final backupKeyMakerProvider = Provider<KeyMaker>((ref) =>
    (password, {box}) => BackupKey.fromPassword(password, box: box));

/// What this device is called in the list of backups.
final backupDeviceNameProvider = Provider<Future<String> Function()>((ref) =>
    () async {
      try {
        if (!Platform.isAndroid) return Platform.localHostname;
        return await const MethodChannel('tech.voska.rtsp_mixer/google')
                .invokeMethod<String>('deviceName') ??
            'Android phone';
      } catch (_) {
        return 'This device';
      }
    });

/// Keeps a copy of settings and past sessions in the person's Google account,
/// and gets it back.
///
/// By itself, a while after something changed, and never while the app listens:
/// nothing in here may get in the way of the sound. A failure is only noted.
class GoogleBackupNotifier extends Notifier<GoogleBackupState> {
  static const storageKey = 'google_backup';

  /// Somebody who changes one thing often changes another.
  static const settle = Duration(seconds: 20);
  static const retry = Duration(minutes: 15);

  GoogleAccess? _access;
  BackupMemory? _memory;
  Future<void> _loaded = Future.value();
  Timer? _next;
  Future<void>? _saving;
  bool _connecting = false;
  BackupProblem? _problem;

  /// Counts up with every change of account, so that an answer to the one
  /// before does not come back to life.
  int _life = 0;

  @override
  GoogleBackupState build() {
    _access = ref.watch(googleAccessProvider);
    ref.onDispose(() {
      _life++;
      _next?.cancel();
      _access?.cancel();
    });
    if (_access == null) return const GoogleBackupState();
    void changed(Object? _, Object? _) => _soon();
    ref
      ..listen(signOutsProvider, (_, _) => _forget())
      ..listen(settingsProvider, changed)
      ..listen(channelDressProvider, changed)
      ..listen(videoViewsProvider, changed)
      ..listen(authNotifierProvider, changed)
      ..listen(cameraNotifierProvider, changed)
      ..listen<List<Session>?>(
          sessionHistoryProvider.select((s) => s.value?.past), changed)
      // The end of a session makes up for what had to wait.
      ..listen(
          audioPlayerProvider
              .select((s) => s.value?.cameras.isNotEmpty ?? false),
          changed);
    _loaded = _load();
    return const GoogleBackupState(available: true);
  }

  Future<void> _load() async {
    final life = _life;
    try {
      final storage = ref.read(storageProvider);
      // It wipes what an earlier installation left.
      await storage.ensureFreshInstallChecked();
      final raw = await storage.read(storageKey);
      if (raw == null || life != _life) return;
      _memory = BackupMemory.fromJson(jsonDecode(raw));
      _show();
      _soon();
    } catch (e) {
      appLog('BACKUP', 'Could not load: ${e.runtimeType}');
    }
  }

  void _show() {
    final memory = _memory, grant = memory?.grant;
    state = GoogleBackupState(
      available: true,
      connected: grant != null,
      connecting: _connecting,
      saving: _saving != null,
      withCameras: grant != null && memory?.key != null,
      account: grant?.account,
      deviceId: memory?.deviceId,
      lastAt: grant == null ? null : memory?.lastAt,
      problem: _problem,
    );
  }

  Future<void> _remember(BackupMemory memory) async {
    _memory = memory;
    _show();
    try {
      await ref
          .read(storageProvider)
          .write(storageKey, jsonEncode(memory.toJson()));
    } catch (e) {
      appLog('BACKUP', 'Could not store: ${e.runtimeType}');
    }
  }

  /// Signed out: storage is about to be wiped, with everything of this.
  void _forget() {
    _life++;
    _next?.cancel();
    _access?.cancel();
    _memory = null;
    _problem = null;
    _saving = null;
    _connecting = false;
    _show();
  }

  /// Asks the person. False when they thought better of it. Throws a
  /// [BackupException].
  Future<bool> connect() async {
    final access = _access;
    if (access == null || _connecting) return false;
    await _loaded;
    final life = _life;
    _connecting = true;
    _show();
    try {
      final grant = await access.connect();
      if (life != _life) return false;
      // Only to show it, and to pick the same one next time.
      String? account;
      try {
        account = await ref
            .read(driveBackupsProvider)
            .account(await access.token(grant));
      } catch (e) {
        appLog('BACKUP', 'Account unknown: $e');
      }
      if (life != _life) return false;
      _life++;
      _saving = null;
      _problem = null;
      final before = _memory;
      appLog('BACKUP', 'Connected to Google');
      await _remember(BackupMemory(
        deviceId: before?.deviceId ?? _newId(),
        grant: grant.of(account),
        key: before?.key,
      ));
      _soon();
      return true;
    } catch (e) {
      if (e case GoogleAccessException(trouble: AccessTrouble.cancelled)) {
        return false;
      }
      throw BackupException(_problemOf(e));
    } finally {
      _connecting = false;
      if (ref.mounted) _show();
    }
  }

  void cancelConnect() => _access?.cancel();

  /// Forgets the account on this device. The backups stay where they are.
  Future<void> disconnect() async {
    final memory = _memory;
    if (memory == null) return;
    _life++;
    _next?.cancel();
    _saving = null;
    _problem = null;
    appLog('BACKUP', 'Disconnected from Google');
    await _remember(BackupMemory(deviceId: memory.deviceId));
  }

  /// From now on the cameras are in it, behind [password].
  Future<void> setPassword(String password) async =>
      useKey(await ref.read(backupKeyMakerProvider)(password));

  /// The key of a backup that was just restored goes on with this device.
  Future<void> useKey(BackupKey key) async {
    if (_memory case final memory? when memory.grant != null) {
      await _remember(memory.withKey(key));
      _soon();
    }
  }

  /// The next backup is without the cameras.
  Future<void> leaveCamerasOut() async {
    if (_memory case final memory?) {
      await _remember(memory.withKey(null));
      _soon();
    }
  }

  void _soon([Duration after = settle]) {
    if (_memory?.grant == null) return;
    _next?.cancel();
    _next = Timer(after, () => unawaited(_byItself()));
  }

  Future<void> _byItself() async {
    try {
      // Its end calls again.
      if (ref.read(settingsTransferProvider).isListening) return;
      if (_saving != null) return _soon();
      // Before the setup there is nothing worth keeping.
      final auth = ref.read(authNotifierProvider).value;
      if (!(auth?.isAuthenticated ?? false)) return;
      await _save(onlyChanges: true);
    } catch (e) {
      appLog('BACKUP', 'No backup: $e');
    }
  }

  /// Now, because somebody asked. See [GoogleBackupState.problem] for how it
  /// went. Not while listening.
  Future<void> backUp() async {
    if (_memory?.grant == null ||
        ref.read(settingsTransferProvider).isListening) {
      return;
    }
    _next?.cancel();
    await _save(onlyChanges: false);
  }

  Future<void> _save({required bool onlyChanges}) {
    final running = _saving;
    if (running != null) return running;
    late final Future<void> mine;
    mine = _saveNow(onlyChanges).whenComplete(() {
      if (!identical(_saving, mine)) return;
      _saving = null;
      if (ref.mounted) _show();
    });
    _saving = mine;
    _show();
    return mine;
  }

  Future<void> _saveNow(bool onlyChanges) async {
    final life = _life;
    try {
      // What is still being loaded must not be taken for empty.
      await ref.read(settingsProvider.notifier).loaded;
      final past = (await ref.read(sessionHistoryProvider.future)).past;
      // With the cameras also when they stay out: their addresses are what has
      // to be taken out of the sessions.
      final bundle =
          await ref.read(settingsTransferProvider).collect(withCameras: true);
      final memory = _memory;
      if (memory == null || memory.grant == null || life != _life) return;
      final key = memory.key;
      final digest = sha256
          .convert(utf8.encode(jsonEncode([
            key == null
                ? ({...bundle.toJson()}
                  ..remove('access')
                  ..remove('selected'))
                : bundle.toJson(),
            for (final s in past) s.toJson(),
          ])))
          .toString();
      if (onlyChanges && digest == memory.digest) {
        _problem = null;
        return;
      }
      // A backup nobody can open is worse than one with fewer nights.
      var sessions = past;
      var bytes = await SettingsBackup.write(
          bundle: bundle, sessions: sessions, key: key);
      while (SettingsBackup.tryParse(bytes) == null) {
        if (sessions.isEmpty) {
          throw const BackupException(BackupProblem.failed);
        }
        sessions = sessions.take(sessions.length ~/ 2).toList();
        bytes = await SettingsBackup.write(
            bundle: bundle, sessions: sessions, key: key);
      }
      final device = await ref.read(backupDeviceNameProvider)();
      final fileId = await _inDrive((drive, token) => drive.save(token, bytes,
          deviceId: memory.deviceId, device: device, fileId: memory.fileId));
      if (life != _life) return;
      appLog('BACKUP', 'Saved ${bytes.length} bytes, '
          '${sessions.length} sessions, cameras: ${key != null}');
      _problem = null;
      final now = _memory ?? memory;
      await _remember(now.saved(
        fileId: fileId,
        at: DateTime.now(),
        // The password was changed meanwhile: that makes another one.
        digest: identical(now.key, key) ? digest : '',
      ));
    } catch (e) {
      if (life != _life) return;
      _problem = _problemOf(e);
      _soon(retry);
    }
  }

  /// All backups of the account, the latest first. This and the following throw
  /// a [BackupException].
  Future<List<StoredBackup>> list() =>
      _or(() => _inDrive((drive, token) => drive.list(token)));

  Future<SettingsBackup> open(StoredBackup backup) => _or(() async =>
      SettingsBackup.tryParse(
          await _inDrive((drive, token) => drive.read(token, backup.id))) ??
      (throw const BackupException(BackupProblem.unreadable)));

  Future<void> delete(StoredBackup backup) =>
      _or(() => _inDrive((drive, token) => drive.delete(token, backup.id)));

  Future<T> _or<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } catch (e) {
      throw BackupException(_problemOf(e));
    }
  }

  Future<T> _inDrive<T>(
      Future<T> Function(DriveBackups drive, String token) ask) async {
    await _loaded;
    final access = _access, grant = _memory?.grant;
    if (access == null || grant == null) {
      throw const BackupException(BackupProblem.signInNeeded);
    }
    final drive = ref.read(driveBackupsProvider);
    final token = await access.token(grant);
    try {
      return await ask(drive, token);
    } on DriveException catch (e) {
      if (e.trouble != DriveTrouble.tokenRefused) rethrow;
      await access.drop(token);
      return ask(drive, await access.token(grant));
    }
  }

  static BackupProblem _problemOf(Object e) {
    // Others may quote what they stumbled over.
    final known = e is BackupException ||
        e is GoogleAccessException ||
        e is DriveException;
    appLog('BACKUP', known ? '$e' : 'Failed: ${e.runtimeType}');
    return switch (e) {
      BackupException(:final problem) => problem,
      GoogleAccessException(:final trouble) => switch (trouble) {
          AccessTrouble.offline => BackupProblem.offline,
          AccessTrouble.signInNeeded => BackupProblem.signInNeeded,
          AccessTrouble.notAllowed => BackupProblem.notAllowed,
          AccessTrouble.noGoogle => BackupProblem.noGoogle,
          AccessTrouble.cancelled ||
          AccessTrouble.failed =>
            BackupProblem.failed,
        },
      DriveException(:final trouble) => switch (trouble) {
          DriveTrouble.offline => BackupProblem.offline,
          DriveTrouble.tokenRefused => BackupProblem.signInNeeded,
          DriveTrouble.full => BackupProblem.full,
          DriveTrouble.gone => BackupProblem.gone,
          DriveTrouble.failed => BackupProblem.failed,
        },
      _ => BackupProblem.failed,
    };
  }

  static String _newId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++) random.nextInt(36).toRadixString(36),
    ].join();
  }
}

final googleBackupProvider =
    NotifierProvider<GoogleBackupNotifier, GoogleBackupState>(
        GoogleBackupNotifier.new);
