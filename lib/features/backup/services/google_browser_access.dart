import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/services/external_link_launcher.dart';
import 'google_access.dart';

/// Desktops: Google's page in the browser, which comes back to a port of this
/// computer that is open only meanwhile (RFC 8252, with PKCE). Google does not
/// take addresses like `roomtone://` for desktop apps.
class GoogleBrowserAccess implements GoogleAccess {
  GoogleBrowserAccess({
    required this.clientId,
    required this.clientSecret,
    Uri? signInPage,
    Uri? tokens,
    this.openPage = openExternalLink,
    this.patience = const Duration(minutes: 5),
  })  : signInPage = signInPage ??
            Uri.parse('https://accounts.google.com/o/oauth2/v2/auth'),
        tokens = tokens ?? Uri.parse('https://oauth2.googleapis.com/token');

  final String clientId, clientSecret;
  final Uri signInPage, tokens;
  final Future<bool> Function(Uri) openPage;

  /// How long the person may take.
  final Duration patience;

  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    sendTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    validateStatus: (_) => true,
  ));

  Completer<String>? _waiting;

  /// The one of the last minutes, and whose it is.
  ({String token, String refresh, DateTime until})? _now;

  static String _random() {
    final random = Random.secure();
    return base64Url
        .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
        .replaceAll('=', '');
  }

  @override
  Future<GoogleGrant> connect() async {
    cancel();
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } catch (e) {
      throw GoogleAccessException(AccessTrouble.failed, 'no local port: $e');
    }
    final waiting = _waiting = Completer<String>();
    // Nobody may be listening yet when it is cancelled.
    waiting.future.ignore();
    try {
      final state = _random(), verifier = _random();
      final back = 'http://127.0.0.1:${server.port}';
      server.listen((r) => unawaited(_answer(r, state, waiting)),
          onError: (Object e) => appLog('BACKUP', 'Waiting for Google: $e'));
      final opened = await openPage(signInPage.replace(queryParameters: {
        'client_id': clientId,
        'redirect_uri': back,
        'response_type': 'code',
        'scope': driveFolderScope,
        'state': state,
        'code_challenge': base64Url
            .encode(sha256.convert(ascii.encode(verifier)).bytes)
            .replaceAll('=', ''),
        'code_challenge_method': 'S256',
        // Both: which account, and a token that lasts also the second time.
        'prompt': 'select_account consent',
        'access_type': 'offline',
      }));
      if (!opened) {
        throw const GoogleAccessException(AccessTrouble.failed, 'no browser');
      }
      final code = await waiting.future.timeout(patience,
          onTimeout: () =>
              throw const GoogleAccessException(AccessTrouble.cancelled));
      final json = await _ask({
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': back,
      });
      final refresh = json['refresh_token'];
      // The person can untick it on Google's page.
      if (!'${json['scope']}'.split(' ').contains(driveFolderScope)) {
        throw const GoogleAccessException(AccessTrouble.notAllowed);
      }
      if (refresh is! String) {
        throw const GoogleAccessException(
            AccessTrouble.failed, 'no refresh token');
      }
      _keep(json, refresh);
      return GoogleGrant(refreshToken: refresh);
    } finally {
      if (identical(_waiting, waiting)) _waiting = null;
      // What was answered last still gets there.
      unawaited(server.close().catchError((_) {}));
    }
  }

  Future<void> _answer(
      HttpRequest request, String state, Completer<String> waiting) async {
    try {
      final q = request.uri.queryParameters;
      final response = request.response..persistentConnection = false;
      // Browsers ask for an icon too, and other programs may knock.
      if (request.method != 'GET' || request.uri.path != '/' ||
          q['state'] != state) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      final code = q['code'];
      response
        ..headers.contentType = ContentType.html
        ..write(_page(code != null));
      await response.close();
      if (waiting.isCompleted) return;
      if (code != null) {
        waiting.complete(code);
      } else {
        waiting.completeError(q['error'] == 'access_denied'
            ? const GoogleAccessException(AccessTrouble.cancelled)
            : GoogleAccessException(AccessTrouble.failed, q['error']));
      }
    } catch (e) {
      appLog('BACKUP', 'Answer to the browser: $e');
    }
  }

  static String _page(bool fine) => '''
<!doctype html><html lang="en"><meta charset="utf-8"><title>Roomtone</title>
<meta name="viewport" content="width=device-width">
<style>:root{color-scheme:light dark}body{font:18px/1.5 system-ui,sans-serif;
max-width:28em;margin:20vh auto;padding:0 1em}</style>
<h1>${fine ? 'All set' : 'Not connected'}</h1>
<p>You can close this page and go back to Roomtone.</p></html>''';

  @override
  void cancel() {
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null && !waiting.isCompleted) {
      waiting.completeError(
          const GoogleAccessException(AccessTrouble.cancelled));
    }
  }

  @override
  Future<String> token(GoogleGrant grant) async {
    final refresh = grant.refreshToken;
    if (refresh == null) {
      throw const GoogleAccessException(AccessTrouble.signInNeeded);
    }
    final now = _now;
    if (now != null &&
        now.refresh == refresh &&
        DateTime.now().isBefore(now.until)) {
      return now.token;
    }
    return _keep(
        await _ask({'grant_type': 'refresh_token', 'refresh_token': refresh}),
        refresh);
  }

  String _keep(Map<String, dynamic> json, String refresh) {
    final token = json['access_token'], seconds = json['expires_in'];
    if (token is! String) {
      throw const GoogleAccessException(AccessTrouble.failed, 'no token');
    }
    _now = (
      token: token,
      refresh: refresh,
      until: DateTime.now()
          .add(Duration(seconds: (seconds is int ? seconds : 600) - 60)),
    );
    return token;
  }

  @override
  Future<void> drop(String token) async {
    if (_now?.token == token) _now = null;
  }

  Future<Map<String, dynamic>> _ask(Map<String, String> fields) async {
    final Response<Object?> response;
    try {
      response = await _dio.postUri(
        tokens,
        data: {
          'client_id': clientId,
          if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
          ...fields,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
    } on DioException catch (e) {
      throw GoogleAccessException(AccessTrouble.offline, e.type.name);
    }
    final json = response.data;
    if (response.statusCode == 200 && json is Map<String, dynamic>) return json;
    final error = json is Map ? '${json['error']}' : '';
    throw GoogleAccessException(
      // Withdrawn, or not used for half a year.
      error == 'invalid_grant'
          ? AccessTrouble.signInNeeded
          : AccessTrouble.failed,
      'status ${response.statusCode} $error',
    );
  }
}
