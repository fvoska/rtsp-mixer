import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/services/external_link_launcher.dart';
import 'package:rtsp_mixer/core/services/update_checker.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/about/screens/about_screen.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart'
    show storageProvider;

import '../../support/logging.dart';
import 'news_fixtures.dart';

class _GitHub extends UpdateChecker {
  AppUpdate? latest;
  int asked = 0;

  /// Made on first use, so that it belongs to the clock of the test.
  late final answers = Completer<void>();

  @override
  Future<AppUpdate?> fetchLatestRelease() async {
    asked++;
    await answers.future;
    return latest;
  }
}

AppUpdate _release(String version) =>
    AppUpdate(version: version, releaseUrl: 'https://x/releases/$version');

void main() {
  installAppLoggerTestIsolation();

  late _GitHub github;
  late StorageService storage;
  late List<Uri> opened;

  setUp(() {
    runVersion('2.7.0');
    github = _GitHub();
    storage = StorageService.inMemory();
    opened = [];
    externalLinkOpener = (uri) async {
      opened.add(uri);
      return true;
    };
  });
  tearDown(() => externalLinkOpener = defaultExternalLinkOpener);

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        storageProvider.overrideWithValue(storage),
        updateCheckerProvider.overrideWithValue(github),
      ],
      child: const MaterialApp(home: AboutScreen()),
    ));
    await tester.pump();
  }

  final row = find.text('Check for updates');

  testWidgets('says that this is the newest version', (tester) async {
    github.latest = _release('2.7.0');
    await pump(tester);
    expect(find.text('See if there is a newer version'), findsOneWidget);

    await tester.tap(row);
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    await tester.tap(row);
    await tester.pump();
    expect(github.asked, 1);

    github.answers.complete();
    await tester.pumpAndSettle();
    expect(find.text('This is the newest version'), findsOneWidget);
  });

  testWidgets('says when it could not find out', (tester) async {
    github.answers.complete();
    await pump(tester);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Could not check. Is this phone online?'), findsOneWidget);
  });

  testWidgets('leads to a newer version, also one that was dismissed',
      (tester) async {
    await storage.write(kDismissedUpdateVersionKey, '2.8.0');
    github
      ..latest = _release('2.8.0')
      ..answers.complete();
    await pump(tester);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Roomtone 2.8.0 is available. Tap to download.'),
        findsOneWidget);

    await tester.tap(row);
    await tester.pump();
    expect(opened, [Uri.parse('https://x/releases/2.8.0')]);
    expect(github.asked, 1);
  });

  testWidgets('may be left while it checks', (tester) async {
    await pump(tester);
    await tester.tap(row);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    github.answers.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
