import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/settings_backup.dart';

/// A backup as the list shows it.
@immutable
class StoredBackup {
  const StoredBackup({
    required this.id,
    required this.device,
    required this.deviceId,
    required this.at,
  });

  final String id;

  /// The name of the phone or computer it is from.
  final String device;
  final String? deviceId;
  final DateTime at;
}

enum DriveTrouble { offline, tokenRefused, full, gone, failed }

class DriveException implements Exception {
  const DriveException(this.trouble, [this.detail]);
  final DriveTrouble trouble;
  final String? detail;

  @override
  String toString() => ['DriveException(${trouble.name})', ?detail].join(' ');
}

/// The hidden folder of this app in Google Drive: one file per device. Every
/// call throws a [DriveException] and nothing else.
class DriveBackups {
  DriveBackups({Uri? base})
      : _base = base ?? Uri.parse('https://www.googleapis.com');

  final Uri _base;

  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    sendTimeout: const Duration(minutes: 1),
    receiveTimeout: const Duration(seconds: 30),
    validateStatus: (_) => true,
  ));

  static const _fields = 'id,name,modifiedTime,appProperties';

  /// Google takes 124 bytes for a property and its name together.
  static const _maxName = 100;

  /// The latest first.
  Future<List<StoredBackup>> list(String token) async {
    final found = <StoredBackup>[];
    String? page;
    do {
      final json = _json(await _send(token, 'GET', '/drive/v3/files', query: {
        'spaces': 'appDataFolder',
        'fields': 'nextPageToken,files($_fields)',
        'orderBy': 'modifiedTime desc',
        'pageSize': '100',
        'pageToken': ?page,
      }));
      final files = json['files'];
      if (files is List) found.addAll(files.map(_read).nonNulls);
      page = json['nextPageToken'] as String?;
    } while (page != null && found.length < 500);
    return found;
  }

  static StoredBackup? _read(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], at = DateTime.tryParse('${raw['modifiedTime']}');
    final own = raw['appProperties'];
    if (id is! String || at == null) return null;
    final device = own is Map ? own['device'] : null;
    final deviceId = own is Map ? own['deviceId'] : null;
    return StoredBackup(
      id: id,
      device: device is String && device.isNotEmpty ? device : 'A device',
      deviceId: deviceId is String ? deviceId : null,
      at: at.toLocal(),
    );
  }

  /// Puts [bytes] in the place of the last backup of this device, which is
  /// [fileId] if that still exists. Returns where it is now.
  Future<String> save(
    String token,
    Uint8List bytes, {
    required String deviceId,
    required String device,
    String? fileId,
  }) async {
    if (fileId != null) {
      try {
        return await _write(token, bytes, deviceId, device, fileId);
      } on DriveException catch (e) {
        if (e.trouble != DriveTrouble.gone) rethrow;
      }
    }
    // It may be there although nobody heard that it arrived.
    final mine =
        (await list(token)).where((b) => b.deviceId == deviceId).firstOrNull;
    return _write(token, bytes, deviceId, device, mine?.id);
  }

  Future<String> _write(String token, Uint8List bytes, String deviceId,
      String device, String? fileId) async {
    const boundary = 'roomtone-7d0f2c1e-part';
    final about = jsonEncode({
      'name': 'roomtone-$deviceId.json.gz',
      if (fileId == null) 'parents': ['appDataFolder'],
      'appProperties': {'device': _short(device), 'deviceId': deviceId},
    });
    final body = BytesBuilder(copy: false)
      ..add(utf8.encode('--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '$about\r\n--$boundary\r\n'
          'Content-Type: application/gzip\r\n\r\n'))
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--\r\n'));
    final json = _json(await _send(
      token,
      fileId == null ? 'POST' : 'PATCH',
      '/upload/drive/v3/files${fileId == null ? '' : '/$fileId'}',
      query: {'uploadType': 'multipart', 'fields': 'id'},
      body: body.takeBytes(),
      type: 'multipart/related; boundary=$boundary',
    ));
    final id = json['id'];
    return id is String
        ? id
        : throw const DriveException(DriveTrouble.failed, 'no id');
  }

  static String _short(String name) {
    var short = name.trim();
    while (utf8.encode(short).length > _maxName) {
      short = String.fromCharCodes(
          short.runes.take(short.runes.length - 1));
    }
    return short;
  }

  Future<Uint8List> read(String token, String id) =>
      _send(token, 'GET', '/drive/v3/files/$id', query: {'alt': 'media'});

  /// Fine when it is gone already.
  Future<void> delete(String token, String id) async {
    try {
      await _send(token, 'DELETE', '/drive/v3/files/$id');
    } on DriveException catch (e) {
      if (e.trouble != DriveTrouble.gone) rethrow;
    }
  }

  /// The address of the account, to tell people where their backups are.
  Future<String?> account(String token) async {
    final json = _json(await _send(token, 'GET', '/drive/v3/about',
        query: {'fields': 'user(emailAddress)'}));
    final user = json['user'];
    final address = user is Map ? user['emailAddress'] : null;
    return address is String && address.contains('@') ? address : null;
  }

  static Map<String, dynamic> _json(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } catch (_) {
      throw const DriveException(DriveTrouble.failed, 'not JSON');
    }
  }

  Future<Uint8List> _send(
    String token,
    String method,
    String path, {
    Map<String, String>? query,
    Uint8List? body,
    String? type,
  }) async {
    final int status;
    final all = BytesBuilder(copy: false);
    try {
      final response = await _dio.requestUri<ResponseBody>(
        _base.replace(path: path, queryParameters: query),
        data: body == null ? null : Stream.value(body),
        options: Options(
          method: method,
          responseType: ResponseType.stream,
          headers: {
            'Authorization': 'Bearer $token',
            if (body != null) Headers.contentLengthHeader: body.length,
          },
          contentType: type,
        ),
      );
      status = response.statusCode ?? 0;
      await for (final part in response.data!.stream) {
        all.add(part);
        if (all.length > SettingsBackup.maxBytes) {
          throw const DriveException(DriveTrouble.failed, 'too large');
        }
      }
    } on DriveException {
      rethrow;
    } on DioException catch (e) {
      throw DriveException(DriveTrouble.offline, e.type.name);
    } catch (e) {
      throw DriveException(DriveTrouble.offline, '${e.runtimeType}');
    }
    final bytes = all.takeBytes();
    if (status >= 200 && status < 300) return bytes;
    final reason = RegExp(r'"reason":\s*"(\w+)"')
        .firstMatch(utf8.decode(bytes, allowMalformed: true))?[1];
    throw DriveException(
      switch ((status, reason)) {
        (401, _) => DriveTrouble.tokenRefused,
        (404, _) => DriveTrouble.gone,
        (403, 'storageQuotaExceeded') => DriveTrouble.full,
        _ => DriveTrouble.failed,
      },
      ['status $status', ?reason].join(' '),
    );
  }
}

final driveBackupsProvider = Provider<DriveBackups>((ref) => DriveBackups());
