import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/providers/settings_provider.dart';
import '../../cameras/models/protect_camera.dart';
import '../../monitoring/models/video_view.dart';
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
  static const maxBytes = 4 * 1024 * 1024;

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
          levelThreshold: stored.levelThreshold
              .clamp(kMinLevelThreshold, kMaxLevelThreshold),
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
