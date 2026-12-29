import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/backup/models/google_backup_state.dart';
import 'package:rtsp_mixer/features/backup/models/settings_backup.dart';
import 'package:rtsp_mixer/features/backup/providers/google_backup_provider.dart';
import 'package:rtsp_mixer/features/backup/services/backup_lock.dart';
import 'package:rtsp_mixer/features/backup/services/drive_backups.dart';
import 'package:rtsp_mixer/features/backup/services/google_access.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/services/session_history_repository.dart';

import '../../support/logging.dart';
import '../onboarding/setup_harness.dart';

class _Access implements GoogleAccess {
  AccessTrouble? trouble;
  Completer<void>? person;
  final dropped = <String>[];
  String current = 'token-1';

  @override
  Future<GoogleGrant> connect() async {
    await person?.future;
    if (trouble case final trouble?) throw GoogleAccessException(trouble);
    return const GoogleGrant(refreshToken: 'very-secret-refresh');
  }

  @override
  void cancel() {
    if (!(person?.isCompleted ?? true)) {
      person!.completeError(
          const GoogleAccessException(AccessTrouble.cancelled));
    }
  }

  @override
  Future<String> token(GoogleGrant grant) async {
    if (trouble case final trouble?) throw GoogleAccessException(trouble);
    return current;
  }

  @override
  Future<void> drop(String token) async {
    dropped.add(token);
    current = 'token-2';
  }
}

/// The folder in memory.
class _Drive extends DriveBackups {
  final files = <String, (String, String, Uint8List)>{};
  int saves = 0;
  DriveTrouble? trouble;
  String takes = 'token-1';
  Completer<void>? slow;

  Future<void> _check(String token) async {
    await slow?.future;
    if (token != takes) throw const DriveException(DriveTrouble.tokenRefused);
    if (trouble case final trouble?) throw DriveException(trouble);
  }

  @override
  Future<String?> account(String token) async => 'parent@example.com';

  @override
  Future<List<StoredBackup>> list(String token) async {
    await _check(token);
    return [
      for (final MapEntry(:key, value: (deviceId, device, _)) in files.entries)
        StoredBackup(
            id: key,
            device: device,
            deviceId: deviceId,
            at: DateTime(2026, 12, 29, 20, 41)),
    ];
  }

  @override
  Future<String> save(String token, Uint8List bytes,
      {required String deviceId,
      required String device,
      String? fileId}) async {
    await _check(token);
    saves++;
    files['file-$deviceId'] = (deviceId, device, bytes);
    return 'file-$deviceId';
  }

  @override
  Future<Uint8List> read(String token, String id) async {
    await _check(token);
    return files[id]!.$3;
  }

  @override
  Future<void> delete(String token, String id) async {
    await _check(token);
    files.remove(id);
  }
}

class _Repo extends SessionHistoryRepository {
  _Repo(this.past);
  List<Session> past;
  @override
  Future<({Session? current, List<Session> past})> load() async =>
      (current: null, past: past);
  @override
  Future<void> save({Session? current, required List<Session> past}) async =>
      this.past = past;
}

Session _session(String id, int day, {String? detail}) => Session(
      id: id,
      startedAt: DateTime(2026, 12, day, 22),
      endedAt: DateTime(2026, 12, day + 1, 6),
      cameras: const [(id: 'a', name: 'Nursery')],
      events: [
        if (detail != null)
          HealthEvent(
              timestamp: DateTime(2026, 12, day, 23),
              type: HealthEventType.streamError,
              detail: detail),
      ],
    );

/// The app with a Google account to back up to.
class _App extends SetupHarness {
  _App({super.stored, List<Session> past = const [], _Drive? drive})
      : drive = drive ?? _Drive(),
        repo = _Repo(past);

  final _Drive drive;
  final _Repo repo;
  final access = _Access();

  @override
  List<Override> get more => [
        googleAccessProvider.overrideWithValue(access),
        driveBackupsProvider.overrideWithValue(drive),
        backupKeyMakerProvider.overrideWithValue(BackupKey.cheap),
        backupDeviceNameProvider.overrideWithValue(() async => 'Pixel 9'),
        sessionHistoryRepositoryProvider.overrideWithValue(repo),
      ];

  @override
  SessionHistoryNotifier history() => SessionHistoryNotifier();

  GoogleBackupNotifier get backup =>
      container.read(googleBackupProvider.notifier);
  GoogleBackupState get state => container.read(googleBackupProvider);

  SettingsBackup get saved =>
      SettingsBackup.tryParse(drive.files.values.last.$3)!;
}

const _user = {...SetupHarness.consoleUser, 'onboarding_done': 'true'};
const _pause = Duration(seconds: 25);

