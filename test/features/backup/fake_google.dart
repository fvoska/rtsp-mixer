import 'dart:convert';
import 'dart:io';

import 'package:rtsp_mixer/features/backup/services/google_access.dart';

/// Google's token page and Drive, as far as the app uses them, on this
/// computer.
class FakeGoogle {
  FakeGoogle._(this._server) {
    base = Uri.parse('http://127.0.0.1:${_server.port}');
    _server.listen(_answer);
  }

  static Future<FakeGoogle> start() async => FakeGoogle._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  late final Uri base;

  /// By id.
  final files = <String, ({Map<String, dynamic> about, List<int> bytes})>{};
  final calls = <String>[];

  /// What came to the token page.
  final asked = <Map<String, String>>[];

  String goodToken = 'token-1';
  String scope = driveFolderScope;

  /// Answers with it instead, once.
  final failures = <(int, Object)>[];

  Future<void> close() => _server.close(force: true);

  static Map<String, Object> error(String reason) => {
        'error': {
          'errors': [
            {'reason': reason}
          ]
        }
      };

  Future<void> _answer(HttpRequest r) async {
    final body = await r.fold(<int>[], (all, part) => all..addAll(part));
    final path = r.uri.path;
    calls.add('${r.method} $path');
    Future<void> say(Object? json, [int status = 200]) async {
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(json));
      await r.response.close();
    }

    if (failures.isNotEmpty) {
      final (status, json) = failures.removeAt(0);
      return say(json, status);
    }
    if (path == '/token') {
      asked.add(Uri.splitQueryString(utf8.decode(body)));
      return say({
        'access_token': goodToken,
        'expires_in': 3600,
        'scope': scope,
        if (asked.last['grant_type'] == 'authorization_code')
          'refresh_token': 'refresh-1',
      });
    }
    if (r.headers.value('authorization') != 'Bearer $goodToken') {
      return say(error('authError'), 401);
    }
    final id = r.uri.pathSegments.last;
    if (path == '/drive/v3/about') {
      return say({
        'user': {'emailAddress': 'parent@example.com'}
      });
    }
    if (path.startsWith('/upload/')) {
      final (about, bytes) = _parts(body, r.headers.contentType!);
      final at = r.method == 'POST' ? 'f${files.length + 1}' : id;
      if (r.method == 'PATCH' && !files.containsKey(at)) {
        return say(error('notFound'), 404);
      }
      files[at] = (about: about, bytes: bytes);
      return say({'id': at});
    }
    if (path == '/drive/v3/files') {
      assert(r.uri.queryParameters['spaces'] == 'appDataFolder');
      return say({
        'files': [
          for (final MapEntry(:key, :value) in files.entries)
            {
              'id': key,
              'modifiedTime': '2026-12-29T20:41:00.000Z',
              ...value.about,
            },
        ],
      });
    }
    final file = files[id];
    if (file == null) return say(error('notFound'), 404);
    if (r.method == 'DELETE') {
      files.remove(id);
      r.response.statusCode = 204;
    } else {
      r.response.add(file.bytes);
    }
    await r.response.close();
  }

  static (Map<String, dynamic>, List<int>) _parts(
      List<int> body, ContentType type) {
    // Latin-1 keeps every byte as it is.
    final parts =
        latin1.decode(body).split('--${type.parameters['boundary']}');
    String inside(String part) =>
        part.substring(part.indexOf('\r\n\r\n') + 4, part.length - 2);
    return (
      jsonDecode(utf8.decode(latin1.encode(inside(parts[1])))),
      latin1.encode(inside(parts[2])),
    );
  }
}
