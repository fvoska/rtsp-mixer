import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/services/auto_quality.dart';

void main() {
  var now = DateTime(2026, 12, 29, 22);
  late AutoQuality auto;

  void wait(Duration time) => now = now.add(time);
  String pick() => auto.pick(now);

  /// Looks once a second, as the monitor does.
  Duration untilBetter() {
    final before = pick(), start = now;
    while (pick() == before) {
      wait(const Duration(seconds: 1));
      if (now.difference(start) > const Duration(hours: 1)) {
        fail('never got better than $before');
      }
    }
    return now.difference(start);
  }

  setUp(() => auto = AutoQuality(const ['high', 'medium', 'low'], now: now));

  test('begins with the best and stays there while all is well', () {
    expect(pick(), 'high');
    wait(const Duration(hours: 8));
    expect(pick(), 'high');
  });

  test('from outside it begins with the smallest and works its way up', () {
    auto = AutoQuality(const ['high', 'medium', 'low'], now: now, careful: true);
    expect(pick(), 'low');
    expect(untilBetter(), AutoQuality.calm);
    expect(pick(), 'medium');
    expect(untilBetter(), AutoQuality.calm);
    expect(pick(), 'high');
  });

  test('one hiccup is nothing, two close together are', () {
    auto.late(now);
    expect(pick(), 'high');
    wait(const Duration(minutes: 5));
    auto.late(now);
    expect(pick(), 'high');
    wait(const Duration(seconds: 10));
    auto.late(now);
    expect(pick(), 'medium');
  });

  test('a hiccup seen twice is still one, one that goes on is not', () {
    for (var i = 0; i < 3; i++) {
      auto.late(now);
      expect(pick(), 'high');
      wait(const Duration(seconds: 1));
    }
    auto.late(now);
    expect(pick(), 'medium');
  });

  test('a picture that stands still gives way step by step, down to the last',
      () {
    for (final expected in ['medium', 'low', 'low']) {
      auto.still(now);
      expect(pick(), expected);
      wait(const Duration(seconds: 12));
    }
  });

  test('lost sound takes it to the smallest at once', () {
    auto.soundLost(now);
    expect(pick(), 'low');
  });

  test('waits twice as long after every try that went wrong', () {
    auto.soundLost(now);
    untilBetter();
    expect(pick(), 'medium');
    // Medium holds, high does not.
    expect(untilBetter(), const Duration(minutes: 1));
    final waits = <int>[];
    for (var i = 0; i < 6; i++) {
      wait(const Duration(seconds: 5));
      auto.still(now);
      expect(pick(), 'medium');
      waits.add(untilBetter().inMinutes);
      expect(pick(), 'high');
    }
    expect(waits, [2, 4, 8, 16, 16, 16]);
  });

  test('a try that holds makes it confident again', () {
    auto.still(now);
    untilBetter();
    auto.still(now);
    expect(untilBetter(), const Duration(minutes: 2));
    wait(AutoQuality.calm);
    expect(pick(), 'high');
    auto.still(now);
    expect(untilBetter(), AutoQuality.calm);
  });

  test('short looks at the picture prove nothing', () {
    auto.still(now);
    untilBetter();
    // On for a few seconds, off for ten minutes, and trouble again.
    wait(const Duration(seconds: 5));
    pick();
    wait(const Duration(minutes: 10));
    auto.resume(now);
    expect(pick(), 'high');
    auto.still(now);
    expect(untilBetter(), const Duration(minutes: 2));
  });

  test('trouble on the smallest does not lengthen the wait, only restarts it',
      () {
    auto.soundLost(now);
    pick();
    wait(const Duration(seconds: 50));
    auto.still(now);
    expect(pick(), 'low');
    expect(untilBetter(), AutoQuality.calm);
  });

  test('a camera with one quality has it', () {
    auto = AutoQuality(const ['stream'], now: now);
    auto
      ..still(now)
      ..soundLost(now);
    wait(const Duration(hours: 1));
    expect(pick(), 'stream');
  });
}
