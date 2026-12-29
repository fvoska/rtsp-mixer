import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/services/session_log.dart';
import 'package:rtsp_mixer/features/monitoring/services/session_pulse.dart';

import '../../../support/logging.dart';

void main() {
  installAppLoggerTestIsolation();
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('session_log'));
  tearDown(() => home.deleteSync(recursive: true));

  SessionLog open({int maxBytes = 600 * 1024, int maxSessions = 30}) =>
      SessionLog(
        directory: () async => home,
        about: () async => 'Roomtone 2.0.0 on a test',
        maxBytes: maxBytes,
        maxSessions: maxSessions,
      );

  test('has what came before, the session, and nothing of the time after',
      () async {
    final log = open();
    appLog('APP', 'before');
    log.begin('one');
    appLog('AUDIO', 'during');
    await log.end();
    appLog('APP', 'after');
    final text = (await log.read('one'))!;
    expect(text, startsWith('=== Roomtone 2.0.0 on a test\n'));
    expect(text.indexOf('before'), lessThan(text.indexOf('Session one')));
    expect(text.indexOf('Session one'), lessThan(text.indexOf('during')));
    expect(text, contains(RegExp(r'\n\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3} \[AUDIO\] during\n')));
    expect(text.trimRight(), endsWith('End'));
    expect(text, isNot(contains('after')));
  });

  test('each session has its own', () async {
    final log = open()..begin('one');
    appLog('AUDIO', 'first night');
    await log.end();
    AppLogger.instance.resetForTest();
    log.begin('two');
    appLog('AUDIO', 'second night');
    expect(await log.read('one'), isNot(contains('second')));
    expect(await log.read('two'), contains('second night'),
        reason: 'the running one can be read as well');
    expect(await log.read('three'), isNull);
    expect(await log.read('../one'), isNull);
    await log.end();
  });

  test('goes on when the app was ended in between', () async {
    final first = open()..begin('one');
    appLog('AUDIO', 'evening');
    await first.flush();
    // Killed: no end.
    AppLogger.instance.resetForTest();
    appLog('APP', 'Starting Roomtone');
    final second = open()..begin('one');
    appLog('AUDIO', 'morning');
    await second.end();
    final text = (await second.read('one'))!;
    expect(text, contains('evening'));
    expect(text, contains('Starting Roomtone'));
    expect(text, contains('morning'));
    expect('Session one'.allMatches(text), hasLength(2));
  });

  test('a flood costs the middle, not the beginning or the end', () async {
    final log = open(maxBytes: 20000)..begin('one');
    for (var i = 0; i < 3000; i++) {
      appLog('MPV', 'line $i of many');
      if (i % 100 == 0) await log.flush();
    }
    await log.end();
    final text = (await log.read('one'))!;
    expect(text.length, lessThan(24000));
    expect(text, contains('line 0 of'));
    expect(text, contains('line 2999 of'));
    expect(text, contains('left out'));
  });

  test('only the latest sessions are kept', () async {
    for (var i = 0; i < 6; i++) {
      final log = open(maxSessions: 3)..begin('s$i');
      await log.end();
      File('${home.path}/session_logs/s$i.log')
          .setLastModifiedSync(DateTime(2026, 1, 1 + i));
    }
    final log = open(maxSessions: 3)..begin('now');
    await log.end();
    expect(await log.read('s1'), isNull);
    expect(await log.read('s5'), isNotNull);
    expect(await log.read('now'), isNotNull);
  });

  test('without a place to write to, the app does not notice', () async {
    final log = SessionLog(
        directory: () async => throw const FileSystemException('full'),
        about: () async => '');
    log.begin('one');
    appLog('AUDIO', 'goes on');
    await log.flush();
    appLog('AUDIO', 'and on');
    await log.end();
    expect(await log.read('one'), isNull);
    expect(AppLogger.instance.sink, isNull);
  });

  test('the pulse: now and then, and when the app stood still', () {
    final said = <String>[];
    final pulse = SessionPulse(said.add);
    var now = DateTime(2026, 12, 29, 2);
    const rooms = [
      CameraAudioState(
        cameraId: 'a',
        cameraName: 'Neo',
        connectionStatus: CameraConnectionStatus.playing,
        audioLevel: 0.42,
        levelDb: -38.25,
        levelSource: LevelSource.pcm,
      ),
      CameraAudioState(cameraId: 'b', cameraName: 'Fiona', isMuted: true),
    ];
    void run(Duration length) {
      for (var ms = 0; ms < length.inMilliseconds; ms += 250) {
        now = now.add(const Duration(milliseconds: 250));
        pulse.beat(now, rooms, () => 'phone');
      }
    }

    pulse.start(now);
    run(const Duration(minutes: 1));
    expect(said, [
      'phone',
      'Neo: playing, volume 100, level 42 % (-38.3 dB, pcm)',
      startsWith('Fiona: idle, muted'),
    ]);
    said.clear();
    run(const Duration(minutes: 10));
    expect(said, hasLength(6));
    said.clear();
    now = now.add(const Duration(seconds: 43));
    pulse.beat(now, rooms, () => 'phone');
    expect(said.first, contains('stood still for 43 s'));
    expect(said, hasLength(4));
  });
}
