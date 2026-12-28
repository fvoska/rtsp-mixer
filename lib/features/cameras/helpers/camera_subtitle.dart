import '../../peer/helpers/peer_urls.dart';
import '../models/protect_camera.dart';

/// A name that can be drawn: never empty, on one line, and without the broken
/// half of an emoji, which text layout refuses.
String cameraName(ProtectCamera cam) {
  final name = String.fromCharCodes([
    for (final r in (cam.name ?? '').runes)
      r >= 0xD800 && r <= 0xDFFF ? 0xFFFD : r,
  ]).replaceAll(RegExp(r'\s+'), ' ').trim();
  return name.isEmpty ? 'Unnamed camera' : name;
}

/// Picker/list subtitle per source: Unifi reports the console's connection
/// state, manual cameras show their address, paired phones show host:port (the
/// stream URL carries the bearer token and must never be rendered).
String cameraSubtitle(ProtectCamera cam) => switch (cam.source) {
      CameraSource.unifi => switch (cam.state) {
          'CONNECTED' => 'Connected',
          'CONNECTING' => 'Connecting',
          'DISCONNECTED' => 'Offline',
          _ => cam.state,
        },
      CameraSource.manual => _publicAddress(cam.defaultStreamUrl),
      CameraSource.peer =>
        'Phone camera · ${peerAddressLabel(cam.defaultStreamUrl)}',
    };

final _secret = RegExp(r'pass|pwd|token|auth', caseSensitive: false);

/// The address without the login that cameras want in it: this line is on
/// screen for whoever looks over a shoulder, and in screenshots.
String _publicAddress(String? url) {
  const unknown = 'RTSP stream';
  final raw = url?.trim() ?? '';
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.host.isEmpty) return unknown;
  // A password with a "#" or "/" in it ends the address early, and what is
  // taken for the host is then part of the login.
  if (raw.contains('@') && uri.userInfo.isEmpty) return unknown;
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  final port = uri.hasPort ? ':${uri.port}' : '';
  final path = _secret.hasMatch(uri.path) ? '' : uri.path;
  return '${uri.scheme}://$host$port$path';
}

/// Why a camera cannot be listened to at all.
enum CameraTrouble {
  /// The console offers no stream for it.
  rtspOff,

  /// No stream either, and the console has lost the camera itself.
  offline,

  /// A camera added on this phone whose stored address is gone.
  addressLost,
}

/// Null for a camera that can be started. One that is offline but has a stream
/// counts as usable: the session keeps trying until it is back.
CameraTrouble? cameraTrouble(ProtectCamera cam) {
  if ((cam.defaultStreamUrl ?? '').isNotEmpty) return null;
  if (!cam.isUnifi) return CameraTrouble.addressLost;
  return cam.isConnected ? CameraTrouble.rtspOff : CameraTrouble.offline;
}

String cameraTroubleReason(CameraTrouble trouble) => switch (trouble) {
      CameraTrouble.rtspOff => 'RTSP is off for this camera',
      CameraTrouble.offline => 'Offline, so there is nothing to hear yet',
      CameraTrouble.addressLost =>
        'Its address is lost. Remove it and add it again.',
    };
