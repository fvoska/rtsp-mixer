import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/monitoring/models/output_loss.dart';
import 'package:rtsp_mixer/features/settings/screens/appearance_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/listening_settings_screen.dart';

import '../../support/logging.dart';

/// Settings only Android can honour: the launcher icon and what happens when
/// headphones or a car disconnect.
void main() {
  installAppLoggerTestIsolation();

  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, Widget page, {double width = 390}) async {
    tester.view.physicalSize = Size(width, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: ToyTheme.night, home: page),
      ),
    );
    await tester.pump();
  }

  const android = TargetPlatformVariant({TargetPlatform.android});

  test('defaults and damaged values keep the sound on', () {
    expect(const AppSettings().outputLoss, OutputLoss.keepPlaying);
    expect(const AppSettings().matchLauncher, isTrue);
    expect(const AppSettings().warnLowVolume, isTrue);
    expect(
        AppSettings.fromJson(
                const AppSettings(warnLowVolume: false).toJson())
            .warnLowVolume,
        isFalse);
    for (final raw in [null, 3, 'loud']) {
      final s = AppSettings.fromJson({'outputLoss': raw, 'matchLauncher': raw});
      expect(s.outputLoss, OutputLoss.keepPlaying);
      expect(s.matchLauncher, isTrue);
    }
    const other = AppSettings(
        outputLoss: OutputLoss.goQuiet, matchLauncher: false);
    expect(AppSettings.fromJson(other.toJson()), other);
  });

  testWidgets('choosing what happens on a disconnect', (tester) async {
    await pump(tester, const ListeningSettingsScreen());
    expect(find.textContaining('go on playing from the phone'), findsOneWidget);
    await tester.tap(find.text('Go quiet'));
    await tester.pump();
    expect(container.read(settingsProvider).outputLoss, OutputLoss.goQuiet);
    expect(find.textContaining('muted until you press play'), findsOneWidget);
    await tester.tap(find.text('Keep playing'));
    await tester.pump();
    expect(container.read(settingsProvider).outputLoss, OutputLoss.keepPlaying);
  }, variant: android);

  testWidgets('the icon can stop following the look', (tester) async {
    await pump(tester, const AppearanceScreen());
    await tester.tap(find.text('App icon and splash match'));
    await tester.pump();
    expect(container.read(settingsProvider).matchLauncher, isFalse);
    expect(find.text('Always the Playful icon and splash.'), findsOneWidget);
  }, variant: android);

  testWidgets('fits a narrow phone', (tester) async {
    for (final page in const [ListeningSettingsScreen(), AppearanceScreen()]) {
      await pump(tester, page, width: 320);
      expect(tester.takeException(), isNull);
    }
  }, variant: android);

  testWidgets('neither is offered where it would do nothing', (tester) async {
    await pump(tester, const AppearanceScreen());
    expect(find.text('App icon and splash match'), findsNothing);
    await pump(tester, const ListeningSettingsScreen());
    expect(find.text('Go quiet'), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
}
