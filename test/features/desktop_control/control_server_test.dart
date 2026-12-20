import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/desktop_control/control_server.dart';

Future<List<String>> exchange(
  String path,
  List<String> lines, {
  int expect = 1,
}) async {
  final s = await Socket.connect(
    InternetAddress(path, type: InternetAddressType.unix),
    0,
  );
  final replies = <String>[];
  final done = Completer<void>();
  s
      .cast<List<int>>()
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(
        (l) {
          replies.add(l);
          if (replies.length == expect && !done.isCompleted) done.complete();
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
  for (final l in lines) {
    s.write(l);
  }
  await done.future.timeout(const Duration(seconds: 3));
  await s.close();
  s.destroy();
  return replies;
}

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('roomtone-ctl-');
    path = '${dir.path}/roomtone/control.sock';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  ControlServer server() => ControlServer(
    path: path,
    handle: (line) => '{"echo":${jsonEncode(line)}}',
  );

  test('answers each line, in order, over one connection', () async {
    final s = server();
    expect(await s.start(), isTrue);
    addTearDown(s.stop);
    final r = await exchange(path, ['a\n', 'b\n'], expect: 2);
    expect(r, ['{"echo":"a"}', '{"echo":"b"}']);
  });

  test('handles a request split across packets', () async {
    final s = server();
    await s.start();
    addTearDown(s.stop);
    final r = await exchange(path, ['hel', 'lo\n']);
    expect(r, ['{"echo":"hello"}']);
  });

  test('socket folder is private to the user', () async {
    final s = server();
    await s.start();
    addTearDown(s.stop);
    expect(Directory('${dir.path}/roomtone').statSync().mode & 0x1FF, 0x1C0);
  });

  test('an oversized line closes the connection', () async {
    final s = server();
    await s.start();
    addTearDown(s.stop);
    final r = await exchange(path, ['x' * 5000], expect: 1);
    expect(r.single, contains('too long'));
  });

  test('replaces a stale socket file', () async {
    Directory('${dir.path}/roomtone').createSync(recursive: true);
    File(path).writeAsStringSync('stale');
    final s = server();
    expect(await s.start(), isTrue);
    addTearDown(s.stop);
    expect(await exchange(path, ['x\n']), ['{"echo":"x"}']);
  });

  test('leaves a live socket owned by another instance alone', () async {
    final first = server();
    await first.start();
    addTearDown(first.stop);
    final second = server();
    expect(await second.start(), isFalse);
    expect(await exchange(path, ['still\n']), ['{"echo":"still"}']);
  });

  test('stop removes the socket file', () async {
    final s = server();
    await s.start();
    await s.stop();
    expect(File(path).existsSync() || Link(path).existsSync(), isFalse);
    expect(FileSystemEntity.typeSync(path), FileSystemEntityType.notFound);
  });
}
