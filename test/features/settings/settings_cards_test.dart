import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/features/monitoring/screens/log_screen.dart';
import 'package:rtsp_mixer/features/settings/screens/settings_screen.dart';
import 'package:rtsp_mixer/features/settings/widgets/settings_card.dart';

import '../../support/logging.dart';
import '../onboarding/setup_harness.dart';

/// The first level of the settings: a card for every page behind it.
void main() {
  installAppLoggerTestIsolation();

  Future<SetupHarness> open(WidgetTester tester,
      {Map<String, String> stored = SetupHarness.consoleUser}) async {
    final app = SetupHarness(stored: {
      ...stored,
      'onboarding_done': 'true',
      'selected_cameras': '["a"]',
    });
    await app.open(tester);
    app.router.go('/settings');
    await settle(tester);
    return app;
  }

  testWidgets('every card leads to its page and back', (tester) async {
    final app = await open(tester);
    for (final (card, path) in const [
      ('Appearance', 'appearance'),
      ('Listening', 'listening'),
      ('Cameras', 'cameras'),
      ('Phones', 'phones'),
      ('When Roomtone opens', 'start'),
    ]) {
      await tester.tap(find.widgetWithText(SettingsCard, card));
      await settle(tester);
      expect(app.location, '/settings/$path');
      expect(find.byType(NavigationBar), findsOneWidget,
          reason: '$card keeps the tabs');
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(app.location, '/settings');
      expect(find.byType(SettingsScreen), findsOneWidget);
    }
    await app.close(tester);
  });

  testWidgets('the logs are in here and not among the tabs', (tester) async {
    final app = await open(tester);
    expect(
      find.descendant(
          of: find.byType(NavigationBar), matching: find.text('Logs')),
      findsNothing,
    );
    await tester.ensureVisible(find.text('Logs'));
    await tester.tap(find.text('Logs'));
    await settle(tester);
    expect(app.location, '/settings/logs');
    expect(find.byType(LogScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(app.location, '/settings');
    await app.close(tester);
  });

  testWidgets('the cards say how things are set', (tester) async {
    final app = await open(tester);
    final settings = app.container.read(settingsProvider.notifier);
    expect(find.text('Playful, Roomtone'), findsOneWidget);
    expect(find.text('Realtime, lights up at 25%'), findsOneWidget);
    settings
      ..setLook(AppLook.plain)
      ..setThemeMode(ThemeMode.dark)
      ..setOledDark(true)
      ..setColors(const ThemeColors(theme: ColorTheme.plum))
      ..setStreamMode(StreamMode.buffered)
      ..setBatterySaverMode(true);
    await settle(tester);
    expect(find.text('Plain, Plum, OLED black'), findsOneWidget);
    expect(find.text('Buffered, lights up at 25%, battery saver on'),
        findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a theme picked in Settings is worn by the app', (tester) async {
    final app = await open(tester);
    app.container.read(settingsProvider.notifier).setThemeMode(ThemeMode.dark);
    app.router.go('/settings/appearance');
    await settle(tester);
    Color ground() => Theme.of(tester.element(find.text('Theme')))
        .scaffoldBackgroundColor;
    final before = ground();
    await tester.tap(find.bySemanticsLabel('Plum theme'));
    await settle(tester);
    expect(app.container.read(settingsProvider).colors,
        const ThemeColors(theme: ColorTheme.plum));
    expect(ground(), isNot(before));
    await app.close(tester);
  });
}
