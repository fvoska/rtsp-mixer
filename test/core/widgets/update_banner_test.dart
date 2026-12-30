import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/services/external_link_launcher.dart';
import 'package:rtsp_mixer/core/services/update_checker.dart';
import 'package:rtsp_mixer/core/services/update_watch.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/widgets/update_banner.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart'
    show storageProvider;

import '../../support/logging.dart';

const _update = AppUpdate(
  version: '1.15.0',
  releaseUrl: 'https://github.com/fvoska/rtsp-mixer/releases/tag/v1.15.0',
);

/// Knows of [_first] without asking anybody.
class _Watch extends UpdateWatch {
  _Watch(this._first);
  final AppUpdate? _first;

  @override
  UpdateStatus build() =>
      UpdateStatus(currentVersion: '1.14.0', latest: _first);

  void find(AppUpdate update) => state = UpdateStatus(
        currentVersion: state.currentVersion,
        latest: update,
        dismissed: state.dismissed,
      );
}

void main() {
  installAppLoggerTestIsolation();

  late List<Uri> opened;
  late StorageService storage;

  setUp(() {
    opened = [];
    storage = StorageService.inMemory();
    externalLinkOpener = (uri) async {
      opened.add(uri);
      return true;
    };
  });

  tearDown(() {
    externalLinkOpener = defaultExternalLinkOpener;
  });

  Future<void> pump(WidgetTester tester, AppUpdate? update) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(storage),
          updateWatchProvider.overrideWith(() => _Watch(update)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Column(children: [UpdateBanner()])),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('names the available version', (tester) async {
    await pump(tester, _update);

    expect(find.byType(UpdateBanner), findsOneWidget);
    expect(find.textContaining('1.15.0'), findsOneWidget);
  });

  testWidgets('the download action opens the update URL exactly once',
      (tester) async {
    await pump(tester, _update);

    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();

    expect(opened, [Uri.parse(_update.downloadUrl)]);
  });

  testWidgets('dismissing removes the strip in the same frame', (tester) async {
    await pump(tester, _update);
    expect(find.textContaining('1.15.0'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();

    expect(find.textContaining('1.15.0'), findsNothing);
    expect(find.text('Download'), findsNothing);
    expect(tester.getSize(find.byType(UpdateBanner)), Size.zero);
  });

  testWidgets('dismissing records the version so it stays hidden',
      (tester) async {
    await pump(tester, _update);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();

    expect(await storage.read(kDismissedUpdateVersionKey), '1.15.0');
  });

  testWidgets('renders nothing when there is no update', (tester) async {
    await pump(tester, null);

    expect(find.byType(UpdateBanner), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(tester.getSize(find.byType(UpdateBanner)), Size.zero);
  });

  testWidgets('a newer version shows without a restart, also after a dismissal',
      (tester) async {
    await pump(tester, null);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(UpdateBanner)));
    final watch = container.read(updateWatchProvider.notifier) as _Watch;

    watch.find(_update);
    await tester.pump();
    expect(find.textContaining('1.15.0'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();
    watch.find(const AppUpdate(version: '1.16.0', releaseUrl: 'https://x/y'));
    await tester.pump();
    expect(find.textContaining('1.16.0'), findsOneWidget);
  });

  testWidgets('a non-http(s) download target offers no download action',
      (tester) async {
    // Inert beats fake-tappable: the same rule the changelog links follow.
    await pump(
      tester,
      const AppUpdate(version: '1.15.0', releaseUrl: 'javascript:alert(1)'),
    );

    expect(find.textContaining('1.15.0'), findsOneWidget);
    expect(find.text('Download'), findsNothing);
    expect(opened, isEmpty);
  });
}
