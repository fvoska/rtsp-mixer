import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// What a new connection finds while the old one stands still.
enum FreshLook {
  /// Sound, now: the old connection is stuck.
  sound,

  /// It answers and has no sound either: the camera or the console.
  nothing,

  /// No answer: the network between this device and the console.
  unreachable,

  /// It answers; whether there is sound this cannot tell, as with a password.
  answers,
}

/// Asks for the sound at [url] on a connection of its own and hangs up. Never
/// throws. As small as RTSP gets: it is over before a player has started.
Future<FreshLook> lookAfresh(
  String url, {
  Duration connect = const Duration(seconds: 1),
  Duration listen = const Duration(milliseconds: 1200),
}) async {
  final Uri uri;
  final Socket socket;
  try {
    uri = Uri.parse(url);
    final port = uri.hasPort
        ? uri.port
        : switch (uri.scheme) {
            'rtsps' => 322,
            'rtsp' => 554,
            'https' => 443,
            _ => 80,
          };
    socket = await Socket.connect(uri.host, port, timeout: connect);
  } catch (_) {
    return FreshLook.unreachable;
  }
  final talk = _Talk(socket);
  try {
    if (uri.scheme != 'rtsp' || uri.userInfo.isNotEmpty) {
      return FreshLook.answers;
    }
    return await _ask(talk, uri).timeout(listen);
  } on TimeoutException {
    // Not even the first question was answered in full, or no sound came.
    return FreshLook.nothing;
  } catch (_) {
    return FreshLook.answers;
  } finally {
    talk.close();
  }
}

Future<FreshLook> _ask(_Talk talk, Uri uri) async {
  final described = await talk.ask('DESCRIBE $uri', 'Accept: application/sdp');
  if (described.status != 200) return FreshLook.answers;
  final track = audioTrack(
      described.body, described.headers['content-base'] ?? '$uri');
  if (track == null) return FreshLook.answers;
  final set = await talk.ask('SETUP $track',
      'Transport: RTP/AVP/TCP;unicast;interleaved=0-1');
  final session = set.headers['session']?.split(';').first;
  if (set.status != 200 || session == null) return FreshLook.answers;
  final playing = await talk.ask('PLAY $uri', 'Session: $session\r\nRange: npt=0.000-');
  if (playing.status != 200) return FreshLook.answers;
  // A console may begin with what it had left over. Only sound that goes on is
  // the room.
  final first = Stopwatch();
  while (true) {
    await talk.packet();
    if (!first.isRunning) first.start();
    if (first.elapsedMilliseconds >= 200) return FreshLook.sound;
  }
}

/// Where the sound of [sdp] is asked for, or null when it has none.
String? audioTrack(String sdp, String base) {
  var inAudio = false;
  for (final line in const LineSplitter().convert(sdp)) {
    if (line.startsWith('m=')) inAudio = line.startsWith('m=audio');
    if (!inAudio || !line.startsWith('a=control:')) continue;
    final control = line.substring('a=control:'.length).trim();
    if (control.contains('://')) return control;
    return '${base.endsWith('/') ? base : '$base/'}$control';
  }
  return null;
}

typedef _Reply = ({int status, Map<String, String> headers, String body});

/// Questions and answers with the packets of sound in between.
class _Talk {
  _Talk(this._socket) {
    _heard = _socket.listen(
      (part) {
        _bytes = Uint8List.fromList([..._bytes, ...part]);
        _wake();
      },
      onError: (Object _) => _end(),
      onDone: _end,
      cancelOnError: true,
    );
    // Errors of a write come here; the reading side sees that it is over.
    unawaited(_socket.done.catchError((Object _) {}));
  }

  final Socket _socket;
  late final StreamSubscription<Uint8List> _heard;
  Uint8List _bytes = Uint8List(0);
  Completer<void>? _more;
  bool _over = false;
  int _number = 0;

  static const _most = 256 * 1024;

  void _wake() {
    final more = _more;
    _more = null;
    more?.complete();
  }

  void _end() {
    _over = true;
    _wake();
  }

  Future<void> _wait() {
    if (_over || _bytes.length > _most) throw const SocketException('over');
    return (_more ??= Completer<void>()).future;
  }

  void _drop(int count) => _bytes = Uint8List.sublistView(_bytes, count);

  Future<_Reply> ask(String what, String header) async {
    _socket.write('$what RTSP/1.0\r\nCSeq: ${++_number}\r\n'
        'User-Agent: Roomtone\r\n$header\r\n\r\n');
    while (true) {
      if (_bytes.isNotEmpty && _bytes[0] == 0x24) {
        await packet();
        continue;
      }
      final text = latin1.decode(_bytes);
      final end = text.indexOf('\r\n\r\n');
      if (end >= 0) {
        final lines = text.substring(0, end).split('\r\n');
        final headers = {
          for (final l in lines.skip(1))
            if (l.contains(':'))
              l.substring(0, l.indexOf(':')).trim().toLowerCase():
                  l.substring(l.indexOf(':') + 1).trim(),
        };
        final length = int.tryParse(headers['content-length'] ?? '0') ?? 0;
        if (_bytes.length >= end + 4 + length) {
          final body = text.substring(end + 4, end + 4 + length);
          _drop(end + 4 + length);
          return (
            status: int.tryParse(lines.first.split(' ').elementAtOrNull(1) ?? '') ?? 0,
            headers: headers,
            body: body,
          );
        }
      }
      await _wait();
    }
  }

  /// The next packet of sound; what is said about it (channel 1) is skipped.
  Future<void> packet() async {
    while (true) {
      if (_bytes.length >= 4 && _bytes[0] == 0x24) {
        final length = 4 + (_bytes[2] << 8 | _bytes[3]);
        if (_bytes.length >= length) {
          final sound = _bytes[1] == 0;
          _drop(length);
          if (sound) return;
          continue;
        }
      }
      await _wait();
    }
  }

  void close() {
    _heard.cancel();
    _socket.destroy();
  }
}
