import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../core/logging/without_secrets.dart';
import '../../monitoring/models/health_event.dart';
import '../../monitoring/models/session.dart';
import '../../monitoring/services/session_history_repository.dart';
import '../../transfer/models/settings_bundle.dart';
import '../services/backup_lock.dart';

/// What lies in the person's Google account: settings and past sessions for
/// everyone who gets there, the way to the cameras only with the password.
@immutable
class SettingsBackup {
  const SettingsBackup({
    required this.settings,
    this.sessions = const [],
    this.locked,
  });

  /// Without the cameras.
  final SettingsBundle settings;

  /// Finished ones, the latest first.
  final List<Session> sessions;

  /// Null when the cameras were left out.
  final LockedBox? locked;

  static const _version = 1;

  /// As it is stored, and unpacked. A hundred busy nights are about 3 MB.
  static const maxBytes = 8 * 1024 * 1024;
  static const _maxUnpacked = 32 * 1024 * 1024;

  /// Without a [key] the cameras stay out, whatever [bundle] holds.
  static Future<Uint8List> write({
    required SettingsBundle bundle,
    required List<Session> sessions,
    BackupKey? key,
  }) async {
    final all = bundle.toJson();
    final access = all.remove('access'), selected = all.remove('selected');
    final locked = key == null || access == null
        ? null
        : await key.seal(utf8.encode(
            jsonEncode({'access': access, 'selected': ?selected})));
    final hosts = _hostsIn(bundle.access);
    return Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode({
      'app': 'roomtone-backup',
      'version': _version,
      'settings': all,
      'sessions': [
        for (final s in sessions)
          if (s.endedAt != null) _withoutAddresses(s, hosts).toJson(),
      ],
      'locked': ?locked?.toJson(),
    }))));
  }

  /// Null for anything that is not a backup of ours. Never throws.
  static SettingsBackup? tryParse(List<int> bytes) {
    if (bytes.length > maxBytes) return null;
    try {
      final json = jsonDecode(utf8.decode(_unpack(bytes)));
      if (json is! Map || json['app'] != 'roomtone-backup') return null;
      final version = json['version'];
      if (version is! int || version < 1 || version > _version) return null;
      final raw = json['settings'];
      if (raw is! Map<String, dynamic>) return null;
      final settings = SettingsBundle.tryParse(utf8.encode(jsonEncode(
          {...raw}
            ..remove('access')
            ..remove('selected'))));
      if (settings == null) return null;
      final sessions = json['sessions'];
      return SettingsBackup(
        settings: settings,
        sessions: [
          if (sessions is List)
            for (final s in sessions.take(SessionHistoryRepository.maxPast))
              ?_session(s),
        ],
        locked: LockedBox.fromJson(json['locked']),
      );
    } catch (_) {
      return null;
    }
  }

  /// The settings with the cameras. Null when [key] does not fit.
  Future<SettingsBundle?> unlock(BackupKey key) async {
    final box = locked;
    if (box == null) return null;
    final clear = await key.open(box);
    if (clear == null) return null;
    try {
      final inside = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      return SettingsBundle.tryParse(utf8.encode(jsonEncode({
        ...settings.toJson(),
        'access': ?inside['access'],
        'selected': ?inside['selected'],
      })));
    } catch (_) {
      return null;
    }
  }

  static List<int> _unpack(List<int> bytes) {
    final all = BytesBuilder(copy: false);
    // Stops in the middle: a small file can unpack to any size.
    final sink = gzip.decoder.startChunkedConversion(_Limited((part) {
      all.add(part);
      if (all.length > _maxUnpacked) throw const FormatException('too large');
    }));
    sink
      ..add(bytes)
      ..close();
    return all.takeBytes();
  }

  static Session? _session(Object? raw) {
    try {
      final session = Session.fromJson(raw as Map<String, dynamic>);
      // The id becomes the name of a file on this device.
      final fine = RegExp(r'^[a-z0-9]{1,32}$').hasMatch(session.id);
      return fine && session.endedAt != null ? session : null;
    } catch (_) {
      return null;
    }
  }
}

class _Limited implements Sink<List<int>> {
  _Limited(this._add);
  final void Function(List<int>) _add;
  @override
  void add(List<int> data) => _add(data);
  @override
  void close() {}
}

Set<String> _hostsIn(CameraAccess? access) {
  if (access == null) return const {};
  String? host(String? url) => url == null
      ? null
      : Uri.tryParse(url.contains('://') ? url : 'x://$url')?.host;
  return {
    for (final h in [
      host(access.host),
      host(access.remoteHost),
      for (final c in access.cameras) ...[
        host(c.defaultStreamUrl),
        host(c.remoteUrl),
      ],
    ])
      if (h != null && h.isNotEmpty) h,
  };
}

Session _withoutAddresses(Session s, Set<String> hosts) => Session(
      id: s.id,
      startedAt: s.startedAt,
      endedAt: s.endedAt,
      cameras: [
        for (final c in s.cameras)
          (id: c.id, name: withoutAddresses(c.name, hosts)),
      ],
      events: [
        for (final e in s.events)
          HealthEvent(
            timestamp: e.timestamp,
            type: e.type,
            cameraId: e.cameraId,
            cameraName: switch (e.cameraName) {
              final name? => withoutAddresses(name, hosts),
              null => null,
            },
            detail: switch (e.detail) {
              final detail? => withoutAddresses(detail, hosts),
              null => null,
            },
          ),
      ],
    );

/// [text] without anything that says where a camera or the console is. The
/// player quotes whole addresses in its errors. [hosts] are known names, which
/// look like any other word.
@visibleForTesting
String withoutAddresses(String text, Iterable<String> hosts) {
  var clean = withoutSecrets(text)
      .replaceAllMapped(_url, (m) => '${m[1]}***')
      .replaceAll(_ipv4, '***')
      .replaceAll(_ipv6, '***');
  for (final host in hosts) {
    clean = clean.replaceAll(
        RegExp('(?<![\\w.-])${RegExp.escape(host)}(?![\\w-])',
            caseSensitive: false),
        '***');
  }
  return clean;
}

final _url = RegExp(r'''\b([a-z][a-z0-9+.-]*://)[^\s"'<>]+''',
    caseSensitive: false);
final _ipv4 = RegExp(r'(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?!\d)(?::\d+)?');

/// A time of day has colons too, but never two in a row, nor seven.
final _ipv6 = RegExp(
    r'(?<![\w:])(?=[0-9a-f:]*::|(?:[0-9a-f]{1,4}:){7})[0-9a-f:]{3,}(?:%\w+)?',
    caseSensitive: false);
