import 'dart:async';
import 'dart:io';

import '../../../core/logging/app_logger.dart';

/// Whether a connection to where [url] points can be opened right now.
Future<bool> canReach(String url) async {
  try {
    final uri = Uri.parse(url);
    final port = uri.hasPort
        ? uri.port
        : switch (uri.scheme) {
            'rtsps' => 322,
            'rtsp' => 554,
            'https' => 443,
            _ => 80,
          };
    final socket = await Socket.connect(uri.host, port,
        timeout: const Duration(seconds: 1));
    socket.destroy();
    return true;
  } catch (_) {
    return false;
  }
}

/// Ends a stall as soon as the network is back.
///
/// TCP waits twice as long after every packet that is lost again: 0.2 s, 0.4,
/// 0.8 … 6.4. After an outage it may keep quiet for as long once more, although
/// the way is free. So while nothing arrives this tries that way itself, and
/// says when it is open again: a new connection has sound within a second.
///
/// While the way was never gone, the fault is beyond it, at the camera or the
/// console, and a new connection would only add a gap: it is left alone.
class StallBreaker {
  StallBreaker({required this.onBack, this.probe = canReach});

  /// The way is open again, and nothing has come for [quiet].
  final void Function(String cameraId, Duration quiet) onBack;
  final Future<bool> Function(String url) probe;

  /// Shorter stalls end by themselves about as fast.
  static const patience = Duration(milliseconds: 2500);
  static const _every = Duration(seconds: 1);

  final Map<String, _Stall> _stalls = {};

  /// One observation: whether the stream of [cameraId] stands still, with
  /// nothing left to play.
  void watch(String cameraId, String name, String? url,
      {required bool still, required DateTime now}) {
    if (!still || url == null) {
      final over = _stalls.remove(cameraId);
      if (over != null && now.difference(over.since) >= patience) {
        appLog('STALL',
            '$name: sound again after ${_seconds(now.difference(over.since))}');
      }
      return;
    }
    final stall = _stalls.putIfAbsent(cameraId, () => _Stall(now));
    if (stall.done || stall.asking || now.difference(stall.since) < patience) {
      return;
    }
    final asked = stall.asked;
    if (asked != null && now.difference(asked) < _every) return;
    stall
      ..asked = now
      ..asking = true;
    unawaited(_ask(cameraId, name, url, stall));
  }

  Future<void> _ask(
      String cameraId, String name, String url, _Stall stall) async {
    final started = DateTime.now();
    var open = false;
    try {
      open = await probe(url);
    } catch (_) {}
    stall.asking = false;
    // Over, or another one by now.
    if (!identical(_stalls[cameraId], stall)) return;
    final where = Uri.tryParse(url)?.authority.split('@').last ?? '?';
    if (!open) {
      if (!stall.wayLost) {
        appLog('STALL', '$name: nothing arrives, and $where cannot be reached');
      }
      stall.wayLost = true;
      return;
    }
    if (!stall.wayLost) {
      if (!stall.said) {
        appLog('STALL', '$name: nothing arrives, but $where answers: '
            'the fault is at the camera or the console');
      }
      stall.said = true;
      return;
    }
    stall.done = true;
    final quiet =
        stall.asked!.difference(stall.since) + DateTime.now().difference(started);
    appLog('STALL', '$name: $where is back after ${_seconds(quiet)}');
    try {
      onBack(cameraId, quiet);
    } catch (e) {
      appLog('STALL', '$name: onBack threw: $e');
    }
  }

  void reset(String cameraId) => _stalls.remove(cameraId);
  void resetAll() => _stalls.clear();

  static String _seconds(Duration d) =>
      '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
}

class _Stall {
  _Stall(this.since);
  final DateTime since;
  DateTime? asked;
  bool asking = false, wayLost = false, said = false, done = false;
}
