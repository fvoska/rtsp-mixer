import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/backup/services/drive_backups.dart';
import 'package:rtsp_mixer/features/backup/services/google_access.dart';
import 'package:rtsp_mixer/features/backup/services/google_browser_access.dart';

import 'fake_google.dart';

Matcher _access(AccessTrouble trouble) => throwsA(
    isA<GoogleAccessException>().having((e) => e.trouble, 'trouble', trouble));
Matcher _drive(DriveTrouble trouble) => throwsA(
    isA<DriveException>().having((e) => e.trouble, 'trouble', trouble));

Future<(int, String)> _browse(Uri url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(url)).close();
    return (response.statusCode, await utf8.decodeStream(response));
  } finally {
    client.close();
  }
}

void main() {
  late FakeGoogle google;
  setUp(() async => google = await FakeGoogle.start());
  tearDown(() => google.close());

  group('the browser', () {
    /// [visit] is what the person and Google do with the page.
    GoogleBrowserAccess access(
            FutureOr<void> Function(Map<String, String> q, Uri back) visit,
            {Duration patience = const Duration(seconds: 5)}) =>
        GoogleBrowserAccess(
          clientId: 'client',
          clientSecret: 'public',
          tokens: google.base.replace(path: '/token'),
          patience: patience,
          openPage: (url) async {
            final q = url.queryParameters;
            unawaited(Future(() => visit(q, Uri.parse(q['redirect_uri']!))));
            return true;
          },
        );

    test('comes back with a code that only this app can use', () async {
      late Map<String, String> page;
      late (int, String) shown;
      final a = access((q, back) async {
        page = q;
        shown = await _browse(back.replace(
            path: '/', queryParameters: {'state': q['state'], 'code': 'c1'}));
      });
      final grant = await a.connect();
      expect(grant.refreshToken, 'refresh-1');
      expect(page['scope'], driveFolderScope);
      expect(Uri.parse(page['redirect_uri']!).host, '127.0.0.1');
      final sent = google.asked.single;
      expect(sent['code'], 'c1');
      expect(sent['redirect_uri'], page['redirect_uri']);
      expect(page['code_challenge_method'], 'S256');
      expect(
          page['code_challenge'],
          base64Url
              .encode(sha256.convert(ascii.encode(sent['code_verifier']!)).bytes)
              .replaceAll('=', ''));
      // Used until it is over or refused.
      expect(await a.token(grant), 'token-1');
      expect(google.asked, hasLength(1));
      google.goodToken = 'token-2';
      await a.drop('token-1');
      expect(await a.token(grant), 'token-2');
      expect(google.asked.last['refresh_token'], 'refresh-1');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(shown.$1, 200);
      expect(shown.$2, contains('go back to Roomtone'));
      await expectLater(_browse(Uri.parse(page['redirect_uri']!)),
          throwsA(isA<SocketException>()),
          reason: 'the port is closed again');
    });

    test('ignores whoever does not know the state', () async {
      final statuses = <int>[];
      final a = access((q, back) async {
        for (final wrong in [
          {'code': 'evil'},
          {'code': 'evil', 'state': 'x'},
        ]) {
          statuses.add(
              (await _browse(back.replace(path: '/', queryParameters: wrong)))
                  .$1);
        }
        await _browse(back.replace(
            path: '/', queryParameters: {'state': q['state'], 'code': 'good'}));
      });
      await a.connect();
      expect(statuses, [404, 404]);
      expect(google.asked.single['code'], 'good');
    });

    test('says why it did not work', () async {
      GoogleBrowserAccess answering(Map<String, String> with_) =>
          access((q, back) => _browse(back.replace(
              path: '/',
              queryParameters: {'state': q['state'], ...with_})).then((_) {}));
      await expectLater(answering({'error': 'access_denied'}).connect(),
          _access(AccessTrouble.cancelled));
      google.scope = 'openid';
      await expectLater(answering({'code': 'c'}).connect(),
          _access(AccessTrouble.notAllowed));
      final slow =
          access((_, _) {}, patience: const Duration(milliseconds: 50));
      await expectLater(slow.connect(), _access(AccessTrouble.cancelled));
      final given = access((_, _) {});
      final connecting = given.connect();
      final expected =
          expectLater(connecting, _access(AccessTrouble.cancelled));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      given.cancel();
      await expected;
    });

    test('knows a withdrawn permission from no network', () async {
      const grant = GoogleGrant(refreshToken: 'r');
      google.failures.add((400, {'error': 'invalid_grant'}));
      await expectLater(access((_, _) {}).token(grant),
          _access(AccessTrouble.signInNeeded));
      await google.close();
      await expectLater(
          access((_, _) {}).token(grant), _access(AccessTrouble.offline));
      await expectLater(access((_, _) {}).token(const GoogleGrant()),
          _access(AccessTrouble.signInNeeded));
    });
  });

  group('Drive', () {
    late DriveBackups drive;
    setUp(() => drive = DriveBackups(base: google.base));
    final bytes = Uint8List.fromList([0, 13, 10, 45, 45, 255]);

    Future<String> save({String device = 'Pixel', String? fileId}) =>
        drive.save('token-1', bytes,
            deviceId: 'd1', device: device, fileId: fileId);

    test('keeps one file per device, byte by byte', () async {
      final id = await save(device: 'Küche 📱');
      expect(google.files[id]!.about['parents'], ['appDataFolder']);
      expect(await save(fileId: id), id);
      // Nobody heard where the first one went.
      expect(await save(), id);
      await drive.save('token-1', bytes, deviceId: 'd2', device: 'Laptop');
      expect(google.files, hasLength(2));
      expect(await drive.read('token-1', id), bytes);
      final found = await drive.list('token-1');
      expect(found.map((b) => b.device), ['Pixel', 'Laptop']);
      expect(found.first.deviceId, 'd1');
    });

    test('makes a new one when the old one was deleted', () async {
      final id = await save();
      await drive.delete('token-1', id);
      await drive.delete('token-1', id);
      expect(google.files, isEmpty);
      expect(await save(fileId: id), isNotEmpty);
      expect(google.files, hasLength(1));
    });

    test('shortens a name Google would refuse', () async {
      final id = await save(device: '📱' * 80);
      final device =
          (google.files[id]!.about['appProperties'] as Map)['device'] as String;
      expect(utf8.encode(device).length, lessThanOrEqualTo(100));
      expect(device, '📱' * 25);
    });

    test('says why it did not work', () async {
      await expectLater(drive.list('old'), _drive(DriveTrouble.tokenRefused));
      await expectLater(
          drive.read('token-1', 'nope'), _drive(DriveTrouble.gone));
      google.failures.add((403, FakeGoogle.error('storageQuotaExceeded')));
      await expectLater(save(), _drive(DriveTrouble.full));
      google.failures.add((500, FakeGoogle.error('backendError')));
      await expectLater(save(), _drive(DriveTrouble.failed));
      await google.close();
      await expectLater(save(), _drive(DriveTrouble.offline));
    });
  });
}
