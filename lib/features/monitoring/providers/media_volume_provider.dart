import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';

/// Below this share of its volume the phone is as good as silent across a
/// bedroom.
const kLowMediaVolume = 0.2;

/// The media volume of the phone (`MediaVolume.kt`). Android only; elsewhere
/// nothing is known and nothing is said. Never throws.
class MediaVolume {
  const MediaVolume({
    this.channel = const MethodChannel('tech.voska.rtsp_mixer/volume'),
    this.events = const EventChannel('tech.voska.rtsp_mixer/volume/changes'),
    this.isAndroid,
  });

  final MethodChannel channel;
  final EventChannel events;

  /// Null: as it is.
  final bool? isAndroid;

  bool get _isKnown => isAndroid ?? (!kIsWeb && Platform.isAndroid);

  static double? _share(Object? raw) =>
      raw is num && raw.isFinite ? raw.toDouble().clamp(0.0, 1.0) : null;

  Stream<double?> get changes => !_isKnown
      ? const Stream.empty()
      : events.receiveBroadcastStream().map(_share).handleError((Object e) {
          appLog('OUTPUT', 'Cannot follow the volume (continuing): $e');
        });

  Future<double?> read() async {
    if (!_isKnown) return null;
    try {
      return _share(await channel.invokeMethod<Object?>('read'));
    } catch (e) {
      appLog('OUTPUT', 'Cannot read the volume (continuing): $e');
      return null;
    }
  }

  /// Shows the slider of the phone.
  Future<void> show() async {
    if (!_isKnown) return;
    try {
      await channel.invokeMethod<void>('show');
    } catch (e) {
      appLog('OUTPUT', 'Cannot show the volume: $e');
    }
  }
}

final mediaVolumeSourceProvider =
    Provider<MediaVolume>((ref) => const MediaVolume());

/// How far up the phone is, 0 to 1; null when that is not known.
class MediaVolumeNotifier extends Notifier<double?> {
  @override
  double? build() {
    final changes = ref
        .watch(mediaVolumeSourceProvider)
        .changes
        .listen((share) => state = share);
    ref.onDispose(changes.cancel);
    return null;
  }

  /// In case a change was not reported.
  Future<void> refresh() async {
    final share = await ref.read(mediaVolumeSourceProvider).read();
    if (ref.mounted && share != null) state = share;
  }
}

final mediaVolumeProvider =
    NotifierProvider<MediaVolumeNotifier, double?>(MediaVolumeNotifier.new);

/// The media volume while it is too low to hear the rooms, otherwise null.
/// Null as well for people who do not want to be told.
final lowVolumeProvider = Provider<double?>((ref) {
  if (!ref.watch(settingsProvider.select((s) => s.warnLowVolume))) return null;
  final share = ref.watch(mediaVolumeProvider);
  return share != null && share < kLowMediaVolume ? share : null;
});
