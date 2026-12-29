import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/settings/screens/listening_settings_screen.dart';

import '../../support/logging.dart';

void main() {
  installAppLoggerTestIsolation();

  testWidgets('the activity trigger goes from 5% to 95% in steps of 5%',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.dark, home: const ListeningSettingsScreen()),
      ),
    );
    await tester.pump();

    final slider = find.byWidgetPredicate(
        (w) => w is Slider && w.label == '25%' && w.min == kMinLevelThreshold);
    expect(slider, findsOneWidget);
    final widget = tester.widget<Slider>(slider);
    expect((widget.max - widget.min) / widget.divisions!, closeTo(0.05, 1e-9));

    final box = tester.getRect(slider);
    await tester.tapAt(box.centerRight - const Offset(13, 0));
    await tester.pump();

    expect(container.read(settingsProvider).levelThreshold,
        closeTo(0.95, 1e-9));
    expect(find.text('95%'), findsOneWidget);
    expect(find.textContaining('Very low sensitivity'), findsOneWidget);
  });
}
