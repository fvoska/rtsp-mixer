import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/save_log.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/screens/session_log_screen.dart';
import 'package:rtsp_mixer/features/monitoring/services/session_log.dart';
import 'package:rtsp_mixer/features/sessions/helpers/session_report.dart';

import '../../../support/logging.dart';
import '../../sessions/session_fixtures.dart';

class _Logs extends SessionLog {
  _Logs(this.text) : super(about: () async => 'a test');
  final String? text;
  @override
  Future<String?> read(String id) async => text;
}

void main() {
  installAppLoggerTestIsolation();
  final one = session(events: [
    ...begin(night, ['a']),
    event(HealthEventType.streamError, at(1, 0), 'a',
        'open rtsp://me:pw@10.0.0.7/s failed'),
  ]);

  test('a report has the session, its events and its log, and no password',
      () {
    final text = sessionReport(one, log: 'x [MPV] hello\n', about: 'an app');
    expect(text, contains('From 2026-12-27 22:48:00 to 2026-12-28 06:31:00'));
    expect(text, contains('Room: Nursery (a)'));
    expect(text, contains('2026-12-28 01:00:00  streamError  Room a  open rtsp://***@10.0.0.7/s failed'));
    expect(text, contains('[MPV] hello'));
    expect(text, contains('an app'));
    expect(sessionReport(one), contains('No log was kept'));
    expect(sessionReportName(one), 'roomtone-2026-12-27-2248.txt');
  });

  Future<List<(String, String)>> open(WidgetTester tester, String? log) async {
    final saved = <(String, String)>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sessionLogProvider.overrideWithValue(_Logs(log)),
        textSaverProvider.overrideWithValue((name, text) async {
          saved.add((name, text));
          return '/x/$name';
        }),
      ],
      child: MaterialApp(
          theme: ToyTheme.night, home: SessionLogScreen(session: one)),
    ));
    await tester.pump();
    await tester.pump();
    return saved;
  }

  testWidgets('shows the lines, filters them and saves all of them',
      (tester) async {
    final saved = await open(
        tester,
        '2026-12-28 01:00:00.100 [AUDIO] sound\n'
        '2026-12-28 01:00:01.100 [DRIFT] skipping 13.4s\n');
    expect(find.text('01:00:00.100 [AUDIO] sound'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'drift');
    await tester.pump();
    expect(find.textContaining('[AUDIO]'), findsNothing);
    await tester.tap(find.text('Save to a file'));
    await tester.pumpAndSettle();
    expect(saved.single.$1, 'roomtone-2026-12-27-2248.txt');
    expect(saved.single.$2, contains('[AUDIO] sound'));
    expect(find.text('Log saved'), findsOneWidget);
  });

  testWidgets('an older session still has its events to save', (tester) async {
    final saved = await open(tester, null);
    expect(find.textContaining('No log was kept'), findsOneWidget);
    await tester.tap(find.text('Save to a file'));
    await tester.pumpAndSettle();
    expect(saved.single.$2, contains('streamError'));
  });
}
