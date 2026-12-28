import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/helpers/inflate.dart';
import '../../../core/providers/settings_provider.dart';
import '../../cameras/models/protect_camera.dart';
import '../../monitoring/models/video_view.dart';
import '../../toy/helpers/cover_picture.dart' show smallerCover;
import '../../toy/helpers/sticker_picture.dart' show isCutSticker;
import '../../toy/models/channel_dress.dart';

/// How to reach the cameras. Everything in here is secret: whoever has it can
/// listen in.
@immutable
class CameraAccess {
  const CameraAccess({
    this.host,
    this.remoteHost,
    this.apiKey,
    this.cameras = const [],
  });

  /// The console, with its key. Both or neither.
  final String? host;
  final String? apiKey;
  final String? remoteHost;

  /// Cameras entered by their address.
  final List<ProtectCamera> cameras;

  bool get hasConsole => host != null && apiKey != null;
  bool get isEmpty => !hasConsole && cameras.isEmpty;

  Map<String, dynamic> toJson() => {
        if (hasConsole) ...{'host': host, 'apiKey': apiKey},
        'remoteHost': ?remoteHost,
        if (cameras.isNotEmpty)
          'cameras': [
            for (final c in cameras)
              {
                'id': c.id,
                'name': ?c.name,
                'url': c.defaultStreamUrl,
                'remoteUrl': ?c.remoteUrl,
              },
          ],
      };

  static CameraAccess? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String? text(Map<Object?, Object?> from, String key) {
      final value = from[key];
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final host = text(raw, 'host'), key = text(raw, 'apiKey');
    final both = host != null && key != null;
    final list = raw['cameras'];
    final access = CameraAccess(
      host: both ? host : null,
      apiKey: both ? key : null,
      remoteHost: text(raw, 'remoteHost'),
      cameras: [
        if (list is List)
          for (final c in list)
            if (c is Map)
              if ((text(c, 'id'), text(c, 'url')) case (final id?, final url?))
                if (_isStream(url))
                  ProtectCamera.manual(
                    id: id,
                    url: url,
                    name: text(c, 'name'),
                    remoteUrl: switch (text(c, 'remoteUrl')) {
                      final remote? when _isStream(remote) => remote,
                      _ => null,
                    },
                  ),
      ],
    );
    return access.isEmpty ? null : access;
  }

  /// The player opens what it is given, files on this phone included. From
  /// another phone only addresses of cameras are taken.
  static bool _isStream(String url) => switch (Uri.tryParse(url)?.scheme) {
        'rtsp' || 'rtsps' || 'http' || 'https' => true,
        _ => false,
      };
}

/// Everything that is worth taking to another phone. What belongs to this one
/// alone stays: sessions, paired phones, volumes.
@immutable
class SettingsBundle {
  const SettingsBundle({
    required this.settings,
    this.dresses = const {},
    this.views = const {},
    this.selected = const {},
    this.access,
  });

  final AppSettings settings;

  /// By camera id, like [views].
  final Map<String, ChannelDress> dresses;
  final Map<String, VideoView> views;

  /// Ids of the rooms that are on.
  final Set<String> selected;

  /// Null when the cameras were left out.
  final CameraAccess? access;

  static const _version = 1;

  /// Far more than any real one, and little enough to never hurt.
  static const maxBytes = 1024 * 1024;

  Map<String, dynamic> toJson() => {
        'app': 'roomtone',
        'version': _version,
        'settings': settings.toJson(),
        if (dresses.isNotEmpty)
          'dresses': {for (final e in dresses.entries) e.key: e.value.toJson()},
        if (views.isNotEmpty)
          'views': {for (final e in views.entries) e.key: e.value.toJson()},
        if (selected.isNotEmpty) 'selected': [...selected],
        'access': ?access?.toJson(),
      };

  SettingsBundle _dressed(ChannelDress Function(ChannelDress) change) =>
      SettingsBundle(
        settings: settings,
        dresses: {for (final e in dresses.entries) e.key: change(e.value)},
        views: views,
        selected: selected,
        access: access,
      );

  /// For a file, readable by people.
  Uint8List toFile() => utf8.encode(
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n');

  /// Null for anything that is not a bundle of ours; parts of it that make no
  /// sense are left out. Never throws.
  static SettingsBundle? tryParse(List<int> bytes) {
    if (bytes.length > maxBytes) return null;
    try {
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map || json['app'] != 'roomtone') return null;
      final version = json['version'];
      if (version is! int || version < 1 || version > _version) return null;
      final settings = json['settings'];
      if (settings is! Map<String, dynamic>) return null;
      Map<String, T> byId<T>(Object? raw, T Function(Object?) read) => {
            if (raw is Map)
              for (final e in raw.entries)
                if (e.key case final String id) id: read(e.value),
          };
      final selected = json['selected'];
      final stored = AppSettings.fromJson(settings);
      return SettingsBundle(
        // As far as the sliders go: the player gets these as they are.
        settings: stored.copyWith(
          audioBufferSeconds: stored.audioBufferSeconds.clamp(0.1, 1.0),
          levelThreshold: stored.levelThreshold.clamp(0.05, 0.6),
        ),
        dresses: byId(json['dresses'], ChannelDress.fromJson),
        views: byId(json['views'], VideoView.fromJson),
        selected: {
          if (selected is List) ...selected.whereType<String>(),
        },
        access: CameraAccess.fromJson(json['access']),
      );
    } catch (_) {
      return null;
    }
  }
}

