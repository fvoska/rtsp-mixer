import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/sessions/models/session_summary.dart';
import 'package:rtsp_mixer/features/sessions/widgets/session_timeline.dart';

import 'session_fixtures.dart';

List<TimelinePart> _parts(SessionSummary s, double width) =>
    timelineParts(s.rooms.first.stretches, width, minDrop: 6);

void main() {
  test('parts follow the clock', () {
    final parts = _parts(
      summarizeSession(session(
        end: night.add(const Duration(hours: 10)),
        events: [
          live('a', night),
          lost('a', night.add(const Duration(hours: 5))),
          back('a', night.add(const Duration(hours: 6))),
        ],
      )),
      300,
    );
    expect(parts.map((p) => p.kind),
        [StretchKind.live, StretchKind.dropped, StretchKind.live]);
    expect(parts[1].left, closeTo(150, 0.01));
    expect(parts[1].right, closeTo(180, 0.01));
    expect(parts.last.right, 300);
  });

  test('a short drop is still wide enough to see, also at the edge', () {
    for (final when in [at(2, 14), at(6, 30, 59)]) {
      final parts = _parts(
        summarizeSession(session(events: [
          ...begin(night, ['a']),
          lost('a', when),
          back('a', when.add(const Duration(seconds: 1))),
        ])),
        300,
      );
      final drop = parts.singleWhere((p) => p.kind == StretchKind.dropped);
      expect(drop.right - drop.left, closeTo(6, 0.01));
      expect(drop.right, lessThanOrEqualTo(300));
    }
  });

  test('many short drops do not fill the whole night', () {
    final parts = _parts(
      summarizeSession(session(events: [
        ...begin(night, ['a']),
        for (var i = 0; i < 90; i++) ...[
          lost('a', night.add(Duration(minutes: 5 * i + 5))),
          back('a', night.add(Duration(minutes: 5 * i + 5, seconds: 2))),
        ],
      ])),
      300,
    );
    final red = parts
        .where((p) => p.kind == StretchKind.dropped)
        .fold(0.0, (sum, p) => sum + p.right - p.left);
    expect(red, lessThan(100));
  });

  test('a session without any width fills the bar with one part', () {
    final s = summarizeSession(session(end: night, events: const []));
    final parts = _parts(s, 300);
    expect(parts.single.left, 0);
    expect(parts.single.right, 300);
    expect(_parts(s, 0), isEmpty);
    expect(timelineParts(const [], 300, minDrop: 6), isEmpty);
  });

  testWidgets('both drawings paint every kind of night', (tester) async {
    final nights = [
      session(end: night, events: const []),
      session(events: begin(night, ['a'])),
      session(events: [
        ...begin(night, ['a']),
        lost('a', at(1, 0)),
        back('a', at(3, 0)),
        opened(at(5, 0)),
        live('a', at(5, 1)),
        lost('a', at(6, 0)),
      ]),
    ];
    for (final s in nights) {
      for (final width in [0.0, 3.0, 300.0]) {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: width,
              child: Column(children: [
                TapeTimeline(room: summarizeSession(s).rooms.single),
                ChartTimeline(
                  room: summarizeSession(s).rooms.single,
                  live: Colors.teal,
                  dropped: Colors.red,
                  quiet: Colors.grey,
                  background: Colors.white,
                ),
              ]),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
