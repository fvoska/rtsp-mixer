import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/sessions/models/session_summary.dart';

import 'session_fixtures.dart';

/// Stretches must cover the whole window, in order and without holes.
void expectWhole(SessionSummary s) {
  for (final room in s.rooms) {
    expect(room.stretches.first.from, s.from, reason: room.name);
    expect(room.stretches.last.to, s.to, reason: room.name);
    for (var i = 1; i < room.stretches.length; i++) {
      expect(room.stretches[i].from, room.stretches[i - 1].to);
    }
    for (final part in room.stretches) {
      expect(part.to.isBefore(part.from), isFalse);
    }
  }
}

void main() {
  test('a quiet night has no drops and lasts from start to stop', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: begin(night, ['a', 'b']),
    ));
    expect(s.length, const Duration(hours: 7, minutes: 43));
    expect(s.running, isFalse);
    expect(s.rooms.map((r) => r.name), ['Nursery', 'Big kid room']);
    expect(s.rooms.every((r) => r.drops.isEmpty && r.heard), isTrue);
    expect(s.outages, isEmpty);
    expectWhole(s);
    expect(s.rooms.first.stretches.last.kind, StretchKind.live);
  });

  test('a drop knows when it happened and how long it took', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      lost('a', at(2, 14)),
      event(HealthEventType.reconnectAttempt, at(2, 14, 1), 'a'),
      lost('a', at(2, 14, 20)),
      back('a', at(2, 14, 40)),
    ]));
    final drop = s.rooms.single.drops.single;
    expect(drop.at, at(2, 14));
    expect(drop.length, const Duration(seconds: 40));
    expect(drop.ending, DropEnding.back);
    expect(
      s.rooms.single.stretches.map((p) => p.kind),
      [
        StretchKind.off,
        StretchKind.live,
        StretchKind.dropped,
        StretchKind.live,
      ],
    );
    expectWhole(s);
  });

  test('a stream that is reopened on purpose is a drop too', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      event(HealthEventType.driftResync, at(1, 0), 'a'),
      event(HealthEventType.reconnectAttempt, at(1, 0), 'a'),
      back('a', at(1, 0, 3)),
    ]));
    expect(s.rooms.single.drops.single.length, const Duration(seconds: 3));
  });

  test('sound that came too late was not heard, though the line held', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      event(HealthEventType.driftResync, at(1, 0, 20), 'a', missedDetail(13.6)),
      event(HealthEventType.driftResync, at(3, 0), 'a', missedDetail(27.4)),
    ]));
    final room = s.rooms.single;
    expect(room.drops.map((d) => d.length!.inMilliseconds), [13600, 27400]);
    expect(room.drops.first.until, at(1, 0, 20));
    expect(room.drops.first.ending, DropEnding.back);
    expect(room.stretches.last.kind, StretchKind.live);
    expectWhole(s);
  });

  test('a gap that led to a new connection is one drop', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      event(HealthEventType.driftResync, at(1, 0, 10), 'a', missedDetail(6.5)),
      event(HealthEventType.reconnectAttempt, at(1, 0, 10), 'a'),
      back('a', at(1, 0, 11)),
      // Much later: another matter.
      lost('a', at(2, 0)),
      back('a', at(2, 0, 4)),
    ]));
    final room = s.rooms.single;
    expect(room.drops.map((d) => d.length!.inMilliseconds), [7500, 4000]);
    expect(room.stretches.last.kind, StretchKind.live);
    expectWhole(s);
  });

  test('drops of several rooms at once are one outage', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: [
        ...begin(night, ['a', 'b']),
        lost('a', at(2, 0)),
        lost('b', at(2, 0, 10)),
        back('a', at(2, 0, 30)),
        back('b', at(2, 1)),
        lost('b', at(4, 0)),
        back('b', at(4, 0, 5)),
      ],
    ));
    expect(s.rooms.first.drops, hasLength(1));
    expect(s.rooms.last.drops, hasLength(2));
    expect(s.outages, hasLength(2));
    expect(s.outages.first.at, at(2, 0));
    expect(s.outages.first.length, const Duration(minutes: 1));
    expect(s.outages.first.ending, DropEnding.back);
    expect(s.outages.last.length, const Duration(seconds: 5));
  });

  test('a drop still open at the end lasts until the end', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      lost('a', at(5, 50)),
      event(HealthEventType.monitoringStopped, at(6, 31)),
    ]));
    final drop = s.rooms.single.drops.single;
    expect(drop.ending, DropEnding.open);
    expect(drop.at, at(5, 50));
    expect(drop.length, const Duration(minutes: 41));
    expect(s.outages.single.ending, DropEnding.open);
    expect(s.rooms.single.stretches.last.kind, StretchKind.dropped);
    expectWhole(s);
  });

  test('one room still gone keeps a shared outage open', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: [
        ...begin(night, ['a', 'b']),
        lost('a', at(5, 50)),
        lost('b', at(5, 51)),
        back('b', at(5, 52)),
      ],
    ));
    expect(s.outages.single.ending, DropEnding.open);
  });

  test('events outside the session are drawn at its edges', () {
    final s = summarizeSession(session(events: [
      opened(night),
      live('a', night.subtract(const Duration(hours: 1))),
      lost('a', at(6, 40)),
      back('a', at(6, 45)),
    ]));
    expectWhole(s);
    final drop = s.rooms.single.drops.single;
    expect(drop.at, at(6, 31));
    expect(drop.length, isNull, reason: 'it did not happen in this window');
  });

  test('a clock set back during a drop leaves its length unknown', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      lost('a', at(2, 50)),
      back('a', at(1, 55)),
      lost('a', at(2, 10)),
      back('a', at(2, 10, 30)),
    ]));
    expectWhole(s);
    final drops = s.rooms.single.drops;
    expect(drops, hasLength(2));
    expect(drops.first.length, isNull);
    expect(drops.last.length, const Duration(seconds: 30));
    expect(s.length, const Duration(hours: 7, minutes: 43));
  });

  test('a session that ends before it starts has no length', () {
    final s = summarizeSession(session(
      end: night.subtract(const Duration(hours: 1)),
      events: [
        ...begin(night, ['a']),
        lost('a', night.add(const Duration(minutes: 5))),
        back('a', night.add(const Duration(minutes: 6))),
      ],
    ));
    expect(s.length, isNull);
    expect(s.to, night.add(const Duration(minutes: 6)));
    expectWhole(s);
  });

  test('shorter than a minute, zero length and longer than a day', () {
    final short = summarizeSession(session(
      end: night.add(const Duration(seconds: 20)),
      events: begin(night, ['a']),
    ));
    expect(short.length, const Duration(seconds: 20));
    expectWhole(short);

    final none = summarizeSession(session(end: night, events: const []));
    expect(none.length, Duration.zero);
    expectWhole(none);

    final long = summarizeSession(session(
      end: night.add(const Duration(hours: 50)),
      events: begin(night, ['a']),
    ));
    expect(long.length, const Duration(hours: 50));
    expectWhole(long);
  });

  test('no events at all is not the same as no drops', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: const [],
    ));
    expect(s.recorded, isFalse);
    expect(s.rooms, hasLength(2));
    expect(s.rooms.any((r) => r.heard), isFalse);
    expectWhole(s);
  });

  test('a room that never connected is not heard', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: [
        ...begin(night, ['a']),
        event(HealthEventType.reconnectAttempt, at(22, 49), 'b'),
        lost('b', at(22, 50)),
      ],
    ));
    expect(s.recorded, isTrue);
    expect(s.rooms.last.heard, isFalse);
    expect(s.rooms.last.drops, isEmpty);
    expect(s.rooms.last.stretches.single.kind, StretchKind.off);
  });

  test('a camera added half-way starts there, without a drop', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: [
        ...begin(night, ['a']),
        live('b', at(1, 30)),
        live('b', at(1, 30), 'added to mix'),
      ],
    ));
    final room = s.rooms.last;
    expect(room.addedAt, at(1, 30));
    expect(room.liveFrom, at(1, 30));
    expect(room.drops, isEmpty);
    expect(room.stretches.map((p) => p.kind),
        [StretchKind.off, StretchKind.live]);
    expect(s.rooms.first.addedAt, isNull);
  });

  test('a camera added while unreachable is live only once it connects', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: [
        ...begin(night, ['a']),
        event(HealthEventType.reconnectAttempt, at(1, 30), 'b'),
        live('b', at(1, 30), 'added to mix'),
        back('b', at(1, 40)),
      ],
    ));
    expect(s.rooms.last.liveFrom, at(1, 40));
    expect(s.rooms.last.addedAt, at(1, 30));
  });

  test('a removed camera ends there, and can come back', () {
    final s = summarizeSession(session(
      cameras: const [nursery, bigKid],
      events: [
        ...begin(night, ['a', 'b']),
        event(HealthEventType.monitoringStopped, at(23, 0), 'b'),
        lost('a', at(1, 0)),
        event(HealthEventType.monitoringStopped, at(1, 5), 'a'),
        live('b', at(3, 0)),
        live('b', at(3, 0), 'added to mix'),
      ],
    ));
    final [a, b] = s.rooms;
    expect(a.removedAt, at(1, 5));
    expect(a.drops.single.ending, DropEnding.removed);
    expect(a.drops.single.length, const Duration(minutes: 5));
    expect(a.stretches.last.kind, StretchKind.off);
    expect(b.removedAt, isNull);
    expect(b.addedAt, isNull, reason: 'it was there from the start');
    expect(b.drops, isEmpty);
    expect(b.stretches.map((p) => p.kind), [
      StretchKind.off,
      StretchKind.live,
      StretchKind.off,
      StretchKind.live,
    ]);
  });

  // When Android kills the app nothing is written; the same session goes on
  // when the app is opened again. That time must never look like listening.
  test('an app that was closed leaves an unknown stretch', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      lost('a', at(23, 0)),
      back('a', at(23, 1)),
      opened(at(5, 30)),
      live('a', at(5, 30, 4)),
    ]));
    final room = s.rooms.single;
    expect(room.closedUntil, at(5, 30, 4));
    expect(s.reopenedAt, at(5, 30));
    expect(room.drops, hasLength(1));
    final gap = room.stretches
        .singleWhere((p) => p.kind == StretchKind.unknown);
    expect(gap.from, at(23, 1), reason: 'the last thing that was written');
    expect(gap.to, at(5, 30, 4));
    expectWhole(s);
  });

  test('stopped, then started again before the session was closed', () {
    final s = summarizeSession(session(events: [
      ...begin(night, ['a']),
      event(HealthEventType.monitoringStopped, at(1, 0)),
      opened(at(2, 0)),
      live('a', at(2, 0, 3)),
    ]));
    expect(s.reopenedAt, isNull);
    expect(s.rooms.single.stretches.map((p) => p.kind), [
      StretchKind.off,
      StretchKind.live,
      StretchKind.off,
      StretchKind.live,
    ]);
    expect(s.rooms.single.drops, isEmpty);
  });

  test('a running session is measured to now', () {
    final s = summarizeSession(
      session(running: true, events: [
        ...begin(night, ['a']),
        lost('a', at(1, 0)),
      ]),
      running: true,
      now: at(1, 2),
    );
    expect(s.running, isTrue);
    expect(s.length, const Duration(hours: 2, minutes: 14));
    expect(s.rooms.single.drops.single.ending, DropEnding.open);
  });

  test('a finished session whose end was lost says so', () {
    final s = summarizeSession(session(
      running: true,
      events: [...begin(night, ['a']), lost('a', at(1, 0)), back('a', at(1, 1))],
    ));
    expect(s.length, isNull);
    expect(s.endKnown, isFalse);
    expect(s.to, at(1, 1));
  });

  test('a camera only the events know about is shown as well', () {
    final s = summarizeSession(session(
      cameras: const [nursery],
      events: [...begin(night, ['a']), live('c', at(1, 0))],
    ));
    expect(s.rooms.map((r) => r.name), ['Nursery', 'Room c']);
  });

  test('a nameless camera gets a name', () {
    final s = summarizeSession(session(
      cameras: const [(id: 'a', name: '  ')],
      events: begin(night, ['a']),
    ));
    expect(s.rooms.single.name, 'Camera');
  });
}
