import 'dart:async';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/logging/app_logger.dart';

/// The picture of one camera: a player of its own, without sound.
///
/// Apart from the sound on purpose. In one stream the two share a connection,
/// and there the sound waits behind every late piece of picture, which is a
/// hundred times as much data. Apart, a weak WiFi costs the picture first, and
/// switching it on or off never touches what is heard.
///
/// Nothing here may throw or matter to the sound.
class PictureStream {
  PictureStream({
    required Player player,
    required this.cameraName,
    required this.url,
    required this.tune,
    required this.onLate,
    required this.onStill,
  })  : _player = player,
        controller = VideoController(player);

  final Player _player;
  final String cameraName;

  /// Applies the connection settings of the app; with `pictureOnly` nothing
  /// but the picture is asked for.
  final Future<void> Function(NativePlayer, {required bool pictureOnly}) tune;
  final VideoController controller;

  /// It had fallen behind, or no longer moves: more than the network can take,
  /// maybe.
  final void Function() onLate, onStill;

  NativePlayer get native => _player.platform as NativePlayer;

  /// This far behind it is more use to see what is going on now.
  static const _mostBehind = 1.5;

  /// Without a new frame for this long it is opened again.
  static const _patience = Duration(seconds: 12);

  /// A console sends the last seconds at once to begin with, so being behind
  /// says nothing about the network yet.
  static const _settling = Duration(seconds: 8);

  /// Where it comes from; follows the sound and the quality, see [look].
  String url;
  bool _pictureOnly = true, _hasMoved = false;
  bool _opening = false, _looking = false, _disposed = false;
  double _position = -1;
  DateTime _movedAt = DateTime.now(), _openedAt = DateTime.now();

  Future<void> open() async {
    if (_opening || _disposed) return;
    _opening = true;
    _movedAt = _openedAt = DateTime.now();
    _position = -1;
    try {
      await tune(native, pictureOnly: _pictureOnly);
      await native.setProperty('aid', 'no');
      await native.setProperty('vid', 'auto');
      if (_disposed) return;
      await _player.open(Media(url)).timeout(_patience);
    } catch (e) {
      appLog('PICTURE', '$cameraName: not opened: $e');
    } finally {
      _opening = false;
    }
  }

  /// Once a second: stays at the live edge and comes back after an outage.
  /// [source] says where the picture should come from now.
  Future<void> look(String? Function() source) async {
    if (_opening || _looking || _disposed) return;
    _looking = true;
    try {
      final from = source();
      if (from != null && from != url) {
        url = from;
        await open();
        return;
      }
      final now = DateTime.now();
      final at = double.tryParse(await native.getProperty('time-pos')) ?? -1;
      if (at != _position && at >= 0) {
        // The first reading may be from before it was opened again.
        if (_position >= 0) _hasMoved = true;
        _position = at;
        _movedAt = now;
      }
      final behind = double.tryParse(
              await native.getProperty('demuxer-cache-duration')) ??
          0;
      if (behind > _mostBehind) {
        await native.command(['drop-buffers']);
        if (now.difference(_openedAt) > _settling) onLate();
      } else if (now.difference(_movedAt) > _patience) {
        appLog('PICTURE', '$cameraName: stands still, opening it again');
        // Some cameras may not like to be asked for the picture alone.
        if (!_hasMoved) _pictureOnly = !_pictureOnly;
        onStill();
        url = source() ?? url;
        await open();
      }
    } catch (e) {
      appLog('PICTURE', '$cameraName: $e');
    } finally {
      _looking = false;
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      // The screen may still show it for a frame.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _player.dispose();
    } catch (e) {
      appLog('PICTURE', '$cameraName: dispose threw: $e');
    }
  }
}
