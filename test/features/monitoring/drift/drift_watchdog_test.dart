import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/services/drift_watchdog.dart';

void main() {
  late DriftWatchdog watchdog;
  late List<String> fires;
  late List<String> speeds;
  late List<String> skips;

  setUp(() {
    fires = [];
    speeds = [];
    skips = [];
    watchdog = DriftWatchdog(
      onSetSpeed: (id, speed) => speeds.add('$id|$speed'),
      onSkip: (id, seconds) => skips.add('$id|${seconds.toStringAsFixed(1)}'),
      onFire: (id, detail) => fires.add('$id|$detail'),
      hardLimitSeconds: 10,
      confirmWindow: const Duration(seconds: 2),
      cooldown: const Duration(seconds: 10),
    );
  });

  void feed({
    String cam = 'cam1',
    required double cache,
    double target = 0.2,
    double margin = 0.4,
    double speed = 1.1,
    int pollMs = 500,
    int times = 1,
  }) {
    for (var i = 0; i < times; i++) {
      watchdog.recordCacheDuration(
        cameraId: cam,
        cacheSeconds: cache,
        targetSeconds: target,
        engageMarginSeconds: margin,
        catchUpSpeed: speed,
        pollIntervalMs: pollMs,
      );
    }
  }

  group('tier 1: speed catch-up with hysteresis', () {
    test('a cache at or near the target never touches the speed', () {
      feed(cache: 0.0, times: 50);
      feed(cache: 0.2, times: 50);
      // Inside the margin: over by 0.4 exactly is not "> margin".
      feed(cache: 0.6, times: 50);
      expect(speeds, isEmpty);
      expect(fires, isEmpty);
      expect(watchdog.isCatchingUp('cam1'), isFalse);
    });

    test('engages once when the backlog exceeds target + margin', () {
      feed(cache: 0.61, times: 20);
      expect(speeds, ['cam1|1.1']);
      expect(watchdog.isCatchingUp('cam1'), isTrue);
    });

    test('stays engaged inside the hysteresis band', () {
      feed(cache: 1.0);
      // Below the engage line but still above the target: keep trimming.
      feed(cache: 0.5, times: 20);
      feed(cache: 0.21, times: 20);
      expect(speeds, ['cam1|1.1']);
      expect(watchdog.isCatchingUp('cam1'), isTrue);
    });

    test('returns to 1.0 exactly once when the target is reached', () {
      feed(cache: 1.0);
      feed(cache: 0.2, times: 20);
      expect(speeds, ['cam1|1.1', 'cam1|1.0']);
      expect(watchdog.isCatchingUp('cam1'), isFalse);
    });

    test('re-engages after a new stall', () {
      feed(cache: 1.0);
      feed(cache: 0.1);
      feed(cache: 2.0);
      feed(cache: 0.0);
      expect(speeds, ['cam1|1.1', 'cam1|1.0', 'cam1|1.1', 'cam1|1.0']);
    });

    test('uses the caller\'s target, margin and speed (buffered mode)', () {
      feed(cache: 2.4, target: 2.0, margin: 0.5, speed: 1.05, times: 5);
      expect(speeds, isEmpty, reason: '2.4 is inside 2.0 + 0.5');
      feed(cache: 2.6, target: 2.0, margin: 0.5, speed: 1.05);
      expect(speeds, ['cam1|1.05']);
      feed(cache: 2.1, target: 2.0, margin: 0.5, speed: 1.05, times: 5);
      expect(speeds, ['cam1|1.05'], reason: 'still above target');
      feed(cache: 1.9, target: 2.0, margin: 0.5, speed: 1.05);
      expect(speeds, ['cam1|1.05', 'cam1|1.0']);
    });

    test('cameras are tracked independently', () {
      feed(cam: 'a', cache: 1.0);
      feed(cam: 'b', cache: 0.0, times: 10);
      expect(speeds, ['a|1.1']);
      expect(watchdog.isCatchingUp('a'), isTrue);
      expect(watchdog.isCatchingUp('b'), isFalse);
    });

    test('an onSetSpeed exception is swallowed and state still advances', () {
      final wd = DriftWatchdog(
        onSetSpeed: (_, _) => throw StateError('player gone'),
        onSkip: (_, _) {},
        onFire: (_, _) {},
      );
      expect(
        () => wd.recordCacheDuration(
          cameraId: 'cam1',
          cacheSeconds: 5,
          targetSeconds: 0.2,
          pollIntervalMs: 250,
        ),
        returnsNormally,
      );
      expect(wd.isCatchingUp('cam1'), isTrue);
    });

    test('ignores NaN, infinite and negative readings', () {
      feed(cache: double.nan, times: 10);
      feed(cache: double.infinity, times: 10);
      feed(cache: -1, times: 10);
      expect(speeds, isEmpty);
      expect(fires, isEmpty);
    });
  });

  group('tier 2: skip to the live edge', () {
    test('a backlog below the hard limit is only played faster', () {
      // 10.2 = target + hardLimit exactly: must exceed.
      feed(cache: 10.2, times: 100);
      expect(skips, isEmpty);
      expect(speeds, ['cam1|1.1']);
    });

    test('only once the confirm window is over', () {
      // confirmWindow is 2 s; 3 polls of 500 ms = 1.5 s.
      feed(cache: 30, times: 3);
      expect(skips, isEmpty);
      feed(cache: 30);
      expect(skips, ['cam1|29.8']);
    });

    test('a dip under the hard limit starts the window again', () {
      feed(cache: 30, times: 3);
      feed(cache: 5);
      feed(cache: 30, times: 3);
      expect(skips, isEmpty);
    });

    test('a night of stalls never reconnects', () {
      for (var i = 0; i < 171; i++) {
        // 14 s nothing, then all of it at once.
        feed(cache: 0, times: 28);
        feed(cache: 13.6, times: 4);
        feed(cache: 0.1, times: 60);
      }
      expect(skips, hasLength(171));
      expect(fires, isEmpty);
      expect(watchdog.isCatchingUp('cam1'), isFalse, reason: 'back at 1.0');
    });

    test('of one camera is not that of another', () {
      feed(cam: 'a', cache: 30, times: 4);
      feed(cam: 'b', cache: 30, times: 4);
      expect(skips, ['a|29.8', 'b|29.8']);
      expect(fires, isEmpty);
    });

    test('takes what the mode wants to keep into account', () {
      feed(cache: 12, target: 2, times: 20);
      expect(skips, isEmpty);
      feed(cache: 12.5, target: 2, times: 4);
      expect(skips, ['cam1|10.5']);
    });
  });

  group('tier 3: reconnect when the skip did not help', () {
    test('the backlog is still there right after it', () {
      feed(cache: 30, times: 4);
      expect(fires, isEmpty);
      feed(cache: 30, times: 4);
      expect(skips, hasLength(1));
      expect(fires.single, startsWith('cam1|'));
      expect(fires.single, contains('cache=30.00s'));
      expect(fires.single, contains('> 10.20s'));
    });

    test('cooldown keeps it from doing that all the time', () {
      feed(cache: 30, times: 60);
      expect(fires, hasLength(1));
      expect(skips.length, greaterThan(1), reason: 'the skip is tried again');
    });

    test('an onFire exception is swallowed', () {
      final wd = DriftWatchdog(
        onSetSpeed: (_, _) {},
        onSkip: (_, _) => throw StateError('boom'),
        onFire: (_, _) => throw StateError('boom'),
        confirmWindow: const Duration(milliseconds: 500),
      );
      expect(
        () => wd.recordCacheDuration(
          cameraId: 'cam1',
          cacheSeconds: 99,
          targetSeconds: 0,
          pollIntervalMs: 500,
        ),
        returnsNormally,
      );
    });
  });

  group('reset', () {
    test('reset clears catch-up state and the confirm accumulator', () {
      feed(cache: 30, times: 3);
      watchdog.reset('cam1');
      expect(watchdog.isCatchingUp('cam1'), isFalse);
      feed(cache: 30, times: 3);
      expect(skips, isEmpty, reason: 'accumulator restarted from zero');
      // A fresh player is at 1.0, so the next over-margin reading engages
      // again rather than assuming the old speed is still applied.
      expect(speeds, ['cam1|1.1', 'cam1|1.1']);
    });

    test('a new connection gets a skip first, and keeps the cooldown', () {
      feed(cache: 30, times: 8);
      expect((skips.length, fires.length), (1, 1));
      watchdog.reset('cam1');
      feed(cache: 30, times: 8);
      expect((skips.length, fires.length), (2, 1));
    });

    test('resetAll clears the cooldown too', () {
      feed(cache: 30, times: 8);
      watchdog.resetAll();
      feed(cache: 30, times: 8);
      expect(fires.length, 2);
    });
  });
}
