import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../logging/app_logger.dart';

typedef ProcessStarter = Future<Process> Function(
    String executable, List<String> arguments);

/// Keeps a Linux desktop from suspending while a monitoring session runs.
///
/// Android has its foreground service and wake lock; on Linux nothing kills
/// the app, but an idle-suspend would silently end the stream overnight. This
/// holds a systemd-logind inhibitor lock for as long as a child
/// `systemd-inhibit … cat` process lives, which logind (and idle daemons that
/// honour logind inhibitors) respect.
///
/// The inner command is `cat` reading our stdin, NOT `sleep infinity`: Linux
/// does not kill children when the parent dies, so `sleep` would hold the lock
/// forever after a crash. With `cat`, the app dying closes the pipe, cat sees
/// EOF and exits, and logind drops the lock. A normal [release] does the same
/// by closing stdin, and only kills the child if it outstays [killGrace].
///
/// Strictly a nice-to-have: every failure is logged and swallowed. It must
/// never affect playback (CLAUDE.md "streams must never break").
class SleepInhibitor {
  SleepInhibitor({
    bool Function()? isSupported,
    ProcessStarter? startProcess,
    this.killGrace = const Duration(seconds: 2),
  })  : _isSupported = isSupported ?? _defaultSupported,
        _startProcess = startProcess ?? _defaultStart;

  /// App-wide instance used by the monitoring start/stop paths.
  static final SleepInhibitor instance = SleepInhibitor();

  final bool Function() _isSupported;
  final ProcessStarter _startProcess;
  /// How long [release] waits for the child to exit after stdin closes
  /// before falling back to a kill.
  final Duration killGrace;

  Process? _process;
  Future<void>? _pending;

  bool get isHeld => _process != null;

  static bool _defaultSupported() => !kIsWeb && Platform.isLinux;

  static Future<Process> _defaultStart(String exe, List<String> args) =>
      Process.start(exe, args, mode: ProcessStartMode.normal);

  static const _args = [
    '--what=sleep:idle',
    '--mode=block',
    '--who=Roomtone',
    '--why=Monitoring baby cameras',
    'cat',
  ];

  /// Take the lock. Idempotent while held.
  Future<void> acquire() {
    if (_process != null) return Future.value();
    return _pending ??= _acquire().whenComplete(() => _pending = null);
  }

  Future<void> _acquire() async {
    try {
      if (!_isSupported()) return;
      final process = await _startProcess('systemd-inhibit', _args);
      _process = process;
      // Drain the pipes so the child can never block on a full buffer.
      process.stdout.listen((_) {}, onError: (_) {});
      process.stderr.listen((_) {}, onError: (_) {});
      unawaited(process.exitCode.then((code) {
        if (identical(_process, process)) {
          _process = null;
          appLog('SLEEP', 'inhibitor exited on its own (code $code)');
        }
      }, onError: (_) {}));
      appLog('SLEEP', 'sleep/idle inhibitor held (pid ${process.pid})');
    } catch (e) {
      _process = null;
      appLog('SLEEP', 'could not inhibit sleep (continuing): $e');
    }
  }

  /// Drop the lock. Safe to call when not held.
  Future<void> release() async {
    try {
      await _pending;
      final process = _process;
      _process = null;
      if (process == null) return;
      try {
        await process.stdin.close().timeout(killGrace);
      } catch (_) {
        // Broken pipe means the child is already gone: fine.
      }
      try {
        await process.exitCode.timeout(killGrace);
      } on TimeoutException {
        process.kill();
      }
      appLog('SLEEP', 'sleep/idle inhibitor released');
    } catch (e) {
      appLog('SLEEP', 'failed to release inhibitor (continuing): $e');
    }
  }
}
