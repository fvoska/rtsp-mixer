import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/logging/app_logger.dart';

/// Turns a phone sideways and hides its bars while the picture is open.
class PhoneTakeover {
  bool _taken = false, _turned = false;

  void take(Size window) {
    if (_taken || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    _taken = true;
    _ask(() =>
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    if (window.shortestSide < 600) {
      _turned = true;
      _ask(() => SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]));
    }
  }

  /// Safe to call at any time and more than once.
  void giveBack() {
    if (!_taken) return;
    _taken = false;
    _ask(() => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    if (_turned) {
      _turned = false;
      // An empty list is "whatever the phone allows", as before.
      _ask(() => SystemChrome.setPreferredOrientations(const []));
    }
  }

  static Future<void> _ask(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      appLog('UI', 'Could not change the screen for the picture: $e');
    }
  }
}