/// A bundle as QR codes. One code holds little, so it is packed and, when that
/// is not enough, spread over several that are shown in turn.
abstract final class BundleCodes {
  static const _scheme = 'roomtone', _host = 'settings';

  /// Characters of data in one code: still easy to scan from screen to screen.
  static const _perCode = 480;
  static const _maxCodes = 60;

  /// More than this takes too long to hold a phone still.
  static const _patience = 40;

  /// The codes for [bundle], and whether pictures had to stay behind because
  /// there would be too many. Covers go in a smaller size.
  static ({List<String> codes, bool leftOut}) forScreen(SettingsBundle bundle) {
    var leftOut = false;
    // What does not get any smaller stays behind.
    ChannelDress smaller(ChannelDress d) {
      final cover = d.cover, picture = d.picture;
      var out = d;
      if (cover != null) {
        final small = smallerCover(cover);
        out = small == null
            ? out.copyWith(muffler: d.muffler)
            : out.copyWith(cover: small);
        leftOut |= small == null;
      }
      if (picture != null && isCutSticker(picture)) {
        final small = smallerCover(picture);
        out = small == null
            ? out.copyWith(noSticker: true)
            : out.copyWith(picture: small);
        leftOut |= small == null;
      }
      return out;
    }

    final small = bundle._dressed(smaller);
    var codes = encode(small);
    if (codes.length <= _patience) return (codes: codes, leftOut: leftOut);
    codes = encode(small._dressed((d) => d.copyWith(muffler: d.muffler)));
    if (codes.length > _patience) {
      codes = encode(bundle._dressed((d) => d.picture == null
          ? d.copyWith(muffler: d.muffler)
          : d.copyWith(muffler: d.muffler, noSticker: true)));
    }
    return (codes: codes, leftOut: true);
  }

  static List<String> encode(SettingsBundle bundle) {
    final data = base64Url
        .encode(ZLibCodec(level: 9)
            .encode(utf8.encode(jsonEncode(bundle.toJson()))))
        .replaceAll('=', '');
    final id = sha256.convert(utf8.encode(data)).toString().substring(0, 12);
    final count = (data.length / _perCode).ceil();
    return [
      for (var i = 0; i < count; i++)
        '$_scheme://$_host?t=$id&i=${i + 1}&n=$count&d='
            '${data.substring(i * _perCode, math.min(data.length, (i + 1) * _perCode))}',
    ];
  }
}

/// Puts the codes of a [SettingsBundle] back together, in whatever order they
/// are seen.
class BundleCollector {
  String? _id;
  int _count = 0;
  final Map<int, String> _parts = {};

  /// How many codes there are, 0 before the first.
  int get count => _count;
  int get seen => _parts.length;

  /// All codes were read and still made no sense, or come from a newer app.
  bool get failed => _failed;
  bool _failed = false;

  /// Takes one scanned code. The bundle once it is complete, otherwise null.
  /// Anything that is not one of ours is ignored. Never throws.
  SettingsBundle? add(String? raw) {
    try {
      final uri = Uri.tryParse(raw?.trim() ?? '');
      if (uri == null ||
          uri.scheme != BundleCodes._scheme ||
          uri.host != BundleCodes._host) {
        return null;
      }
      final q = uri.queryParameters;
      final id = q['t'], data = q['d'];
      final place = int.tryParse(q['i'] ?? ''), count = int.tryParse(q['n'] ?? '');
      if (id == null || data == null || place == null || count == null) {
        return null;
      }
      if (count < 1 ||
          count > BundleCodes._maxCodes ||
          place < 1 ||
          place > count) {
        return null;
      }
      if (id != _id || count != _count) {
        // Another phone, or the settings changed there.
        _id = id;
        _count = count;
        _parts.clear();
        _failed = false;
      }
      _parts[place] = data;
      if (_parts.length < count) return null;
      final whole = [for (var i = 1; i <= count; i++) _parts[i]!].join();
      final bundle = _open(whole, id);
      if (bundle == null) {
        _failed = true;
        _parts.clear();
      }
      return bundle;
    } catch (_) {
      return null;
    }
  }

  static SettingsBundle? _open(String data, String id) {
    try {
      final sum = sha256.convert(utf8.encode(data)).toString();
      if (!sum.startsWith(id)) return null;
      final packed = base64Url.decode(base64Url.normalize(data));
      return SettingsBundle.tryParse(
          inflate(packed, most: SettingsBundle.maxBytes));
    } catch (_) {
      return null;
    }
  }
}
