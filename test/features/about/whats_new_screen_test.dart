import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/about/providers/whats_new_provider.dart';
import 'package:rtsp_mixer/features/about/screens/whats_new_screen.dart';
import 'package:rtsp_mixer/features/landing/models/start_page.dart';
import 'package:rtsp_mixer/features/onboarding/providers/setup_gate.dart';

import '../../support/logging.dart';
import '../onboarding/setup_harness.dart';
import 'news_fixtures.dart';

void main() {
  installAppLoggerTestIsolation();
  setUpAll(loadSetupFonts);
  setUp(() => runVersion('2.3.0'));

  const updated = {
    ...SetupHarness.consoleUser,
    'onboarding_done': 'true',
    kLastVersionKey: '2.1.0',
  };

  SetupHarness app(Map<String, String> stored, {String? changelog}) =>
      SetupHarness(
          stored: stored, changelog: () async => changelog ?? newsChangelog);

  Map<String, String> opensWith(StartPage page) => {
        ...updated,
        'app_settings': jsonEncode({'startPage': startPageToName(page)}),
      };

  final page = find.byType(WhatsNewScreen);

  testWidgets('stands before the app once after an update', (tester) async {
    final a = app(updated);
    await a.open(tester);
    expect(a.location, '/whats-new');
    expect(find.text('What\'s new in 2.3.0'), findsOneWidget);
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('New'), lessThan(y('Add C')));
    expect(y('Add C'), lessThan(y('Add B')));
    expect(y('Add B'), lessThan(y('Fixed')));
    expect(y('Fixed'), lessThan(y('Repair F')));

    await tester.tapOn('Continue');
    expect(page, findsNothing);
    expect(a.location, '/monitoring');

    await a.reopen(tester);
    expect(page, findsNothing);
    expect(a.location, '/monitoring');
    await a.close(tester);
  });

  testWidgets('Skip and the back button lead into the app', (tester) async {
    final a = app(updated);
    await a.open(tester);
    await tester.tapOn('Skip');
    expect(a.location, '/monitoring');
    await a.close(tester);

    final b = app(updated);
    await b.open(tester);
    expect(page, findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(b.location, '/monitoring');
    await b.close(tester);
  });

  testWidgets('leads to what the app opens with', (tester) async {
    for (final (start, location) in [
      (StartPage.landing, '/landing'),
      (StartPage.microphone, '/landing/microphone'),
    ]) {
      final a = app(opensWith(start));
      await a.open(tester);
      expect(page, findsOneWidget, reason: start.name);
      await tester.tapOn('Continue');
      expect(a.location, location);
      await a.close(tester);
    }
  });

  testWidgets('comes after the question for the look', (tester) async {
    final a = app(SetupHarness.consoleUser);
    await a.open(tester);
    expect(a.location, '/welcome');
    expect(page, findsNothing);
    a.container.read(setupGateProvider.notifier).finish();
    await settle(tester);
    expect(page, findsOneWidget);
    await a.close(tester);
  });

  testWidgets('never stands before a session that goes on', (tester) async {
    final a = app({
      ...updated,
      'selected_cameras': '["a"]',
      'was_monitoring': 'true',
    });
    await a.open(tester);
    expect(a.location, '/monitoring');
    expect(page, findsNothing);
    await a.close(tester);
  });

  testWidgets('is not for a new install', (tester) async {
    final a = app(const {});
    await a.open(tester);
    a.container.read(setupGateProvider.notifier).finish();
    await settle(tester);
    expect(page, findsNothing);
    await a.close(tester);
  });

  testWidgets('keeps Continue on screen under a long list', (tester) async {
    final a = app(updated,
        changelog: '## [2.3.0](https://x) (2026-12-29)\n\n### Features\n\n'
            '${[for (var i = 0; i < 40; i++) '* change number $i, which '
                'takes a few more words than others'].join('\n')}');
    await a.open(tester, size: const Size(320, 480), textScale: 2);
    expect(tester.takeException(), isNull);
    final key = tester.getRect(find.byType(FilledButton));
    expect(key.bottom, lessThanOrEqualTo(480));
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(a.location, '/monitoring');
    await a.close(tester);
  });
}
