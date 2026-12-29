import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'linux_storage.dart';

/// Where the app keeps files of its own: session history and logs. Throws
/// where there is no such place, as under `flutter test`.
Future<Directory> appStateDirectory() async {
  // Linux keeps app state in ~/.config/roomtone (XDG), not ~/Documents.
  // Not under `flutter test` (CI runs on Linux): never touch the real one.
  if (Platform.isLinux && !Platform.environment.containsKey('FLUTTER_TEST')) {
    final dir = linuxConfigDirectory();
    await dir.create(recursive: true);
    return dir;
  }
  return getApplicationDocumentsDirectory();
}
