import '../../peer/helpers/peer_urls.dart';
import '../models/protect_camera.dart';

/// Picker/list subtitle per source: Unifi reports the console's connection
/// state, manual cameras show their URL, paired phones show host:port (the
/// stream URL carries the bearer token and must never be rendered).
String cameraSubtitle(ProtectCamera cam) => switch (cam.source) {
      CameraSource.unifi => cam.state,
      CameraSource.manual => cam.defaultStreamUrl ?? 'RTSP stream',
      CameraSource.peer =>
        'Phone camera · ${peerAddressLabel(cam.defaultStreamUrl)}',
    };