void main() {
  installAppLoggerTestIsolation();
  setUpAll(loadSetupFonts);

  Future<_App> connected(WidgetTester tester,
      {List<Session> past = const []}) async {
    final app = _App(stored: _user, past: past);
    await app.open(tester);
    // What keeps it at work in the app.
    app.container.listen(googleBackupProvider, (_, _) {});
    await settle(tester);
    expect(app.state.available, isTrue);
    expect(app.state.connected, isFalse);
    expect(await app.backup.connect(), isTrue);
    await settle(tester);
    return app;
  }

  testWidgets('backs up by itself, once for every change', (tester) async {
    final app = await connected(tester, past: [_session('one', 20)]);
    expect(app.state.account, 'parent@example.com');
    expect(app.state.withCameras, isFalse);
    expect(app.drive.saves, 0);
    await tester.pump(_pause);
    await settle(tester);
    expect(app.drive.saves, 1);
    expect(app.state.lastAt, isNotNull);
    expect(app.saved.sessions.single.id, 'one');
    expect(app.saved.locked, isNull);

    app.container.read(settingsProvider.notifier)
      ..setLook(AppLook.plain)
      ..setBatterySaverMode(true);
    await tester.pump(_pause);
    await settle(tester);
    expect(app.drive.saves, 2);
    expect(app.saved.settings.settings.look, AppLook.plain);
    // Back and forth is no change.
    app.container.read(settingsProvider.notifier)
      ..setBatterySaverMode(false)
      ..setBatterySaverMode(true);
    await tester.pump(_pause);
    await settle(tester);
    expect(app.drive.saves, 2);
    expect(app.drive.files, hasLength(1));
    await app.close(tester);
  });

  testWidgets('locks the cameras with the password', (tester) async {
    final app = await connected(tester, past: [
      _session('one', 20,
          detail: 'Failed to open rtsps://10.0.0.1:7441/AbCdEfGhIjKlMnOp'),
    ]);
    await app.backup.setPassword('correct horse');
    expect(app.state.withCameras, isTrue);
    await tester.pump(_pause);
    await settle(tester);
    final text = utf8.decode(gzip.decode(app.drive.files.values.last.$3));
    for (final secret in [
      FakeConsole.goodHost, FakeConsole.goodKey, 'AbCdEf', 'correct horse', //
      'very-secret-refresh',
    ]) {
      expect(text, isNot(contains(secret)));
    }
    final key =
        await BackupKey.cheap('correct horse', box: app.saved.locked);
    expect((await app.saved.unlock(key))!.access!.apiKey, FakeConsole.goodKey);
    // Neither is the password anywhere on the device.
    expect(await app.storage.read(GoogleBackupNotifier.storageKey),
        isNot(contains('correct horse')));

    await app.backup.leaveCamerasOut();
    await tester.pump(_pause);
    await settle(tester);
    expect(app.saved.locked, isNull);
    await app.close(tester);
  });

  testWidgets('waits while the app listens', (tester) async {
    final app = await connected(tester);
    await app.container.read(cameraNotifierProvider.future);
    app.container.read(cameraNotifierProvider.notifier).toggleCamera('a');
    await app.container.read(setupAudio.future);
    await app.player.startMonitoring();
    app.container.read(settingsProvider.notifier).setOledDark(true);
    await tester.pump(_pause);
    await tester.pump(const Duration(hours: 8));
    await app.backup.backUp();
    await settle(tester);
    expect(app.drive.saves, 0);
    await app.player.stopMonitoringAndCleanup();
    await tester.pump(_pause);
    await settle(tester);
    expect(app.drive.saves, 1);
    await app.close(tester);
  });

  testWidgets('notes a failure and tries again', (tester) async {
    final app = await connected(tester);
    app.drive.trouble = DriveTrouble.offline;
    await tester.pump(_pause);
    await settle(tester);
    expect(app.state.problem, BackupProblem.offline);
    app.drive.trouble = null;
    await tester.pump(GoogleBackupNotifier.retry);
    await settle(tester);
    expect(app.state.problem, isNull);
    expect(app.drive.saves, 1);

    // A token that ran out is not a failure.
    app.drive.takes = 'token-2';
    await app.backup.backUp();
    expect(app.access.dropped, ['token-1']);
    expect(app.drive.saves, 2);
    app.access.trouble = AccessTrouble.signInNeeded;
    await app.backup.backUp();
    expect(app.state.problem, BackupProblem.signInNeeded);
    await app.close(tester);
  });

  testWidgets('goes on after a restart, and stops when signed out',
      (tester) async {
    final app = await connected(tester);
    await tester.pump(_pause);
    await settle(tester);
    await app.reopen(tester);
    app.container.listen(googleBackupProvider, (_, _) {});
    await settle(tester);
    expect(app.state.connected, isTrue);
    await tester.pump(_pause);
    await settle(tester);
    expect(app.drive.saves, 1, reason: 'nothing changed');

    // A backup that is on its way must not bring the account back.
    app.drive.slow = Completer();
    unawaited(app.backup.backUp());
    await settle(tester);
    await app.container.read(authNotifierProvider.notifier).logout();
    app.drive.slow!.complete();
    await settle(tester);
    expect(app.state.connected, isFalse);
    expect(await app.storage.read(GoogleBackupNotifier.storageKey), isNull);
    expect(app.drive.files, hasLength(1), reason: 'the backup stays');
    await app.close(tester);
  });

  testWidgets('disconnecting keeps the backups', (tester) async {
    final app = await connected(tester);
    await app.backup.backUp();
    await app.backup.disconnect();
    app.container.read(settingsProvider.notifier).setOledDark(true);
    await tester.pump(_pause);
    await settle(tester);
    expect(app.state.connected, isFalse);
    expect(app.drive.saves, 1);
    expect(await app.storage.read(GoogleBackupNotifier.storageKey),
        isNot(contains('very-secret-refresh')));
    // The same device again, not another one in the list.
    await app.backup.connect();
    await app.backup.backUp();
    expect(app.drive.files, hasLength(1));
    await app.close(tester);
  });

  testWidgets('a new phone gets everything back in the setup',
      (tester) async {
    final old = await connected(tester,
        past: [_session('two', 21), _session('one', 20)]);
    await old.backup.setPassword('correct horse');
    await old.backup.backUp();
    await old.close(tester);

    final app = _App(drive: old.drive, past: [_session('own', 25)]);
    await app.open(tester);
    await tester.tapOn('Playful');
    await tester.tapOn('Restore from Google');
    await tester.tapOn('Connect Google');
    await tester.tapOn('Pixel 9');
    await tester.enterText(find.byType(TextField), 'wrong horse');
    await tester.tapOn('Unlock');
    expect(find.textContaining('not the password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'correct horse');
    await tester.tapOn('Unlock');
    expect(find.text('2 past sessions, added to those here'), findsOneWidget);
    await tester.tapOn('Use them');
    expect(await app.storage.read('api_key'), FakeConsole.goodKey);
    expect(app.repo.past.map((s) => s.id), ['own', 'two', 'one']);
    expect(app.state.withCameras, isTrue);
    expect(app.location, '/welcome');
    expect(find.text('Nursery'), findsWidgets);
    // Its own backups do not replace those of the old phone.
    await tester.pump(_pause);
    await settle(tester);
    expect(app.drive.files, hasLength(2));
    await app.close(tester);
  });

  testWidgets('a lost password costs only the cameras', (tester) async {
    final old = await connected(tester, past: [_session('one', 20)]);
    old.container.read(settingsProvider.notifier).setBatterySaverMode(true);
    await old.backup.setPassword('correct horse');
    await old.backup.backUp();
    await old.close(tester);

    final app = _App(stored: _user, drive: old.drive);
    await app.open(tester);
    unawaited(app.router.push('/backup'));
    await settle(tester);
    // The button is gone before everything is stored.
    app.slowStorage = const Duration(milliseconds: 200);
    await tester.tapOn('Connect Google');
    // It asks for a password for this device's own backups.
    expect(find.text('Choose a password'), findsOneWidget);
    await tester.tapOn('Cancel');
    await tester.tapOn('Restore or delete a backup');
    await tester.tapOn('Pixel 9');
    await tester.tapOn('Without the cameras');
    await tester.tapOn('Use them');
    expect(app.container.read(settingsProvider).batterySaverMode, isTrue);
    expect(app.repo.past.single.id, 'one');
    expect(await app.storage.read('api_key'), FakeConsole.goodKey);
    expect(app.state.withCameras, isFalse);
    await app.close(tester);
  });

  testWidgets('a password is asked for twice and has to be long enough',
      (tester) async {
    final app = await connected(tester);
    unawaited(app.router.push('/backup'));
    await settle(tester);
    await tester.tapOn('Include your cameras');
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, 'short');
    await tester.tapOn('Use it');
    expect(find.text('At least 8 characters'), findsOneWidget);
    await tester.enterText(fields.first, 'long enough');
    await tester.enterText(fields.last, 'long enouhg');
    await tester.tapOn('Use it');
    expect(find.text('Not the same as above'), findsOneWidget);
    expect(app.state.withCameras, isFalse);
    await tester.enterText(fields.last, 'long enough');
    await tester.tapOn('Use it');
    expect(app.state.withCameras, isTrue);
    await tester.tapOn('Include your cameras');
    expect(app.state.withCameras, isFalse);
    await app.close(tester);
  });

  testWidgets('thinking better of it is no error', (tester) async {
    final app = _App(stored: _user);
    await app.open(tester);
    unawaited(app.router.push('/backup'));
    await settle(tester);
    app.access.person = Completer();
    await tester.tapOn('Connect Google');
    expect(find.textContaining('Waiting for Google'), findsOneWidget);
    await tester.tapOn('Cancel');
    expect(find.text('Connect Google'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    app.access
      ..person = null
      ..trouble = AccessTrouble.notAllowed;
    await tester.tapOn('Connect Google');
    expect(find.textContaining('leave it ticked'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('without a Google client nothing of it is shown',
      (tester) async {
    final app = SetupHarness(stored: _user);
    await app.open(tester);
    unawaited(app.router.push('/settings'));
    await settle(tester);
    expect(find.text('Copy settings', skipOffstage: false), findsOneWidget);
    expect(find.text('Google backup', skipOffstage: false), findsNothing);
    await app.close(tester);
  });
}
