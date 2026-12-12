import 'dart:convert';

/// The desktop control protocol: one JSON object per line each way.
///
/// Spoken over `$XDG_RUNTIME_DIR/roomtone/control.sock` by the Omarchy bar
/// widget (`linux/omarchy-plugin/`). Requests:
/// - `{"op":"status"}`
/// - `{"op":"setVolume","id":"<camera>","volume":0-100}`
/// - `{"op":"toggleMute","id":"<camera>"}`
///
/// Every reply carries `ok`; failures carry `error`. Nothing here throws:
/// a bad request costs the caller an error reply, never the app a stream.

/// One camera as the widget sees it.
class ControlCamera {
  const ControlCamera({
    required this.id,
    required this.name,
    required this.status,
    required this.volume,
    required this.muted,
    required this.level,
  });

  final String id;
  final String name;

  /// `live`, `connecting`, `reconnecting`, `failed` or `idle`.
  final String status;

  /// 0–100.
  final double volume;
  final bool muted;

  /// Noise-floor-relative activity, 0–1 (the card meter's value).
  final double level;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'status': status,
    'volume': volume.round(),
    'muted': muted,
    'level': (level.clamp(0.0, 1.0) * 1000).round() / 1000,
  };
}

/// What the protocol can read and do. The app implements it on top of the
/// monitoring notifier; tests fake it.
abstract class ControlTarget {
  bool get monitoring;
  List<ControlCamera> cameras();

  /// Returns false when [id] is not a camera in the session.
  bool setVolume(String id, double volume);
  bool toggleMute(String id);
}

String _error(String message) => jsonEncode({'ok': false, 'error': message});
final String _ok = jsonEncode({'ok': true});

/// Answer one request line.
String handleControlRequest(String line, ControlTarget target) {
  try {
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return _error('not json');
    }
    if (decoded is! Map) return _error('not an object');
    final op = decoded['op'];
    switch (op) {
      case 'status':
        return jsonEncode({
          'ok': true,
          'monitoring': target.monitoring,
          'cameras': [for (final c in target.cameras()) c.toJson()],
        });
      case 'setVolume':
        final id = decoded['id'];
        final volume = decoded['volume'];
        if (id is! String || volume is! num || !volume.isFinite) {
          return _error('setVolume needs id and volume');
        }
        return target.setVolume(id, volume.toDouble().clamp(0.0, 100.0))
            ? _ok
            : _error('unknown camera');
      case 'toggleMute':
        final id = decoded['id'];
        if (id is! String) return _error('toggleMute needs id');
        return target.toggleMute(id) ? _ok : _error('unknown camera');
      default:
        return _error('unknown op');
    }
  } catch (e) {
    return _error('failed: $e');
  }
}
