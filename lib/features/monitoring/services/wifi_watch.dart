import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/logging/app_logger.dart';

/// How well this phone hears its WiFi (`WifiSignal.kt`), for the log. Android
/// only. Never throws.
class WifiWatch {
  WifiWatch({
    this.channel = const MethodChannel('tech.voska.rtsp_mixer/wifi'),
    bool? isAndroid,
  }) : _isKnown = isAndroid ?? (!kIsWeb && Platform.isAndroid);

  final MethodChannel channel;
  final bool _isKnown;

  int? _signal, _frequency, _speed;
  bool _looking = false;

  /// `WiFi -67 dBm at 5180 MHz, 433 Mbit/s`
  String get words => _signal == null
      ? 'WiFi unknown'
      : 'WiFi $_signal dBm at $_frequency MHz, $_speed Mbit/s';

  /// Reads it, and writes down when the phone has moved to another channel,
  /// which is another access point as a rule, or hears much more or less.
  Future<void> look() async {
    if (!_isKnown || _looking) return;
    _looking = true;
    try {
      final raw = await channel.invokeMethod<Map<Object?, Object?>>('read');
      final signal = raw?['rssi'], frequency = raw?['frequency'];
      final before = _frequency, heard = _noted;
      _signal = signal is int ? signal : null;
      _frequency = frequency is int ? frequency : null;
      final speed = raw?['speed'];
      _speed = speed is int ? speed : null;
      final now = _signal;
      if (before != _frequency ||
          now != null && (heard == null || (now - heard).abs() >= 10)) {
        _noted = now;
        appLog('WIFI', words);
      }
    } catch (e) {
      if (_signal != null) appLog('WIFI', 'Not known any more: $e');
      _signal = null;
    } finally {
      _looking = false;
    }
  }

  /// What the log said last.
  int? _noted;
}
