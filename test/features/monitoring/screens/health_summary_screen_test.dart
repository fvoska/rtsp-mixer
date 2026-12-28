// 260514-siv: HealthSummaryScreen now takes a Session parameter instead of
// reading healthEventsProvider. The tests below were rewritten to construct
// Session fixtures directly. The old test that asserted on the in-flight
// "Monitoring just started" / "Session uptime" copy is replaced by tests on
// the new Session-driven empty / non-empty render paths.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/screens/health_summary_screen.dart';

HealthEvent _evt({
  required HealthEventType type,
  int tsMs = 0,
  String? cameraId,
  String? cameraName,
  String? detail,
}) =>
    HealthEvent(
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
      type: type,
      cameraId: cameraId,
      cameraName: cameraName,
      detail: detail,
    );

Session _session({
  required List<HealthEvent> events,
  DateTime? startedAt,
  DateTime? endedAt,
  List<({String id, String name})> cameras = const [],
}) {
  return Session(
    id: 'test-id',
    startedAt: startedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    endedAt: endedAt,
    events: events,
    cameras: cameras,
  );
}

Future<void> _pumpSummary(
  WidgetTester tester,
  Session session, {
  bool running = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark,
        home: HealthSummaryScreen(session: session, running: running),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  group('HealthSummaryScreen (MNTR-01, 260514-siv)', () {
    testWidgets('a session without a log says that nothing is known',
        (tester) async {
      await _pumpSummary(tester, _session(events: const []));
      expect(find.textContaining('Nothing was written down'), findsOneWidget);
    });

    testWidgets('only the running session shows its uptime', (tester) async {
      final session = _session(
        events: [_evt(type: HealthEventType.monitoringStarted, tsMs: 1000)],
      );
      await _pumpSummary(tester, session, running: true);
      expect(find.text('Uptime'), findsOneWidget);
      // Never closed is not the same as still running.
      await _pumpSummary(tester, session);
      expect(find.text('Uptime'), findsNothing);
    });

    testWidgets('a finished session shows how long it was', (tester) async {
      await _pumpSummary(
        tester,
        _session(
          events: [
            _evt(type: HealthEventType.monitoringStarted, tsMs: 0),
            _evt(type: HealthEventType.monitoringStopped, tsMs: 2580000),
          ],
          startedAt: DateTime.fromMillisecondsSinceEpoch(0),
          endedAt: DateTime.fromMillisecondsSinceEpoch(2580000),
        ),
      );
      expect(find.text('43m'), findsOneWidget);
      expect(find.text('Stopped'), findsOneWidget);
    });

    testWidgets('events list renders newest-on-top', (tester) async {
      await _pumpSummary(
        tester,
        _session(events: [
          _evt(
            type: HealthEventType.reconnectAttempt,
            tsMs: 1000,
            cameraId: 'cam1',
            cameraName: 'Nursery',
            detail: 'older-event',
          ),
          _evt(
            type: HealthEventType.reconnectAttempt,
            tsMs: 2000,
            cameraId: 'cam1',
            cameraName: 'Nursery',
            detail: 'newer-event',
          ),
        ]),
      );
      final older = find.text('older-event');
      final newer = find.text('newer-event');
      expect(older, findsOneWidget);
      expect(newer, findsOneWidget);
      final olderY = tester.getTopLeft(older).dy;
      final newerY = tester.getTopLeft(newer).dy;
      expect(newerY, lessThan(olderY),
          reason: 'newer must render above older (reversed data)');
    });

    testWidgets('an event of no room stands alone', (tester) async {
      await _pumpSummary(
        tester,
        _session(events: [
          _evt(type: HealthEventType.wifiDropped, tsMs: 1000),
        ]),
      );
      expect(find.text('WiFi lost'), findsOneWidget);
    });

    testWidgets('events are told in words for people',
        (tester) async {
      await _pumpSummary(
        tester,
        _session(events: [
          _evt(
              type: HealthEventType.reconnectAttempt,
              tsMs: 1000,
              cameraName: 'Nursery'),
          _evt(
              type: HealthEventType.reconnectSuccess,
              tsMs: 2000,
              cameraName: 'Nursery'),
          _evt(
              type: HealthEventType.alertFired,
              tsMs: 3000,
              cameraName: 'Nursery'),
          _evt(
              type: HealthEventType.zombieDetected,
              tsMs: 4000,
              cameraName: 'Nursery',
              detail: 'PTS stall + buffering stuck'),
        ]),
      );
      expect(find.text('Nursery: trying again'), findsOneWidget);
      expect(find.text('Nursery: back again'), findsOneWidget);
      expect(find.text('Nursery: alert sent after 5 minutes without sound'),
          findsOneWidget);
      expect(
          find.text('Nursery: connected, but no sound came'), findsOneWidget);
      // detail rendered on its own line
      expect(find.text('PTS stall + buffering stuck'), findsOneWidget);
    });
  });
}
