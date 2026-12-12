import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/services/sleep_inhibitor.dart';

/// Stand-in for the `systemd-inhibit` child process.
class _FakeProcess implements Process {
  _FakeProcess({this.exitOnStdinClose = true}) {
    _stdin.stream.listen((_) {}, onDone: () {
      stdinClosed = true;
      if (exitOnStdinClose) exitWith(0);
    });
  }

  final bool exitOnStdinClose;
  final _exit = Completer<int>();
  final _stdin = StreamController<List<int>>();
  late final IOSink _sink = IOSink(_stdin.sink);
  int killCount = 0;
  bool stdinClosed = false;

  void exitWith(int code) {
    if (!_exit.isCompleted) _exit.complete(code);
  }

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killCount++;
    exitWith(-15);
    return true;
  }

  @override
  Future<int> get exitCode => _exit.future;

  @override
  int get pid => 4242;

  @override
  Stream<List<int>> get stdout => const Stream.empty();

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  IOSink get stdin => _sink;
}

void main() {
  late List<List<String>> launches;
  late List<_FakeProcess> processes;

  SleepInhibitor build({
    bool supported = true,
    bool throwOnStart = false,
    bool childExitsOnStdinClose = true,
  }) {
    launches = [];
    processes = [];
    return SleepInhibitor(
      isSupported: () => supported,
      killGrace: const Duration(milliseconds: 10),
      startProcess: (exe, args) async {
        if (throwOnStart) throw const ProcessException('systemd-inhibit', []);
        launches.add([exe, ...args]);
        final p = _FakeProcess(exitOnStdinClose: childExitsOnStdinClose);
        processes.add(p);
        return p;
      },
    );
  }

  test('acquire launches systemd-inhibit blocking sleep and idle', () async {
    final inhibitor = build();
    await inhibitor.acquire();

    expect(launches, hasLength(1));
    final cmd = launches.single;
    expect(cmd.first, 'systemd-inhibit');
    expect(cmd, contains('--what=sleep:idle'));
    expect(cmd, contains('--mode=block'));
    expect(cmd, contains('--who=Roomtone'));
    // The child is `cat` on our stdin: if the app dies, the pipe closes, cat
    // exits and logind drops the lock. `sleep infinity` would outlive a crash.
    expect(cmd.last, 'cat');
    expect(inhibitor.isHeld, isTrue);
  });

  test('acquire is idempotent while held', () async {
    final inhibitor = build();
    await inhibitor.acquire();
    await inhibitor.acquire();
    expect(launches, hasLength(1));
  });

  test('release closes stdin and allows a later acquire', () async {
    final inhibitor = build();
    await inhibitor.acquire();
    await inhibitor.release();

    expect(processes.single.stdinClosed, isTrue);
    expect(processes.single.killCount, 0);
    expect(inhibitor.isHeld, isFalse);

    await inhibitor.acquire();
    expect(launches, hasLength(2));
  });

  test('release kills a child that ignores stdin closing', () async {
    final inhibitor = build(childExitsOnStdinClose: false);
    await inhibitor.acquire();
    await inhibitor.release();

    expect(processes.single.killCount, 1);
    expect(inhibitor.isHeld, isFalse);
  });

  test('release without acquire is a no-op', () async {
    final inhibitor = build();
    await inhibitor.release();
    expect(inhibitor.isHeld, isFalse);
  });

  test('unsupported platform never launches anything', () async {
    final inhibitor = build(supported: false);
    await inhibitor.acquire();
    expect(launches, isEmpty);
    expect(inhibitor.isHeld, isFalse);
  });

  test('a failed launch is swallowed, not thrown', () async {
    final inhibitor = build(throwOnStart: true);
    await expectLater(inhibitor.acquire(), completes);
    expect(inhibitor.isHeld, isFalse);
  });

  test('a child that exits on its own drops the hold', () async {
    final inhibitor = build();
    await inhibitor.acquire();
    processes.single.exitWith(1);
    await pumpEventQueue();

    expect(inhibitor.isHeld, isFalse);
    await inhibitor.acquire();
    expect(launches, hasLength(2));
  });
}
