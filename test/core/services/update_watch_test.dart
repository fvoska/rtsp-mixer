import 'dart:async';

import 'package:flutter/services.dart' show StringCodec;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/services/update_checker.dart';
import 'package:rtsp_mixer/core/services/update_watch.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart'
    show storageProvider;

import '../../features/about/news_fixtures.dart';
import '../../support/logging.dart';

AppUpdate _release(String version) =>
    AppUpdate(version: version, releaseUrl: 'https://x/releases/$version');

/// GitHub with [latest] as its newest release; null is a failure.
class _GitHub extends UpdateChecker {
  AppUpdate? latest = _release('2.6.0');
  int asked = 0;
  Completer<void>? answers;

  @override
  Future<AppUpdate?> fetchLatestRelease() async {
    asked++;
    await answers?.future;
    return latest;
  }
}

void main() {
  installAppLoggerTestIsolation();
  setUp(() => runVersion('2.6.0'));

  late _GitHub github;
  late StorageService storage;
  late Duration clockOff;

  /// Runs [body] with a watch that has made its check at the start.
  void watch(
    String what,
    Future<void> Function(WidgetTester, ProviderContainer) body, {
    AppUpdate? first,
    bool fails = false,
    String? dismissed,
    bool enabled = true,
  }) {
    testWidgets(what, (tester) async {
      github = _GitHub();
      if (first != null || fails) github.latest = first;
      storage = StorageService.inMemory();
      clockOff = Duration.zero;
      if (dismissed != null) {
        await storage.write(kDismissedUpdateVersionKey, dismissed);
      }
      final container = ProviderContainer(overrides: [
        storageProvider.overrideWithValue(storage),
        updateCheckerProvider.overrideWithValue(github),
        updateWatchEnabledProvider.overrideWithValue(enabled),
        updateClockProvider
            .overrideWithValue(() => tester.binding.clock.now().add(clockOff)),
      ]);
      container.listen(updateWatchProvider, (_, _) {});
      await tester.pump();
      try {
        await body(tester, container);
      } finally {
        container.dispose();
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }
    });
  }

  void hide(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  Future<void> show(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  UpdateStatus status(ProviderContainer c) => c.read(updateWatchProvider);

  group('on screen', () {
    watch('checks at the start and every six hours', (tester, _) async {
      expect(github.asked, 1);
      await tester.pump(const Duration(hours: 5, minutes: 59));
      expect(github.asked, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(github.asked, 2);
      await tester.pump(const Duration(hours: 6));
      expect(github.asked, 3);
    });

    watch('tries again after a quarter of an hour when it failed',
        (tester, _) async {
      await tester.pump(const Duration(minutes: 14));
      expect(github.asked, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(github.asked, 2);
    }, fails: true);
  });

  group('off the screen', () {
    watch('checks nothing', (tester, _) async {
      hide(tester);
      await tester.pump(const Duration(hours: 24));
      expect(github.asked, 1);
    });

    watch('a check on its way plans no other', (tester, c) async {
      github.answers = Completer();
      final checking = c.read(updateWatchProvider.notifier).check();
      await tester.pump();
      hide(tester);
      github.answers!.complete();
      await checking;
      await tester.pump(const Duration(hours: 24));
      expect(github.asked, 2);
    });
  });

  group('back on screen', () {
    watch('checks after more than an hour', (tester, _) async {
      hide(tester);
      await tester.pump(const Duration(minutes: 59));
      await show(tester);
      expect(github.asked, 1);
      hide(tester);
      await tester.pump(const Duration(minutes: 2));
      await show(tester);
      expect(github.asked, 2);
    });

    watch('goes on with the six hours', (tester, _) async {
      hide(tester);
      await tester.pump(const Duration(minutes: 30));
      await show(tester);
      await tester.pump(const Duration(hours: 5, minutes: 29));
      expect(github.asked, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(github.asked, 2);
    });

    watch('tries again soon after a failure', (tester, _) async {
      hide(tester);
      await tester.pump(const Duration(minutes: 2));
      await show(tester);
      expect(github.asked, 2);
    }, fails: true);

    // The way the engine tells it: the window is gone, the session and with it
    // the app lives on, and in the morning there is a new window.
    watch('checks after Android closed the window', (tester, _) async {
      Future<void> send(String state) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
              'flutter/lifecycle',
              const StringCodec().encodeMessage('AppLifecycleState.$state'),
              (_) {});
      for (final state in ['inactive', 'paused', 'detached']) {
        await send(state);
      }
      await tester.pump(const Duration(hours: 9));
      expect(github.asked, 1);
      await send('resumed');
      await tester.pump();
      expect(github.asked, 2);
      await tester.pump(const Duration(hours: 6));
      expect(github.asked, 3);
    });

    watch('checks when the clock was set back', (tester, _) async {
      hide(tester);
      clockOff = const Duration(days: -1);
      await tester.pump(const Duration(minutes: 5));
      await show(tester);
      expect(github.asked, 2);
    });
  });

  group('a new version', () {
    watch('stays offered through a failure and gives way to a newer one',
        (tester, c) async {
      expect(status(c).offered?.version, '2.7.0');
      github.latest = null;
      await tester.pump(const Duration(hours: 6));
      expect(github.asked, 2);
      expect(status(c).offered?.version, '2.7.0');
      github.latest = _release('2.8.0');
      await tester.pump(const Duration(minutes: 15));
      expect(status(c).offered?.version, '2.8.0');
    }, first: _release('2.7.0'));

    watch('that was dismissed is known but not offered', (tester, c) async {
      c.read(updateWatchProvider.notifier).dismiss();
      await tester.pump();
      expect(status(c).offered, isNull);
      expect(status(c).newer?.version, '2.7.0');
      expect(await storage.read(kDismissedUpdateVersionKey), '2.7.0');
      await tester.pump(const Duration(hours: 6));
      expect(status(c).offered, isNull);
      github.latest = _release('2.8.0');
      await tester.pump(const Duration(hours: 6));
      expect(status(c).offered?.version, '2.8.0');
    }, first: _release('2.7.0'));

    testWidgets('dismissed in an earlier run is not offered for a moment',
        (tester) async {
      final storage = StorageService.inMemory();
      await storage.write(kDismissedUpdateVersionKey, '2.7.0');
      final c = ProviderContainer(overrides: [
        storageProvider.overrideWithValue(storage),
        updateCheckerProvider
            .overrideWithValue(_GitHub()..latest = _release('2.7.0')),
        updateWatchEnabledProvider.overrideWithValue(true),
      ]);
      final offered = <AppUpdate?>[];
      c.listen(updateWatchProvider, (_, next) => offered.add(next.offered));
      await tester.pump();
      expect(c.read(updateWatchProvider).newer?.version, '2.7.0');
      expect(offered, everyElement(isNull));
      c.dispose();
    });
  });

  group('by hand', () {
    watch('says how it went', (tester, c) async {
      final watch = c.read(updateWatchProvider.notifier);
      expect(github.asked, 0, reason: 'nothing by itself when disabled');
      expect(await watch.check(), UpdateAnswer.current);
      github.latest = _release('2.7.0');
      expect(await watch.check(), UpdateAnswer.newer);
      github.latest = null;
      expect(await watch.check(), UpdateAnswer.failed);
      await tester.pump(const Duration(hours: 24));
      expect(github.asked, 3);
    }, enabled: false);

    watch('twice at once asks once', (tester, c) async {
      final watch = c.read(updateWatchProvider.notifier);
      github.answers = Completer();
      final answers = Future.wait([watch.check(), watch.check()]);
      await tester.pump();
      github.answers!.complete();
      expect(await answers, [UpdateAnswer.current, UpdateAnswer.current]);
      expect(github.asked, 2);
    });
  });
}
