import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/settings/screens/appearance_screen.dart';

import '../../support/logging.dart';

void main() {
  installAppLoggerTestIsolation();

  testWidgets('switches the look from Settings', (tester) async {
    final semantics = tester.ensureSemantics();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: ToyTheme.night, home: const AppearanceScreen()),
      ),
    );
    await tester.pump();
    expect(container.read(settingsProvider).look, AppLook.toy);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Playful look')),
      isSemantics(isSelected: true, isButton: true),
    );

    await tester.tap(find.text('Plain'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).look, AppLook.plain);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Plain look')),
      isSemantics(isSelected: true, isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('fits the narrowest phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: ToyTheme.day, home: const AppearanceScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
