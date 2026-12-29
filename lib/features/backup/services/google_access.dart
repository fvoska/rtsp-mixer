import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'google_browser_access.dart';

/// The hidden folder of this app in Google Drive, and nothing else in there.
const driveFolderScope = 'https://www.googleapis.com/auth/drive.appdata';

/// The Google client of this build, given with `--dart-define`; see
/// docs/google-backup-setup.md. Without one there is no backup.
///
/// Neither is a secret: Google counts a desktop app as unable to keep one.
/// Android needs none in the app, Google knows it by package and signature.
const _clientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
const _clientSecret = String.fromEnvironment('GOOGLE_CLIENT_SECRET');

enum AccessTrouble {
  /// The person closed the page or said no.
  cancelled,

  /// Signed in, but without the permission for the folder.
  notAllowed,

  /// The person has to connect again.
  signInNeeded,

  offline,

  /// This phone has no Google Play services.
  noGoogle,

  failed,
}

class GoogleAccessException implements Exception {
  const GoogleAccessException(this.trouble, [this.detail]);
  final AccessTrouble trouble;

  /// For the log. Never a token.
  final String? detail;

  @override
  String toString() =>
      ['GoogleAccessException(${trouble.name})', ?detail].join(' ');
}

/// What has to be remembered to get in again without the person. Secret.
@immutable
class GoogleGrant {
  const GoogleGrant({this.refreshToken, this.account});

  /// Android keeps this itself.
  final String? refreshToken;

  /// The address of the account, when Google told.
  final String? account;

  GoogleGrant of(String? account) =>
      GoogleGrant(refreshToken: refreshToken, account: account);
}

/// The way into the person's Google account. Everything throws a
/// [GoogleAccessException] and nothing else.
abstract interface class GoogleAccess {
  /// Asks the person.
  Future<GoogleGrant> connect();

  /// Gives up a [connect] that waits for the person.
  void cancel();

  /// For the next minutes. Never asks the person.
  Future<String> token(GoogleGrant grant);

  /// Google did not take [token] any more.
  Future<void> drop(String token);
}

/// Android: a sheet of Google Play services. See `GoogleAccess.kt`.
class AndroidGoogleAccess implements GoogleAccess {
  const AndroidGoogleAccess(
      [this._channel = const MethodChannel('tech.voska.rtsp_mixer/google')]);

  final MethodChannel _channel;

  @override
  Future<GoogleGrant> connect() async {
    await _authorize(ask: true);
    return const GoogleGrant();
  }

  @override
  void cancel() => unawaited(
      _channel.invokeMethod<void>('cancel').catchError((_) {}));

  @override
  Future<String> token(GoogleGrant grant) =>
      _authorize(ask: false, account: grant.account);

  Future<String> _authorize({required bool ask, String? account}) async {
    try {
      final token = await _channel.invokeMethod<String>('authorize', {
        'scope': driveFolderScope,
        'ask': ask,
        'account': ?account,
      });
      return token ??
          (throw const GoogleAccessException(AccessTrouble.failed, 'no token'));
    } on PlatformException catch (e) {
      throw GoogleAccessException(
        AccessTrouble.values.asNameMap()[e.code] ?? AccessTrouble.failed,
        e.message,
      );
    } on MissingPluginException {
      throw const GoogleAccessException(AccessTrouble.noGoogle);
    }
  }

  @override
  Future<void> drop(String token) async {
    try {
      await _channel.invokeMethod<void>('drop', {'token': token});
    } catch (_) {
      // The next request says what is wrong.
    }
  }
}

/// Null when this build or this platform cannot do it.
final googleAccessProvider = Provider<GoogleAccess?>((ref) {
  if (kIsWeb || _clientId.isEmpty) return null;
  if (Platform.isAndroid) return const AndroidGoogleAccess();
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    return GoogleBrowserAccess(
        clientId: _clientId, clientSecret: _clientSecret);
  }
  return null;
});
