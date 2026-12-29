import 'dart:typed_data';

import '../peer_protocol.dart';

/// WAVE_FORMAT_PCM and WAVE_FORMAT_MULAW.
const int kWavPcm = 1;
const int kWavMulaw = 7;

/// Build a 44-byte RIFF/WAVE header for an endless PCM stream.
///
/// The RIFF and `data` chunk sizes are set to 0xFFFFFFFF: FFmpeg's WAV
/// demuxer treats that as "unknown length / streaming", which is exactly what
/// libmpv needs to play a live HTTP source without seeking or an EOF.
Uint8List wavStreamHeader({
  int sampleRate = kPeerSampleRate,
  int channels = kPeerChannels,
  int bitsPerSample = kPeerBitsPerSample,
  int formatTag = kWavPcm,
}) {
  final blockAlign = channels * (bitsPerSample ~/ 8);
  final byteRate = sampleRate * blockAlign;
  final bytes = ByteData(44);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 0xFFFFFFFF, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little); // PCM fmt chunk size
  bytes.setUint16(20, formatTag, Endian.little);
  bytes.setUint16(22, channels, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, byteRate, Endian.little);
  bytes.setUint16(32, blockAlign, Endian.little);
  bytes.setUint16(34, bitsPerSample, Endian.little);
  ascii(36, 'data');
  bytes.setUint32(40, 0xFFFFFFFF, Endian.little);
  return bytes.buffer.asUint8List();
}

/// The same for a stream of [UlawEncoder].
Uint8List ulawStreamHeader() =>
    wavStreamHeader(bitsPerSample: 8, formatTag: kWavMulaw);

/// One sample in G.711 µ-law.
int ulawFromPcm16(int sample) {
  const bias = 0x84, clip = 32635;
  final sign = sample < 0 ? 0x80 : 0;
  var magnitude = sample.abs();
  if (magnitude > clip) magnitude = clip;
  magnitude += bias;
  // The highest bit that is set, 7 to 14, is the segment.
  final segment = magnitude.bitLength - 8;
  final step = (magnitude >> (segment + 3)) & 0x0F;
  return ~(sign | segment << 4 | step) & 0xFF;
}

/// Turns chunks of little-endian PCM16 into µ-law. One for every stream: a
/// chunk may end in the middle of a sample.
class UlawEncoder {
  int? _half;

  Uint8List convert(Uint8List pcm) {
    final out = Uint8List((pcm.length + (_half == null ? 0 : 1)) ~/ 2);
    var i = 0, n = 0;
    if (_half case final low? when pcm.isNotEmpty) {
      out[n++] = ulawFromPcm16((low | pcm[i++] << 8).toSigned(16));
      _half = null;
    }
    for (; i + 1 < pcm.length; i += 2) {
      out[n++] = ulawFromPcm16((pcm[i] | pcm[i + 1] << 8).toSigned(16));
    }
    if (i < pcm.length) _half = pcm[i];
    return out;
  }
}
