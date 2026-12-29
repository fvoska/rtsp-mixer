import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../logging/app_logger.dart';
import 'app_look.dart';

/// Tells the Android side which look the launcher icon and the splash should
/// wear. A no-op on every other platform.
///
/// The native side (`LookSwitch.kt`) changes the splash at once, and the icon
/// the next time the app goes to the background and is not busy.
class LookLauncher {
  LookLauncher({MethodChannel? channel, bool? isAndroid})
      : _channel =
            channel ?? const MethodChannel('tech.voska.rtsp_mixer/look'),
        _enabled = isAndroid ?? (!kIsWeb && Platform.isAndroid);

  final MethodChannel _channel;
  final bool _enabled;

  /// What the native side was last told, null when it needs telling.
  (AppLook, bool, bool)? _sent;

  /// [match] is the setting "App icon and splash match"; without it both go
  /// back to Playful. [busy] is true while listening or in microphone mode: a
  /// change of icon can close the app's task, so it waits.
  ///
  /// Never throws. Cheap to call often: it sends only what changed, and what
  /// failed to arrive is sent again on the next call.
  Future<void> update({
    required AppLook look,
    required bool match,
    required bool busy,
  }) async {
    final wish = (look, match, busy);
    if (!_enabled || _sent == wish) return;
    _sent = wish;
    try {
      await _channel.invokeMethod<void>('update', {
        'look': appLookToName(look),
        'match': match,
        'busy': busy,
      });
    } catch (e) {
      if (_sent == wish) _sent = null;
      appLog('LOOK', 'Could not update the launcher icon: $e');
    }
  }
}
