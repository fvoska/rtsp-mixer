import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/output_loss.dart';
import 'package:rtsp_mixer/features/monitoring/services/output_guard.dart';

/// Three rooms, one of which the person muted long ago.
class _Rig {
  _Rig(this.policy) {
    guard = OutputGuard(
      policy: () => policy,
      mute: () {
        final sounding = rooms.difference(muted);
        muted.addAll(sounding);
        return sounding;
      },
      unmute: (ids) => muted.removeAll(ids),
      stop: () async => stops++,
      isQuiet: () => silent,
    );
  }

  OutputLoss policy;
  late final OutputGuard guard;
  final rooms = {'nursery', 'big-kid', 'guest'};
  final muted = {'guest'};
  int stops = 0;

  bool get asBefore => muted.length == 1 && muted.contains('guest');
  bool get silent => muted.length == 3;
}

void main() {
  const car = 'car';

  group('keep playing', () {
    late _Rig rig;
    setUp(() => rig = _Rig(OutputLoss.keepPlaying)..guard.present({car}));

    test('a plain disconnect changes nothing', () {
      fakeAsync((time) {
        rig.guard.disconnected({car});
        time.elapse(const Duration(minutes: 5));
        expect(rig.asBefore, isTrue);
        expect(rig.stops, 0);
      });
    });

    test('a pause just before the car goes away is taken back', () {
      fakeAsync((time) {
        rig.guard.remotePause();
        expect(rig.silent, isTrue, reason: 'it could have been meant');
        time.elapse(const Duration(seconds: 6));
        rig.guard.disconnected({car});
        expect(rig.asBefore, isTrue, reason: 'only what the car muted');
      });
    });

    test('a pause just after the car went away is ignored', () {
      fakeAsync((time) {
        rig.guard.disconnected({car});
        time.elapse(const Duration(seconds: 2));
        rig.guard.remotePause();
        expect(rig.asBefore, isTrue);
      });
    });

    test('a stop around the disconnect never ends monitoring', () {
      fakeAsync((time) {
        rig.guard.remoteStop();
        time.elapse(const Duration(seconds: 3));
        rig.guard.disconnected({car});
        expect(rig.asBefore, isTrue);
        rig.guard.remoteStop();
        time.elapse(const Duration(hours: 1));
        expect(rig.stops, 0);
        expect(rig.asBefore, isTrue);
      });
    });

    test('a pause someone meant stays, also when the car leaves later', () {
      fakeAsync((time) {
        rig.guard.remotePause();
        time.elapse(const Duration(seconds: 30));
        rig.guard.disconnected({car});
        expect(rig.silent, isTrue);
      });
    });

    test('a stop someone meant is quiet at once and done shortly after', () {
      fakeAsync((time) {
        rig.guard.remoteStop();
        expect(rig.silent, isTrue);
        expect(rig.stops, 0);
        time.elapse(const Duration(seconds: 11));
        expect(rig.stops, 1);
      });
    });

    test('pressing play in between calls the stop off', () {
      fakeAsync((time) {
        rig.guard.remoteStop();
        time.elapse(const Duration(seconds: 2));
        rig.guard.personActed();
        time.elapse(const Duration(minutes: 1));
        expect(rig.stops, 0);
      });
    });
  });

  group('go quiet', () {
    late _Rig rig;
    setUp(() => rig = _Rig(OutputLoss.goQuiet)..guard.present({car}));

    test('mutes every room but keeps monitoring', () {
      fakeAsync((time) {
        rig.guard.disconnected({car});
        expect(rig.silent, isTrue);
        time.elapse(const Duration(hours: 1));
        expect(rig.stops, 0);
      });
    });

    test('a stop around the disconnect only mutes', () {
      fakeAsync((time) {
        rig.guard.remoteStop();
        rig.guard.disconnected({car});
        rig.guard.remoteStop();
        time.elapse(const Duration(hours: 1));
        expect(rig.silent, isTrue);
        expect(rig.stops, 0);
      });
    });

    test('nothing goes quiet while other headphones are still connected', () {
      fakeAsync((time) {
        rig.guard.connected({'buds'});
        rig.guard.remotePause();
        rig.guard.disconnected({car});
        expect(rig.asBefore, isTrue);
        rig.guard.disconnected({'buds'});
        expect(rig.silent, isTrue);
      });
    });
  });

  test('without any device a stop is a stop', () {
    fakeAsync((time) {
      final rig = _Rig(OutputLoss.keepPlaying);
      rig.guard.remoteStop();
      expect(rig.stops, 1);
    });
  });

  test('a device nobody knew about does not count as lost', () {
    fakeAsync((time) {
      final rig = _Rig(OutputLoss.goQuiet);
      rig.guard.disconnected({'watch'});
      expect(rig.asBefore, isTrue);
    });
  });

  test('a session that ended leaves nothing behind', () {
    fakeAsync((time) {
      final rig = _Rig(OutputLoss.keepPlaying)..guard.present({car});
      rig.guard.remoteStop();
      rig.guard.reset();
      rig.muted.add('nursery'); // muted by hand in the next session
      rig.guard.disconnected({car});
      time.elapse(const Duration(minutes: 1));
      expect(rig.stops, 0);
      expect(rig.muted, contains('nursery'));
      expect(time.pendingTimers, isEmpty);
    });
  });

  group('a device that arrives', () {
    test('and presses "play" does not mute the rooms', () {
      fakeAsync((time) {
        final rig = _Rig(OutputLoss.keepPlaying)..guard.connected({car});
        rig.guard.remotePause();
        expect(rig.asBefore, isTrue);
        time.elapse(const Duration(seconds: 11));
        rig.guard.remotePause();
        expect(rig.silent, isTrue, reason: 'now someone pressed it');
      });
    });

    test('just after its key was heard takes the key back', () {
      fakeAsync((time) {
        final rig = _Rig(OutputLoss.goQuiet)..guard.remotePause();
        expect(rig.silent, isTrue);
        time.elapse(const Duration(seconds: 2));
        rig.guard.connected({car});
        expect(rig.asBefore, isTrue);
      });
    });

    test('is not news when it was there all along', () {
      fakeAsync((time) {
        final rig = _Rig(OutputLoss.keepPlaying)
          ..guard.present({car})
          ..guard.connected({car});
        rig.guard.remotePause();
        expect(rig.silent, isTrue);
      });
    });
  });

  test('a room turned on again after a stop key keeps the session', () {
    fakeAsync((time) {
      final rig = _Rig(OutputLoss.keepPlaying)..guard.present({car});
      rig.guard.remoteStop();
      expect(rig.silent, isTrue);
      time.elapse(const Duration(seconds: 5));
      rig.muted.remove('nursery');
      time.elapse(const Duration(minutes: 1));
      expect(rig.stops, 0);
    });
  });

  test('an action that throws does not escape', () {
    fakeAsync((time) {
      final guard = OutputGuard(
        policy: () => OutputLoss.keepPlaying,
        mute: () => throw StateError('no session'),
        unmute: (_) => throw StateError('no session'),
        stop: () async => throw StateError('no session'),
        isQuiet: () => throw StateError('no session'),
      )..present({car});
      guard.remotePause();
      guard.remoteStop();
      guard.disconnected({car});
      guard.connected({car});
      guard.remoteStop();
      time.elapse(const Duration(minutes: 1));
    });
  });
}
