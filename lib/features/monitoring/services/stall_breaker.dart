import 'dart:async';

import '../../../core/logging/app_logger.dart';
import 'fresh_sound.dart';

/// Ends a stall as soon as the network is back.
///
/// TCP waits twice as long after every packet that is lost again: 0.2 s, 0.4,
/// 0.8 … 6.4. A gap of two seconds in the network becomes six in the sound, and
/// one of eight becomes fourteen. So while nothing arrives this asks for the
/// sound on a new connection, and says when it is there: then the old one is
/// stuck, and changing over takes less than a second.
///
/// When a new connection has no sound either, the fault is at the camera or the
/// console, and changing over would only add a gap: the old one is left alone.
class StallBreaker {
  StallBreaker({required this.onBack, this.probe = lookAfresh});

  /// There is sound to be had, and nothing has come for [quiet].
  final void Function(String cameraId, Duration quiet) onBack;
  final Future<FreshLook> Function(String url) probe;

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
    var look = FreshLook.unreachable;
    try {
      look = await probe(url);
    } catch (_) {}
    stall.asking = false;
    // Over, or another one by now.
    if (!identical(_stalls[cameraId], stall)) return;
    final where = Uri.tryParse(url)?.authority.split('@').last ?? '?';
    final found = switch (look) {
      FreshLook.sound => 'a new connection to $where has sound: the old one '
          'is stuck, so packets were lost on the way to this device',
      FreshLook.unreachable => '$where cannot be reached from this device',
      FreshLook.nothing => 'a new connection to $where has no sound either: '
          'the fault is at the camera or the console',
      FreshLook.answers => '$where answers; where the fault is cannot be told',
    };
    if (stall.found != look) appLog('STALL', '$name: nothing arrives, $found');
    stall.found = look;
    if (look == FreshLook.unreachable) stall.wayLost = true;
    // Where the sound itself cannot be asked for, a way that was gone and is
    // back has to do.
    if (look != FreshLook.sound &&
        !(look == FreshLook.answers && stall.wayLost)) {
      return;
    }
    stall.done = true;
    final quiet =
        stall.asked!.difference(stall.since) + DateTime.now().difference(started);
    appLog('STALL', '$name: changing over after ${_seconds(quiet)}');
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
  FreshLook? found;
  bool asking = false, wayLost = false, done = false;
}
