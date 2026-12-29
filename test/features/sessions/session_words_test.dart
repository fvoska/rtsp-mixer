import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/sessions/helpers/session_words.dart';
import 'package:rtsp_mixer/features/sessions/models/session_summary.dart';

import 'session_fixtures.dart';

void main() {
  final now = DateTime(2026, 12, 28, 9);

  SessionNote room(List<HealthEvent> events,
          {bool running = false, DateTime? now}) =>
      roomNote(
        summarizeSession(
          session(running: running, events: events),
          running: running,
          now: now,
        ).rooms.first,
        running: running,
      );

  SessionNote whole(List<HealthEvent> events, {bool running = false}) =>
      sessionNote(summarizeSession(
        session(
          cameras: const [nursery, bigKid],
          running: running,
          events: events,
        ),
        running: running,
        now: at(6, 31),
      ));

  group('dates and lengths', () {
    test('the day, with the year only when it is another one', () {
      expect(dayLabel(night, now: now), 'Sun 27 Dec');
      expect(dayLabel(DateTime(2025, 3, 1), now: now), 'Sat 1 Mar 2025');
    });

    test('lengths', () {
      expect(lengthLabel(const Duration(hours: 7, minutes: 43)), '7h 43m');
      expect(lengthLabel(const Duration(hours: 8, minutes: 5)), '8h 05m');
      expect(lengthLabel(const Duration(minutes: 43, seconds: 9)), '43m');
      expect(lengthLabel(const Duration(seconds: 40)), '40s');
      expect(lengthLabel(Duration.zero), '0s');
      expect(lengthLabel(const Duration(seconds: -5)), '0s');
      expect(lengthLabel(const Duration(hours: 50)), '50h 00m');
    });

    test('gaps say the seconds, and never "0s"', () {
      expect(gapLabel(const Duration(seconds: 40)), '40s');
      expect(gapLabel(const Duration(milliseconds: 300)), '1s');
      expect(gapLabel(const Duration(minutes: 2, seconds: 10)), '2m 10s');
      expect(gapLabel(const Duration(minutes: 2, seconds: 5)), '2m 05s');
      expect(gapLabel(const Duration(minutes: 2)), '2m');
      expect(gapLabel(const Duration(hours: 1, minutes: 5)), '1h 05m');
    });

    test('from and to', () {
      String range(Session s, {bool running = false}) =>
          rangeLabel(summarizeSession(s, running: running, now: now), now: now);
      expect(range(session(events: const [])), '22:48 to 06:31');
      expect(
        range(session(
            end: night.add(const Duration(hours: 50)), events: const [])),
        '22:48 to 00:48 on Wed 30 Dec',
      );
      expect(range(session(running: true, events: const []), running: true),
          'Since 22:48');
      expect(range(session(running: true, events: const [])),
          'From 22:48, end not recorded');
      expect(
        range(session(
            end: night.subtract(const Duration(hours: 1)), events: const [])),
        'From 22:48, the clock changed',
      );
    });

    test('how many this month', () {
      Session on(DateTime d) => session(start: d, end: d, events: const []);
      expect(
        monthLabel([
          on(night),
          on(DateTime(2026, 12, 1)),
          on(DateTime(2026, 11, 30)),
          on(DateTime(2025, 12, 5)),
        ], now: now),
        '2 in December',
      );
      expect(monthLabel([on(DateTime(2025, 12, 5))], now: now),
          '1 in December 2025');
      expect(monthLabel(const [], now: now), isNull);
    });
  });

  group('one room', () {
    final start = begin(night, ['a']);

    test('quiet night', () {
      expect(room(start), const SessionNote('No drops'));
    });

    test('one drop', () {
      expect(
        room([...start, lost('a', at(2, 14)), back('a', at(2, 14, 40))]),
        const SessionNote('Dropped at 02:14, back in 40s', trouble: true),
      );
    });

    test('several drops', () {
      expect(
        room([
          ...start,
          lost('a', at(1, 0)),
          back('a', at(1, 0, 30)),
          lost('a', at(2, 0)),
          back('a', at(2, 1)),
          lost('a', at(3, 0)),
          back('a', at(3, 0, 40)),
        ]),
        const SessionNote('3 drops, 2m 10s in all', trouble: true),
      );
    });

    test('gone at the end is never called back', () {
      final gone = [...start, lost('a', at(5, 50))];
      expect(room(gone).text, 'Dropped at 05:50, never came back');
      expect(room(gone, running: true, now: at(5, 55)).text,
          'Dropped at 05:50, not back yet');
      final again = [
        ...start,
        lost('a', at(1, 0)),
        back('a', at(1, 1)),
        lost('a', at(5, 50)),
      ];
      expect(room(again).text, '2 drops, gone since 05:50');
    });

    test('a length nobody knows is left out', () {
      expect(
        room([...start, lost('a', at(2, 50)), back('a', at(1, 55))]).text,
        'Dropped at 02:50, then came back',
      );
      expect(
        room([
          ...start,
          lost('a', at(2, 50)),
          back('a', at(1, 55)),
          lost('a', at(2, 10)),
          back('a', at(2, 10, 30)),
        ]).text,
        '2 drops, at least 30s in all',
      );
    });

    test('nothing written down is not "No drops"', () {
      expect(room(const []).text, 'Nothing recorded');
      expect(room([opened(night)]),
          const SessionNote('Never connected', trouble: true));
      expect(room([opened(night)], running: true, now: at(23, 0)).text,
          'Not connected yet');
    });

    test('connected late, added, removed', () {
      expect(
        room([opened(night), back('a', at(23, 50))]),
        const SessionNote('Connected at 23:50, no drops', trouble: true),
      );
      expect(
        room([
          opened(night),
          live('a', at(1, 30)),
          live('a', at(1, 30), 'added to mix'),
        ]),
        const SessionNote('Added at 01:30, no drops'),
      );
      final removed = event(HealthEventType.monitoringStopped, at(3, 0), 'a');
      expect(room([...start, removed]),
          const SessionNote('No drops, removed at 03:00'));
      expect(
        room([...start, lost('a', at(2, 14)), removed]).text,
        'Dropped at 02:14, then removed',
      );
    });

    test('an app that was closed is never "No drops"', () {
      final closed = [...start, opened(at(5, 30))];
      expect(
        room([...closed, live('a', at(5, 30, 4))]),
        const SessionNote('App was closed, back at 05:30', trouble: true),
      );
      expect(room(closed).text, 'App was closed, never came back');
      expect(
        room([
          ...start,
          lost('a', at(1, 0)),
          back('a', at(1, 1)),
          opened(at(5, 30)),
          live('a', at(5, 30, 4)),
        ]).text,
        'App was closed, and 1 drop',
      );
    });
  });

  group('the whole session', () {
    final start = begin(night, ['a', 'b']);

    test('rooms lost together count once', () {
      expect(whole(start), const SessionNote('No drops'));
      expect(
        whole([
          ...start,
          lost('a', at(2, 14)),
          lost('b', at(2, 14, 5)),
          back('a', at(2, 14, 20)),
          back('b', at(2, 14, 40)),
        ]),
        const SessionNote('Dropped at 02:14, back in 40s', trouble: true),
      );
    });

    test('a room that never connected comes first', () {
      expect(whole(begin(night, ['a'])).text, 'Big kid room never connected');
      expect(whole([opened(night)]).text, 'Never connected');
      expect(whole(begin(night, ['a']), running: true).text,
          'Big kid room is not connected yet');
      expect(whole(const []).text, 'Nothing recorded');
    });

    test('a closed app and a late room are said', () {
      expect(
        whole([
          ...start,
          opened(at(5, 30)),
          live('a', at(5, 30, 4)),
          live('b', at(5, 30, 6)),
        ]).text,
        'App was closed, back at 05:30',
      );
      expect(
        whole([...begin(night, ['a']), back('b', at(23, 50))]),
        const SessionNote('Big kid room connected at 23:50', trouble: true),
      );
    });

    test('a running session promises nothing while a room is not live', () {
      SessionNote? note(List<HealthEvent> events, {required bool healthy}) =>
          runningNote(
            summarizeSession(session(running: true, events: events),
                running: true, now: at(6, 0)),
            healthy: healthy,
          );
      final quiet = begin(night, ['a']);
      expect(note(quiet, healthy: true)?.text, 'No drops so far');
      expect(note(quiet, healthy: false), isNull);
      expect(note(const [], healthy: true), isNull);
      expect(note([...quiet, lost('a', at(5, 0))], healthy: false)?.text,
          'Dropped at 05:00, not back yet');
    });

    test('read out as a sentence', () {
      expect(
        spokenSession(
          summarizeSession(session(
            cameras: const [nursery, bigKid],
            events: [
              ...start,
              lost('a', at(2, 14)),
              back('a', at(2, 14, 40)),
            ],
          )),
          now: now,
        ),
        'Sun 27 Dec, 22:48 to 06:31, 7h 43m. '
        'Nursery: Dropped at 02:14, back in 40s. '
        'Big kid room: No drops.',
      );
    });
  });

  group('hours under the chart', () {
    test('even hours of the night', () {
      final ticks = axisTicks(night, at(6, 31), max: 5);
      expect(ticks.map((t) => t.label), ['00', '02', '04', '06']);
      expect(ticks.first.position, closeTo(72 / 463, 0.001));
    });

    test('short, long and empty sessions', () {
      expect(
        axisTicks(night, night.add(const Duration(minutes: 25)), max: 5)
            .map((t) => t.label),
        ['22:50', '22:55', '23:00', '23:05', '23:10'],
      );
      final days = axisTicks(night, night.add(const Duration(days: 4)), max: 5);
      expect(days.map((t) => t.label), ['Mon', 'Tue', 'Wed', 'Thu']);
      expect(axisTicks(night, night, max: 5), isEmpty);
      expect(axisTicks(night, night.add(const Duration(seconds: 20)), max: 5),
          isEmpty);
      expect(axisTicks(night, at(6, 31), max: 0), isEmpty);
      expect(axisTicks(night, night.add(const Duration(days: 900)), max: 5),
          isEmpty);
    });
  });
}
