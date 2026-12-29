import 'dart:async';

import '../../../core/logging/app_logger.dart';

/// Tells someone who is not looking at the app that the phone was turned down
/// while it is listening: once, after a moment, as volume keys are also pressed
/// on the way to another volume. On screen the monitor says it itself.
class VolumeAlert {
  VolumeAlert({
    required this.isOnScreen,
    required this.onFire,
    required this.onOver,
    this.patience = const Duration(seconds: 20),
  });

  final bool Function() isOnScreen;
  final void Function(double volume) onFire;

  /// It can be heard again, or there is nothing to hear any more.
  final void Function() onOver;
  final Duration patience;

  Timer? _timer;
  double _volume = 0;
  bool _told = false, _fired = false;

  /// [low] is the volume while it is too low for rooms that should be heard.
  void update(double? low) {
    if (low == null) {
      _timer?.cancel();
      _timer = null;
      _told = false;
      if (_fired) {
        _fired = false;
        onOver();
      }
      return;
    }
    _volume = low;
    if (_told || _timer != null) return;
    _timer = Timer(patience, () {
      _timer = null;
      _told = true;
      try {
        if (isOnScreen()) return;
        _fired = true;
        onFire(_volume);
      } catch (e) {
        appLog('NOTIF', 'VolumeAlert crashed: $e');
      }
    });
  }
}
