import 'dart:async';

import '../../../core/logging/app_logger.dart';
import '../models/output_loss.dart';

/// Tells a "pause" or "stop" someone meant from the one a car or a pair of
/// headphones sends as it switches off.
///
/// Both arrive as the same media key. What gives the second kind away is that
/// the device disappears within a few seconds, before or after the key. So a
/// pause is carried out but remembered for [grace], and a stop first only
/// mutes; if the device then goes away, the person's [OutputLoss] decides
/// instead. A lost device never ends monitoring.
///
/// Many cars also press "play" as they connect. Android reports play and pause
/// as one and the same key, so while the rooms sound it would mute them: a
/// press within [grace] of a device arriving, before or after, is not obeyed.
class OutputGuard {
  OutputGuard({
    required this._policy,
    required this._mute,
    required this._unmute,
    required this._stop,
    required this._isQuiet,
    this.grace = const Duration(seconds: 10),
  });

  final OutputLoss Function() _policy;

  /// Mutes every sounding room and returns the ones it muted.
  final Set<String> Function() _mute;
  final void Function(Set<String> rooms) _unmute;
  final Future<void> Function() _stop;

  /// No room sounds.
  final bool Function() _isQuiet;
  final Duration grace;

  final Set<String> _outputs = {};

  /// Runs while a device was lost a moment ago.
  Timer? _justLost;

  /// Runs while a device arrived a moment ago.
  Timer? _justCame;

  /// Rooms the last key muted, while it may still turn out to be a goodbye.
  Set<String> _mutedByKey = {};
  Timer? _keyIsFresh;
  bool _stopPending = false;

  /// A device was lost a moment ago; keys that still arrive are its goodbye.
  bool get hasJustLost => _justLost != null;

  /// Devices that were connected all along.
  void present(Set<String> outputs) => _outputs.addAll(outputs);

  void connected(Set<String> outputs) {
    if (outputs.every(_outputs.contains)) return;
    _outputs.addAll(outputs);
    _justCame?.cancel();
    _justCame = Timer(grace, () => _justCame = null);
    if (_mutedByKey.isEmpty || _stopPending) return;
    appLog('OUTPUT', 'The key came from a device that just connected');
    final muted = _mutedByKey;
    _forgetKey();
    _try(() => _unmute(muted));
  }

  /// Devices that left while nothing was playing.
  void forgetOutputs(Set<String> outputs) => _outputs.removeAll(outputs);

  void disconnected(Set<String> outputs) {
    if (!outputs.any(_outputs.contains)) return;
    _outputs.removeAll(outputs);
    final mutedByKey = _mutedByKey;
    _forgetKey();
    _justLost?.cancel();
    _justLost = Timer(grace, () => _justLost = null);
    // With other headphones still connected the sound moves there, and
    // nothing gets loud.
    final keep =
        _policy() == OutputLoss.keepPlaying || _outputs.isNotEmpty;
    appLog('OUTPUT', 'Audio device lost, ${keep ? 'keep playing' : 'go quiet'}');
    if (keep) {
      if (mutedByKey.isNotEmpty) _try(() => _unmute(mutedByKey));
    } else {
      _try(_mute);
    }
  }

  /// A pause key from a device.
  void remotePause() {
    if (_justLost != null) return _goodbye('pause');
    if (_justCame != null) {
      appLog('OUTPUT', 'Ignoring a key from a device that just connected');
      return;
    }
    _muteForKey();
  }

  /// A stop key from a device.
  void remoteStop() {
    if (_justLost != null) return _goodbye('stop');
    if (_outputs.isEmpty) {
      _stopNow();
      return;
    }
    appLog('OUTPUT', 'Stop from a device: quiet now, stopping in $grace');
    _muteForKey();
    _stopPending = true;
  }

  /// The person did something themselves: an earlier key is settled.
  void personActed() => _forgetKey();

  /// The session ended. Connected devices stay known.
  void reset() {
    _forgetKey();
    _justLost?.cancel();
    _justLost = null;
    _justCame?.cancel();
    _justCame = null;
  }

  void _goodbye(String key) {
    appLog('OUTPUT', 'Ignoring $key from a device that just left');
    if (_policy() == OutputLoss.goQuiet && _outputs.isEmpty) _try(_mute);
  }

  void _muteForKey() {
    var muted = <String>{};
    _try(() => muted = _mute());
    // A pause and then a stop: both belong to the same goodbye.
    final all = {..._mutedByKey, ...muted};
    _forgetKey();
    _mutedByKey = all;
    _keyIsFresh = Timer(grace, () {
      final stop = _stopPending;
      _forgetKey();
      if (!stop) return;
      // Someone turned a room on again in the meantime.
      if (_isQuiet()) {
        _stopNow();
      } else {
        appLog('OUTPUT', 'Not stopping: a room was turned on again');
      }
    });
  }

  void _forgetKey() {
    _keyIsFresh?.cancel();
    _keyIsFresh = null;
    _mutedByKey = {};
    _stopPending = false;
  }

  Future<void> _stopNow() async {
    try {
      await _stop();
    } catch (e) {
      appLog('OUTPUT', 'Stop failed: $e');
    }
  }

  void _try(void Function() act) {
    try {
      act();
    } catch (e) {
      appLog('OUTPUT', 'Could not change the sound (continuing): $e');
    }
  }
}
