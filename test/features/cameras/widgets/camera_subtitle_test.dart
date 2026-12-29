import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/cameras/helpers/camera_subtitle.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';

String _manual(String url) =>
    cameraSubtitle(ProtectCamera.manual(id: 'm', url: url));

void main() {
  group('cameraSubtitle', () {
    test('a console camera says how it is doing', () {
      String of(String state) =>
          cameraSubtitle(ProtectCamera(id: 'u', state: state));
      expect(of('CONNECTED'), 'Connected');
      expect(of('CONNECTING'), 'Connecting');
      expect(of('DISCONNECTED'), 'Offline');
    });

    test('an RTSP camera shows its address without the login', () {
      expect(_manual('rtsp://192.168.1.50:554/stream'),
          'rtsp://192.168.1.50:554/stream');
      expect(_manual('rtsp://admin:hunter2@192.168.1.50:554/h264'),
          'rtsp://192.168.1.50:554/h264');
      expect(_manual('rtsp://10.0.0.2/live?user=admin&password=hunter2'),
          'rtsp://10.0.0.2/live');
      expect(_manual('rtsp://10.0.0.2/user=a_password=hunter2_ch=1'),
          'rtsp://10.0.0.2');
      expect(_manual('rtsp://[fe80::1]:554/a'), 'rtsp://[fe80::1]:554/a');
    });

    test('an address that cannot be read shows nothing of itself', () {
      for (final url in [
        '',
        'not an address',
        'rtsp://admin:hunt#er2@10.0.0.2/a',
        'rtsp://admin:12#er2@10.0.0.2/a',
        'rtsp://admin:12/er2@10.0.0.2/a',
      ]) {
        expect(_manual(url), 'RTSP stream', reason: url);
      }
    });

    test('a paired phone never shows its token', () {
      final phone = ProtectCamera.peer(
        id: 'p',
        hostId: 'h',
        url: 'http://192.168.1.23:8765/roomtone/v1/audio?token=s3cret',
      );
      expect(cameraSubtitle(phone), contains('192.168.1.23'));
      expect(cameraSubtitle(phone), isNot(contains('s3cret')));
    });
  });

  group('cameraTrouble', () {
    ProtectCamera console(String state, [Map<String, String> urls = const {}]) =>
        ProtectCamera(id: 'u', state: state, rtspsStreamUrls: urls);

    test('no stream on a connected camera means RTSP is off', () {
      expect(cameraTrouble(console('CONNECTED')), CameraTrouble.rtspOff);
    });

    test('no stream on an offline camera says offline', () {
      expect(cameraTrouble(console('DISCONNECTED')), CameraTrouble.offline);
    });

    test('an offline camera with a stream can still be chosen', () {
      expect(cameraTrouble(console('DISCONNECTED', {'low': 'rtsps://c/a'})),
          isNull);
    });

    test('a local camera without an address', () {
      expect(cameraTrouble(ProtectCamera.manual(id: 'm', url: '')),
          CameraTrouble.addressLost);
      expect(cameraTrouble(ProtectCamera.manual(id: 'm', url: 'rtsp://c/a')),
          isNull);
    });
  });
}
