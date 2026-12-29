import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/core/logging/without_secrets.dart';

import '../../support/logging.dart';

void main() {
  installAppLoggerTestIsolation();

  test('nothing that lets someone listen in stays', () {
    for (final (raw, clean) in [
      ('opening rtsp://me:pa55@10.0.0.7:554/s now',
        'opening rtsp://***@10.0.0.7:554/s now'),
      (r'rtsp://me:p@ss/w0rd@10.0.0.7/s', 'rtsp://***@10.0.0.7/s'),
      ('rtsps://192.168.1.1:7441/AbCdEf0123456789?enableSrtp',
        'rtsps://192.168.1.1:7441/AbC***?enableSrtp'),
      ('Failed to open rtsp://192.168.1.1:7447/AbCdEf0123456789.',
        'Failed to open rtsp://192.168.1.1:7447/AbC***.'),
      ('http://192.168.1.20:47831/roomtone/v1/audio.wav?token=s3cr3t',
        'http://192.168.1.20:47831/roomtone/v1/audio.wav?token=***'),
      ('rtsp://10.0.0.7/x?user=admin&password=hunter2&ch=1',
        'rtsp://10.0.0.7/x?user=admin&password=***&ch=1'),
      ('/user=admin_password=hunter2_channel=1',
        '/user=admin_password=***_channel=1'),
    ]) {
      expect(withoutSecrets(raw), clean);
      expect(withoutSecrets(clean), clean, reason: 'and once more');
    }
  });

  test('what helps to find a fault stays', () {
    for (final line in [
      'Neo: fire -> resync (cache=13.57s > 10.20s)',
      'rtsp://10.0.0.7:554/Streaming/Channels/101',
      'rtsp://10.0.0.7:554/h264Preview_01_main',
      'GET https://192.168.1.1/proxy/protect/integration/v1/cameras',
      'attempt 0 (cause=drift)', 'me@home', //
    ]) {
      expect(withoutSecrets(line), line);
    }
  });

  test('every line is cleaned before anyone sees it', () {
    final seen = <String>[];
    AppLogger.instance.sink = (_, _, message) => seen.add(message);
    appLog('AUDIO', 'opening rtsp://me:pa55@10.0.0.7/s');
    expect(AppLogger.instance.exportText, isNot(contains('pa55')));
    expect(seen.single, isNot(contains('pa55')));
    // One that fails must not stop the others.
    AppLogger.instance.sink = (_, _, _) => throw StateError('full');
    appLog('AUDIO', 'still here');
    expect(AppLogger.instance.lines.last, contains('still here'));
  });

  test('hides the tokens of the Google backup', () {
    const text = 'got ya29.a0AfB_byC-1234567890 and 1//0gAbCdEfGhIjKl-MnOp';
    expect(withoutSecrets(text), 'got *** and ***');
  });
}
