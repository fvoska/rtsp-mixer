import 'dart:io';

/// Why a test that needs [findLibmpv] is skipped.
const kNoLibmpv = 'needs mpv: apt install libmpv2';

/// The mpv of this machine, for the few tests that run the real thing. Null
/// where there is none.
String? findLibmpv() {
  for (final dir in const ['/lib', '/usr/lib', '/usr/local/lib']) {
    for (final arch in const ['x86_64-linux-gnu', 'aarch64-linux-gnu', '']) {
      for (final name in const ['libmpv.so.2', 'libmpv.so']) {
        final path = '$dir/$arch/$name';
        if (File(path).existsSync()) return path;
      }
    }
  }
  return null;
}
