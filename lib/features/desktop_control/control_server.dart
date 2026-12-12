import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/logging/app_logger.dart';

/// `$XDG_RUNTIME_DIR/roomtone/control.sock`, or null without a runtime dir.
String? defaultControlSocketPath([Map<String, String>? env]) {
  final runtime = (env ?? Platform.environment)['XDG_RUNTIME_DIR'];
  if (runtime == null || runtime.isEmpty) return null;
  return '$runtime/roomtone/control.sock';
}

/// A Unix-socket server answering one line with one line.
///
/// The socket's folder is 0700, so only this user can connect. Requests are
/// newline-terminated and capped at [maxLineBytes]; a longer one gets an
/// error and the connection is closed. Everything is logged and swallowed:
/// this is a nice-to-have next to the audio and must never disturb it.
class ControlServer {
  ControlServer({
    required this.path,
    required this.handle,
    this.maxLineBytes = 4096,
  });

  final String path;
  final String Function(String line) handle;
  final int maxLineBytes;

  ServerSocket? _server;
  final _clients = <Socket>{};

  bool get isRunning => _server != null;

  InternetAddress get _address =>
      InternetAddress(path, type: InternetAddressType.unix);

  /// Start listening. Returns false (and leaves things alone) when another
  /// Roomtone already answers on [path], or when anything fails.
  Future<bool> start() async {
    if (_server != null) return true;
    try {
      final dir = Directory(File(path).parent.path);
      await dir.create(recursive: true);
      final chmod = await Process.run('chmod', ['700', dir.path]);
      if (chmod.exitCode != 0) {
        appLog('CONTROL', 'could not make ${dir.path} private, not starting');
        return false;
      }
      if (FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        if (await _someoneListening()) {
          appLog('CONTROL', 'another Roomtone owns $path, not starting');
          return false;
        }
        await File(path).delete();
      }
      final server = await ServerSocket.bind(_address, 0);
      _server = server;
      server.listen(
        _serve,
        onError: (Object e) {
          appLog('CONTROL', 'server error (continuing): $e');
        },
      );
      appLog('CONTROL', 'listening on $path');
      return true;
    } catch (e) {
      appLog('CONTROL', 'could not start (continuing without it): $e');
      return false;
    }
  }

  Future<bool> _someoneListening() async {
    try {
      final s = await Socket.connect(
        _address,
        0,
      ).timeout(const Duration(milliseconds: 500));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _serve(Socket client) {
    _clients.add(client);
    final buffer = BytesBuilder(copy: false);
    late final StreamSubscription<List<int>> sub;

    void reply(String line) {
      try {
        client.write('$line\n');
      } catch (_) {}
    }

    sub = client.listen(
      (chunk) {
        try {
          var start = 0;
          for (var i = 0; i < chunk.length; i++) {
            if (chunk[i] != 0x0A) continue;
            buffer.add(chunk.sublist(start, i));
            start = i + 1;
            final bytes = buffer.takeBytes();
            if (bytes.isEmpty) continue;
            reply(handle(utf8.decode(bytes, allowMalformed: true).trim()));
          }
          buffer.add(chunk.sublist(start));
          if (buffer.length > maxLineBytes) {
            reply('{"ok":false,"error":"request too long"}');
            buffer.clear();
            sub.cancel();
            client.close().catchError((_) {});
            _clients.remove(client);
          }
        } catch (e) {
          appLog('CONTROL', 'request failed (continuing): $e');
        }
      },
      onError: (_) {
        _clients.remove(client);
        client.destroy();
      },
      onDone: () {
        _clients.remove(client);
        client.close().catchError((_) {});
      },
      cancelOnError: true,
    );
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    try {
      for (final c in _clients.toList()) {
        c.destroy();
      }
      _clients.clear();
      await server?.close();
      if (server != null &&
          FileSystemEntity.typeSync(path, followLinks: false) !=
              FileSystemEntityType.notFound) {
        await File(path).delete();
      }
    } catch (e) {
      appLog('CONTROL', 'stop failed (continuing): $e');
    }
  }
}
