import 'package:flutter/foundation.dart';

import '../services/backup_lock.dart';
import '../services/google_access.dart';

/// Why a backup did not work out.
enum BackupProblem {
  offline,
  signInNeeded,
  notAllowed,
  noGoogle,
  full,
  gone,
  unreadable,
  failed;

  String get words => switch (this) {
        offline => 'Google cannot be reached. Check the internet connection.',
        signInNeeded =>
          'Google does not let Roomtone in any more. Connect again.',
        notAllowed =>
          'Roomtone needs the permission for its own folder in Google Drive. '
              'Connect again and leave it ticked.',
        noGoogle => 'This phone has no Google Play services.',
        full => 'Your Google storage is full.',
        gone => 'This backup is not there any more.',
        unreadable =>
          'This backup cannot be read. It may be from a newer Roomtone.',
        failed => 'That did not work. Logs has the details.',
      };
}

class BackupException implements Exception {
  const BackupException(this.problem);
  final BackupProblem problem;

  @override
  String toString() => 'BackupException(${problem.name})';
}

/// What pages show.
@immutable
class GoogleBackupState {
  const GoogleBackupState({
    this.available = false,
    this.connected = false,
    this.connecting = false,
    this.saving = false,
    this.withCameras = false,
    this.account,
    this.deviceId,
    this.lastAt,
    this.problem,
  });

  /// False in a build or on a platform without it: nothing of it is shown.
  final bool available;
  final bool connected;

  /// The person is on Google's page.
  final bool connecting;
  final bool saving;

  /// The cameras are in it, behind the password.
  final bool withCameras;
  final String? account;

  /// Whose backup in the list is the one of this device.
  final String? deviceId;
  final DateTime? lastAt;

  /// Of the last backup; null when it worked.
  final BackupProblem? problem;
}

/// What this device remembers. Secret: it goes to secure storage only.
@immutable
class BackupMemory {
  const BackupMemory({
    required this.deviceId,
    this.grant,
    this.fileId,
    this.key,
    this.lastAt,
    this.digest,
  });

  /// Made up once, says nothing about the device.
  final String deviceId;

  /// Null while not connected.
  final GoogleGrant? grant;

  /// Where the backup of this device was last.
  final String? fileId;

  /// Null leaves the cameras out.
  final BackupKey? key;
  final DateTime? lastAt;

  /// Of what is in the last backup. Null makes a new one in any case.
  final String? digest;

  BackupMemory withKey(BackupKey? key) => BackupMemory(
        deviceId: deviceId,
        grant: grant,
        fileId: fileId,
        key: key,
        lastAt: lastAt,
      );

  BackupMemory saved(
          {required String fileId,
          required DateTime at,
          required String digest}) =>
      BackupMemory(
        deviceId: deviceId,
        grant: grant,
        fileId: fileId,
        key: key,
        lastAt: at,
        digest: digest,
      );

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        if (grant case final grant?)
          'grant': {
            'refreshToken': ?grant.refreshToken,
            'account': ?grant.account,
          },
        'fileId': ?fileId,
        'key': ?key?.toJson(),
        'lastAt': ?lastAt?.toIso8601String(),
        'digest': ?digest,
      };

  static BackupMemory? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String? text(Object? value) => value is String ? value : null;
    final deviceId = text(raw['deviceId']), grant = raw['grant'];
    if (deviceId == null) return null;
    return BackupMemory(
      deviceId: deviceId,
      grant: grant is Map
          ? GoogleGrant(
              refreshToken: text(grant['refreshToken']),
              account: text(grant['account']),
            )
          : null,
      fileId: text(raw['fileId']),
      key: BackupKey.fromJson(raw['key']),
      lastAt: DateTime.tryParse(text(raw['lastAt']) ?? ''),
      digest: text(raw['digest']),
    );
  }
}
