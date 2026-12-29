import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/features/monitoring/services/stall_breaker.dart';

import '../../../support/logging.dart';

void main() {
  installAppLoggerTestIsolation();
  late bool open;
  late int probes;
  late List<Duration> back;
  late StallBreaker breaker;
  late DateTime now;

  setUp(() {
    open = true;
    probes = 0;
    back = [];
    now = DateTime(2026, 12, 29, 3);
    breaker = StallBreaker(
      onBack: (_, quiet) => back.add(quiet),
      probe: (_) async {
        probes++;
        return open;
      },
    );
  });

  Future<void> run(double seconds, {required bool still}) async {
    for (var i = 0; i < seconds * 4; i++) {
      now = now.add(const Duration(milliseconds: 250));
      breaker.watch('neo', 'Neo', 'rtsp://me:pw@10.0.0.1:7447/x',
          still: still, now: now);
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('a stream that flows is never looked at', () async {
    await run(600, still: false);
    expect(probes, 0);
    expect(back, isEmpty);
  });

  test('short stalls end by themselves', () async {
    open = false;
    for (var i = 0; i < 20; i++) {
      await run(2.25, still: true);
      await run(1, still: false);
    }
    expect(probes, 0);
    expect(back, isEmpty);
  });

  test('reconnects once, as soon as the way is back', () async {
    open = false;
    await run(7, still: true);
    expect(back, isEmpty);
    expect(probes, inInclusiveRange(4, 6), reason: 'about once a second');
    open = true;
    await run(1.5, still: true);
    expect(back.single.inSeconds, inInclusiveRange(7, 8));
    await run(30, still: true);
    expect(back, hasLength(1), reason: 'the supervisor has it now');
    // The next one is a new matter.
    await run(5, still: false);
    open = false;
    await run(5, still: true);
    open = true;
    await run(2, still: true);
    expect(back, hasLength(2));
  });

  test('leaves it alone when the way was never gone, and says so', () async {
    await run(30, still: true);
    expect(back, isEmpty);
    final said = AppLogger.instance.lines
        .where((l) => l.contains('at the camera or the console'));
    expect(said, hasLength(1));
    expect(said.single, contains('10.0.0.1:7447'));
    expect(said.single, isNot(contains('pw')));
  });

  test('a reset forgets a stall, also one that is being asked about',
      () async {
    open = false;
    await run(4, still: true);
    breaker.reset('neo');
    open = true;
    await run(2, still: true);
    expect(back, isEmpty);
  });

  test('nothing that fails gets out', () async {
    breaker = StallBreaker(
      onBack: (_, _) => throw StateError('gone'),
      probe: (_) async => open ? true : throw StateError('no network'),
    );
    open = false;
    await run(4, still: true);
    open = true;
    await run(3, still: true);
    expect(await canReach('not a url at all'), isFalse);
    expect(await canReach('rtsp://127.0.0.1:1/x'), isFalse);
  });
}
