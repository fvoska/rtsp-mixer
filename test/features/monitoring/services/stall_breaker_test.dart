import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/features/monitoring/services/fresh_sound.dart';
import 'package:rtsp_mixer/features/monitoring/services/stall_breaker.dart';

import '../../../support/logging.dart';

void main() {
  installAppLoggerTestIsolation();
  late FreshLook found;
  late int probes;
  late List<Duration> back;
  late StallBreaker breaker;
  late DateTime now;

  setUp(() {
    found = FreshLook.nothing;
    probes = 0;
    back = [];
    now = DateTime(2026, 12, 29, 3);
    breaker = StallBreaker(
      onBack: (_, quiet) => back.add(quiet),
      probe: (_) async {
        probes++;
        return found;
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
    found = FreshLook.unreachable;
    for (var i = 0; i < 20; i++) {
      await run(2.25, still: true);
      await run(1, still: false);
    }
    expect(probes, 0);
    expect(back, isEmpty);
  });

  test('reconnects once, as soon as the way is back', () async {
    found = FreshLook.unreachable;
    await run(7, still: true);
    expect(back, isEmpty);
    expect(probes, inInclusiveRange(4, 6), reason: 'about once a second');
    found = FreshLook.sound;
    await run(1.5, still: true);
    expect(back.single.inSeconds, inInclusiveRange(7, 8));
    await run(30, still: true);
    expect(back, hasLength(1), reason: 'the supervisor has it now');
    // The next one is a new matter.
    await run(5, still: false);
    found = FreshLook.unreachable;
    await run(5, still: true);
    found = FreshLook.sound;
    await run(2, still: true);
    expect(back, hasLength(2));
  });

  test('changes over at once when only the old connection is stuck', () async {
    found = FreshLook.sound;
    await run(3, still: true);
    expect(back.single.inMilliseconds, inInclusiveRange(2500, 2800));
  });

  test('leaves it alone while a new one has no sound either, and says so',
      () async {
    await run(30, still: true);
    expect(back, isEmpty);
    final said = AppLogger.instance.lines
        .where((l) => l.contains('at the camera or the console'));
    expect(said, hasLength(1));
    expect(said.single, contains('10.0.0.1:7447'));
    expect(said.single, isNot(contains('pw')));
    // The console has it again, the old connection does not.
    found = FreshLook.sound;
    await run(2, still: true);
    expect(back, hasLength(1));
  });

  test('where the sound cannot be asked for, a way that is back has to do',
      () async {
    found = FreshLook.answers;
    await run(10, still: true);
    expect(back, isEmpty);
    found = FreshLook.unreachable;
    await run(3, still: true);
    found = FreshLook.answers;
    await run(2, still: true);
    expect(back, hasLength(1));
  });

  test('a reset forgets a stall, also one that is being asked about',
      () async {
    found = FreshLook.unreachable;
    await run(4, still: true);
    breaker.reset('neo');
    found = FreshLook.sound;
    await run(2, still: true);
    expect(back, isEmpty);
  });

  test('nothing that fails gets out', () async {
    breaker = StallBreaker(
      onBack: (_, _) => throw StateError('gone'),
      probe: (_) async => found == FreshLook.sound
          ? FreshLook.sound
          : throw StateError('no network'),
    );
    found = FreshLook.unreachable;
    await run(4, still: true);
    found = FreshLook.sound;
    await run(3, still: true);
  });
}
