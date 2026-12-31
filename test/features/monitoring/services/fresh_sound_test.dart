import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/services/fresh_sound.dart';

const _sdp = 'v=0\r\nm=video 0 RTP/AVP 96\r\na=control:trackID=0\r\n'
    'm=audio 0 RTP/AVP 97\r\na=rtpmap:97 mpeg4-generic/16000\r\n'
    'a=control:trackID=1\r\n';

/// A camera of a few lines. [sound] says for how long it sends.
class _Camera {
  _Camera({this.sdp = _sdp, this.status = 200, this.sound = Duration.zero, this.answers = true});
  final String sdp;
  final int status;
  final Duration sound;
  final bool answers;
  final asked = <String>[];
  late ServerSocket _server;
  final _open = <Socket>[];

  Future<String> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((s) {
      _open.add(s);
      s.done.catchError((Object _) {});
      s.listen((d) => _on(s, latin1.decode(d)), onError: (Object _) {});
    });
    return 'rtsp://127.0.0.1:${_server.port}/neo';
  }

  void _on(Socket s, String request) {
    if (!answers) return;
    final [what, url, ...] = request.split(' ');
    asked.add('$what ${Uri.parse(url).path}');
    final n = RegExp(r'CSeq: (\d+)').firstMatch(request)![1];
    final body = what == 'DESCRIBE' ? sdp : '';
    s.write('RTSP/1.0 $status OK\r\nCSeq: $n\r\nSession: abc;timeout=60\r\n'
        'Content-Length: ${body.length}\r\n\r\n$body');
    if (what != 'PLAY') return;
    final began = Stopwatch()..start();
    Timer.periodic(const Duration(milliseconds: 40), (t) {
      if (began.elapsed >= sound) return t.cancel();
      try {
        // A report first, then sound, cut in the middle.
        s
          ..add([0x24, 1, 0, 2, 9, 9, 0x24, 0, 0, 3, 1])
          ..add([2, 3]);
      } catch (_) {
        t.cancel();
      }
    });
  }

  Future<void> stop() async {
    for (final s in _open) {
      s.destroy();
    }
    await _server.close();
  }
}

void main() {
  Future<FreshLook> look(_Camera camera, {String user = ''}) async {
    final url = await camera.start();
    final found = await lookAfresh(url.replaceFirst('//', '//$user'),
        listen: const Duration(milliseconds: 600));
    await camera.stop();
    return found;
  }

  test('sound that goes on is sound', () async {
    final camera = _Camera(sound: const Duration(seconds: 2));
    expect(await look(camera), FreshLook.sound);
    expect(camera.asked,
        ['DESCRIBE /neo', 'SETUP /neo/trackID=1', 'PLAY /neo'],
        reason: 'only the sound is asked for');
  });

  test('what was left over is not', () async {
    expect(await look(_Camera(sound: const Duration(milliseconds: 100))),
        FreshLook.nothing);
    expect(await look(_Camera()), FreshLook.nothing);
    expect(await look(_Camera(answers: false)), FreshLook.nothing);
  });

  test('says so when it cannot tell', () async {
    expect(await look(_Camera(status: 401)), FreshLook.answers);
    expect(await look(_Camera(sdp: 'v=0\r\n')), FreshLook.answers);
    final asked = _Camera();
    expect(await look(asked, user: 'me:pw@'), FreshLook.answers);
    expect(asked.asked, isEmpty, reason: 'no password on a side road');
  });

  test('nobody there', () async {
    expect(await lookAfresh('rtsp://127.0.0.1:1/x'), FreshLook.unreachable);
    expect(await lookAfresh('not a url at all'), FreshLook.unreachable);
  });

  test('finds the track of the sound', () {
    expect(audioTrack(_sdp, 'rtsp://a/b'), 'rtsp://a/b/trackID=1');
    expect(audioTrack(_sdp, 'rtsp://a/b/'), 'rtsp://a/b/trackID=1');
    expect(audioTrack('m=audio 0\na=control:rtsp://a/c', 'x'), 'rtsp://a/c');
    expect(audioTrack('m=video 0\na=control:1', 'x'), isNull);
  });
}
