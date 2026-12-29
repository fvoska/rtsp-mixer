import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/storage/app_state_directory.dart';

/// Everything that is logged while a session runs, in a file per session, so
/// that a bad night can still be looked into days later.
///
/// Writes in the background, a few seconds of lines at a time. Never throws
/// and never makes anyone wait: a log that cannot be written costs the log.
/// It must not use [appLog] itself, as its lines come back here.
class SessionLog {
  SessionLog({
    Future<Directory> Function()? directory,
    Future<String> Function()? about,
    this.maxBytes = 600 * 1024,
    this.maxSessions = 30,
  })  : _parent = directory ?? appStateDirectory,
        _about = about ?? aboutThisApp;

  final Future<Directory> Function() _parent;
  final Future<String> Function() _about;

  /// This app and what it runs on, in one line. Never throws.
  Future<String> about() async {
    try {
      return await _about();
    } catch (e) {
      return 'unknown ($e)';
    }
  }

  /// More than this loses its middle: how a session began and how it ended
  /// say the most. With [maxSessions] it stays below the 25 MB that Android
  /// backs up; beyond, it would back up nothing of the app at all.
  final int maxBytes;

  /// Logs of older sessions are deleted.
  final int maxSessions;

  static const _every = Duration(seconds: 3);

  /// What was logged before the session, for how it came to it.
  static const _earlier = 200;

  /// Lines that may wait for the disk.
  static const _mostWaiting = 5000;

  String? _id;
  Directory? _directory;
  final _waiting = <String>[];
  Timer? _timer;
  Future<void> _work = Future.value();

  /// The session that is written down.
  String? get id => _id;

  /// Starts the log of session [id], or goes on with it: a session outlives
  /// the app when Android ends that.
  void begin(String id) {
    try {
      if (_id == id || !_isName(id)) return;
      if (_id != null) unawaited(end());
      _id = id;
      _waiting
        ..clear()
        ..add('=== ${stamp(DateTime.now())} Before the session, '
            'or since the app was started')
        ..addAll(_last(AppLogger.instance.lines, _earlier))
        ..add('=== ${stamp(DateTime.now())} Session $id');
      AppLogger.instance.sink = _take;
      _then(() async {
        final directory = Directory(
            '${(await _parent()).path}${Platform.pathSeparator}session_logs');
        await directory.create(recursive: true);
        _directory = directory;
        await _append(id, ['=== ${await about()}']);
        await _write(id);
        await _deleteOld(directory, id);
      }, orElse: () {
        // No place to write to, now or later.
        if (_id != id) return;
        AppLogger.instance.sink = null;
        _id = null;
        _waiting.clear();
      });
    } catch (e) {
      debugPrint('SessionLog.begin: $e');
    }
  }

  static List<String> _last(List<String> lines, int count) =>
      lines.length > count ? lines.sublist(lines.length - count) : lines;

  void _take(DateTime at, String tag, String message) {
    if (_id == null || _waiting.length >= _mostWaiting) return;
    _waiting.add('${stamp(at)} [$tag] $message');
    if (_directory != null) {
      _timer ??= Timer(_every, () {
        _timer = null;
        flush();
      });
    }
  }

  /// Everything so far is on disk when this completes.
  Future<void> flush() {
    final id = _id;
    if (id != null) _then(() => _write(id));
    return _work;
  }

  /// The session is over.
  Future<void> end() async {
    final id = _id;
    if (id == null) return;
    AppLogger.instance.sink = null;
    _timer?.cancel();
    _timer = null;
    final last = [..._waiting, '=== ${stamp(DateTime.now())} End'];
    _waiting.clear();
    _id = null;
    _then(() => _append(id, last));
    await _work;
  }

  /// The log of session [id], or null when there is none.
  Future<String?> read(String id) async {
    try {
      if (!_isName(id)) return null;
      if (_id == id) await flush();
      final directory = _directory ??
          Directory(
              '${(await _parent()).path}${Platform.pathSeparator}session_logs');
      final file = _file(directory, id);
      if (!await file.exists()) return null;
      return utf8.decode(await file.readAsBytes(), allowMalformed: true);
    } catch (e) {
      debugPrint('SessionLog.read: $e');
      return null;
    }
  }

  /// One thing after the other, whatever happens to each.
  void _then(Future<void> Function() step, {VoidCallback? orElse}) {
    _work = _work.then((_) => step()).catchError((Object e) {
      debugPrint('SessionLog: $e');
      orElse?.call();
    });
  }

  Future<void> _write(String id) async {
    if (_id != id || _waiting.isEmpty) return;
    final lines = [..._waiting];
    _waiting.clear();
    await _append(id, lines);
  }

  Future<void> _append(String id, List<String> lines) async {
    final directory = _directory;
    if (directory == null) return;
    final file = _file(directory, id);
    await file.writeAsString('${lines.join('\n')}\n',
        mode: FileMode.append, flush: true);
    if (await file.length() > maxBytes) await _shorten(file);
  }

  Future<void> _shorten(File file) async {
    final all = await file.readAsBytes();
    final head = all.sublist(0, maxBytes ~/ 6);
    final tail = all.sublist(all.length - maxBytes ~/ 2);
    int after(Uint8List of, int from) => of.indexOf(10, from) + 1;
    final short = File('${file.path}.tmp');
    await short.writeAsBytes([
      ...head.sublist(0, head.lastIndexOf(10) + 1),
      ...utf8.encode('=== The log grew too long, this part was left out\n'),
      ...tail.sublist(after(tail, 0)),
    ], flush: true);
    await short.rename(file.path);
  }

  Future<void> _deleteOld(Directory directory, String id) async {
    final logs = <({File file, DateTime at})>[
      await for (final entry in directory.list())
        if (entry is File && entry.path.endsWith('.log'))
          (file: entry, at: (await entry.stat()).modified),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final own = _file(directory, id).path;
    for (final old in logs.skip(maxSessions)) {
      if (old.file.path != own) await old.file.delete();
    }
  }

  static File _file(Directory directory, String id) =>
      File('${directory.path}${Platform.pathSeparator}$id.log');

  static bool _isName(String id) => RegExp(r'^[\w-]{1,64}$').hasMatch(id);

  /// `2026-12-29 02:14:03.120`
  static String stamp(DateTime at) =>
      at.toIso8601String().replaceFirst('T', ' ').padRight(23, '0').substring(0, 23);
}

/// `Roomtone 2.0.0 (71) on android, BP2A.250605.031, 8 cores`
Future<String> aboutThisApp() async {
  var version = 'unknown version';
  try {
    final info = await PackageInfo.fromPlatform();
    version = '${info.version} (${info.buildNumber})';
  } catch (_) {}
  final zone = DateTime.now().timeZoneOffset;
  final offset = '${zone.isNegative ? '-' : '+'}'
      '${zone.inHours.abs().toString().padLeft(2, '0')}:'
      '${(zone.inMinutes.abs() % 60).toString().padLeft(2, '0')}';
  return 'Roomtone $version on ${Platform.operatingSystem}, '
      '${Platform.operatingSystemVersion}, UTC$offset';
}

final sessionLogProvider = Provider<SessionLog>((ref) => SessionLog());
