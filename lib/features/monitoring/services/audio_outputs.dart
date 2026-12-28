// The device list of audio_session is marked experimental. It wraps Android's
// AudioDeviceCallback, and a failure here only costs the reaction to a
// disconnect.
// ignore_for_file: experimental_member_use
import 'dart:async';

import 'package:audio_session/audio_session.dart';

import '../../../core/logging/app_logger.dart';

/// Reports headphones, cars and speakers as they connect and disconnect.
abstract final class AudioOutputs {
  /// The call channel (SCO) is missing on purpose: a watch that only takes
  /// calls never plays the rooms.
  static const _external = {
    AudioDeviceType.bluetoothA2dp,
    AudioDeviceType.bluetoothLe,
    AudioDeviceType.hearingAid,
    AudioDeviceType.wiredHeadphones,
    AudioDeviceType.wiredHeadset,
    AudioDeviceType.usbAudio,
    AudioDeviceType.lineAnalog,
    AudioDeviceType.lineDigital,
    AudioDeviceType.auxLine,
    AudioDeviceType.dock,
    AudioDeviceType.carAudio,
  };

  static Set<String> _ids(Iterable<AudioDevice> devices) => {
        for (final d in devices)
          if (d.isOutput && _external.contains(d.type)) d.id,
      };

  /// Starts watching, and reports in [onPresent] what is connected already.
  /// Null when this device cannot tell.
  static Future<StreamSubscription<void>?> watch({
    required void Function(Set<String> ids) onPresent,
    required void Function(Set<String> ids) onConnected,
    required void Function(Set<String> ids) onDisconnected,
  }) async {
    try {
      final session = await AudioSession.instance;
      final changes = session.devicesChangedEventStream.listen((event) {
        try {
          final come = _ids(event.devicesAdded);
          final gone = _ids(event.devicesRemoved);
          if (come.isNotEmpty) onConnected(come);
          if (gone.isNotEmpty) onDisconnected(gone);
        } catch (e) {
          appLog('OUTPUT', 'Device change skipped: $e');
        }
      });
      onPresent(_ids(await session.getDevices(includeInputs: false)));
      return changes;
    } catch (e) {
      appLog('OUTPUT', 'Cannot follow audio devices (continuing): $e');
      return null;
    }
  }
}
