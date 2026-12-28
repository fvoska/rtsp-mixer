import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Unpacks what [ZLibEncoder] packed, but never to more than [most] bytes: a
/// few bytes from outside can unpack to gigabytes. Throws when it is more, or
/// no packed data at all.
Uint8List inflate(List<int> packed, {required int most}) {
  final out = BytesBuilder(copy: false);
  final sink = ZLibDecoder().startChunkedConversion(_Limited(out, most));
  for (var i = 0; i < packed.length; i += 256) {
    sink.add(packed.sublist(i, math.min(packed.length, i + 256)));
  }
  sink.close();
  return out.takeBytes();
}

class _Limited implements Sink<List<int>> {
  _Limited(this.out, this.most);

  final BytesBuilder out;
  final int most;

  @override
  void add(List<int> data) {
    if (out.length + data.length > most) {
      throw const FormatException('too large');
    }
    out.add(data);
  }

  @override
  void close() {}
}
