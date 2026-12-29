@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/pcm_level.dart';
import 'package:rtsp_mixer/features/monitoring/services/pcm_level_tap.dart';

import '../../../support/libmpv.dart';

/// A minute of a loud tone.
void _writeTone(File file) {
  const rate = 16000, seconds = 60;
  final data = ByteData(44 + rate * seconds * 2);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, data.lengthInBytes - 8, Endian.little);
  text(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, rate * seconds * 2, Endian.little);
  for (var i = 0; i < rate * seconds; i++) {
    data.setInt16(44 + i * 2,
        (16000 * math.sin(2 * math.pi * 440 * i / rate)).round(), Endian.little);
  }
  file.writeAsBytesSync(data.buffer.asUint8List());
}

void main() {
  final libmpv = findLibmpv();

  group('with mpv', skip: libmpv == null ? kNoLibmpv : null, () {
    late Directory dir;

    setUpAll(() => MediaKit.ensureInitialized(libmpv: libmpv));
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('pcm_level_tap_test');
      _writeTone(File('${dir.path}/low.wav'));
      _writeTone(File('${dir.path}/high.wav'));
    });
    tearDown(() => dir.delete(recursive: true));

    PcmLevelTap tap(String name) => PcmLevelTap(
          cameraId: 'cam1',
          cameraName: 'Nursery',
          url: '${dir.path}/$name.wav',
          tune: (_) async {},
        );

    /// Polls like the monitor does.
    Future<double?> firstReading(PcmLevelTap tap) async {
      for (var i = 0; i < 32; i++) {
        final db = tap.sample();
        if (db != null) return db;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      return null;
    }

    test('goes on when it is replaced while the last one is shutting down',
        () async {
      var current = tap('low');
      unawaited(current.start());
      expect(await firstReading(current), greaterThan(kPcmSilenceDbfs));

      final endings = <Future<void>>[];
      for (final name in ['high', 'low', 'high']) {
        // What the monitor does when the stream of a room changes or comes
        // back: the next one starts at once.
        endings.add(current.dispose());
        current = tap(name);
        unawaited(current.start());
        expect(await firstReading(current), isNotNull, reason: 'to $name');
      }
      endings.add(current.dispose());
      await Future.wait(endings);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
