import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/settings/widgets/colors_group.dart';

void main() {
  late ThemeColors colors;
  late int changes;

  Future<void> pump(WidgetTester tester,
      [ThemeColors start = const ThemeColors()]) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    colors = start;
    changes = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ToyTheme.night,
      home: Scaffold(
        key: UniqueKey(),
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => ColorsGroup(
              look: AppLook.toy,
              colors: colors,
              onChanged: (c) => setState(() {
                colors = c;
                changes++;
              }),
            ),
          ),
        ),
      ),
    ));
    final fold = find.text('Make it your own');
    if (find.text('Second colour').evaluate().isEmpty) await tester.tap(fold);
    await tester.pumpAndSettle();
  }

  testWidgets('what people changed is open to see, the rest is folded away',
      (tester) async {
    Future<void> show(ThemeColors colors) => tester.pumpWidget(MaterialApp(
          theme: ToyTheme.night,
          home: Scaffold(
            key: UniqueKey(),
            body: SingleChildScrollView(
              child: ColorsGroup(
                  look: AppLook.toy, colors: colors, onChanged: (_) {}),
            ),
          ),
        ));
    await show(const ThemeColors(theme: ColorTheme.plum));
    expect(find.text('Main colour'), findsNothing);
    await show(const ThemeColors(ownHue: 10));
    expect(find.text('Main colour'), findsOneWidget);
  });

  testWidgets('the app changes when the finger lets go of a slider, not before',
      (tester) async {
    await pump(tester);
    final hue = find.byKey(const ValueKey('background-hue'));
    final drag = await tester.startGesture(tester.getCenter(hue));
    await drag.moveBy(const Offset(60, 0));
    await tester.pump();
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(changes, 0);
    expect(find.text('Roomtone, changed'), findsOneWidget,
        reason: 'the page itself shows it at once');
    await drag.up();
    await tester.pump();
    expect(changes, 1);
    expect(colors.ownHue, greaterThan(200));
  });

  testWidgets('a colour can be picked and given back', (tester) async {
    await pump(tester, const ThemeColors(theme: ColorTheme.moss));
    await tester.tap(find.bySemanticsLabel('Main colour, Lilac'));
    await tester.pump();
    expect(colors.ownMain, const Color(0xFFCDB8F5));
    expect(colors.theme, ColorTheme.moss);
    await tester.tap(find.bySemanticsLabel('Main colour, as in the theme'));
    await tester.pump();
    expect(colors, const ThemeColors(theme: ColorTheme.moss));
  });

  testWidgets('any other colour comes from the colour sheet', (tester) async {
    await pump(tester);
    await tester.tap(find.bySemanticsLabel('Second colour, your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#336699');
    await tester.pump();
    await tester.tap(find.text('Use this colour'));
    await tester.pumpAndSettle();
    expect(colors.ownSecond, const Color(0xFF336699));
  });

  testWidgets('changes can be undone, and a new theme starts clean',
      (tester) async {
    const own = ThemeColors(theme: ColorTheme.plum, ownHue: 10);
    await pump(tester, own);
    await tester.tap(find.text('Undo my changes'));
    await tester.pump();
    expect(colors, const ThemeColors(theme: ColorTheme.plum));
    expect(find.text('Undo my changes'), findsNothing);
    await pump(tester, own);
    await tester.tap(find.bySemanticsLabel('Cocoa theme'));
    await tester.pump();
    expect(colors, const ThemeColors(theme: ColorTheme.cocoa));
  });
}
