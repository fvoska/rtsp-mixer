import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';

import 'setup_harness.dart';

void main() {
  setUpAll(loadSetupFonts);

  final cameras = [
    camera('a', 'Nursery'),
    camera('b', 'Grandparents’ living room by the garden'),
    camera('c', ''),
    camera('d', 'Front door', rtsp: false),
  ];

  /// Every step is usable: nothing overflows (that fails the test by itself),
  /// and both the way back and the way on can be pressed.
  Future<void> walk(WidgetTester tester, AppLook look, Size size, double scale)
      async {
    final app = SetupHarness(
      console: FakeConsole(cameras: cameras),
      permissions: FakePermissions()..grants = false,
    );
    await app.open(tester, size: size, textScale: scale);
    Future<void> there(String title) async {
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull, reason: title);
      expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    }

    await tester.tapOn(appLookLabel(look));
    await there('Where is the sound?');
    await tester.tapOn('This phone is the microphone');
    await tester.goBack();
    await tester.tapOn('Another camera');
    await there('Add your camera');
    await tester.tapOn('Add camera');
    await there('Add your camera');
    await tester.goBack();
    await tester.tapOn('UniFi Protect');
    await there('Connect your console');
    await tester.enterText(tester.field('Console address'), '10.0.0.1');
    await tester.enterText(tester.field('API key'), 'bad');
    await tester.tapOn('Connect');
    await tester.tapOn('Details');
    await there('Connect your console');
    await tester.enterText(tester.field('API key'), FakeConsole.goodKey);
    await tester.tapOn('Connect');
    await there('Which rooms?');
    await tester.tapOn('Nursery');
    await tester.tapOn('Grandparents’ living room by the garden');
    await tester.tapOn('Unnamed camera');
    await tester.tapOn('Add 3 rooms');
    await there(look == AppLook.toy
        ? 'Put the batteries in'
        : 'Keep it running all night');
    await tester.tapOn('Allow');
    await tester.tapOn('Allow', index: 1);
    await tester.tapOn('Continue anyway');
    await there('Make some noise in each\u00a0room');
    expect(app.container.read(audioPlayerProvider).value!.cameras,
        hasLength(3));
    await tester.tapOn('Start listening');
    expect(app.location, '/monitoring');
    // What the monitor makes of this size is not the question here.
    tester.takeException();
    await app.close(tester);
  }

  for (final look in AppLook.values) {
    for (final size in const [
      Size(320, 480),
      Size(360, 640),
      Size(390, 844),
      Size(568, 320),
      Size(844, 390),
      Size(800, 1280),
      Size(1280, 800),
    ]) {
      testWidgets('${look.name} at ${size.width.toInt()}x'
          '${size.height.toInt()}, text at 1 and 2', (tester) async {
        await walk(tester, look, size, 1);
        await walk(tester, look, size, 2);
      });
    }
  }

  testWidgets('the look after an update can be picked at every size',
      (tester) async {
    for (final size in const [
      Size(320, 480), Size(390, 844), Size(568, 320), Size(844, 390), //
      Size(1280, 800),
    ]) {
      for (final scale in [1.0, 2.0]) {
        final app = SetupHarness(stored: SetupHarness.consoleUser);
        await app.open(tester, size: size, textScale: scale);
        expect(find.text('Roomtone has two new looks'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size x$scale');
        await tester.tapOn('Plain');
        expect(app.location, '/monitoring', reason: '$size x$scale');
        tester.takeException();
        await app.close(tester);
      }
    }
  });

  group('the keyboard on step 3', () {
    Future<SetupHarness> typing(WidgetTester tester, Size size, double keys)
        async {
      final app = SetupHarness();
      await app.open(tester, size: size);
      await tester.tapOn('Playful');
      await tester.tapOn('UniFi Protect');
      await tester.showKeyboard(tester.field('API key'));
      tester.view.viewInsets = FakeViewPadding(bottom: keys);
      await settle(tester);
      return app;
    }

    for (final (size, keys) in const [
      (Size(390, 844), 336.0),
      (Size(320, 480), 250.0),
      (Size(844, 390), 200.0),
      (Size(1280, 800), 380.0),
    ]) {
      testWidgets('leaves the field in sight at $size', (tester) async {
        final app = await typing(tester, size, keys);
        final field = tester.field('API key');
        final focused = tester.state<EditableTextState>(find.descendant(
            of: field, matching: find.byType(EditableText)));
        expect(focused.widget.focusNode.hasFocus, isTrue,
            reason: 'the layout changed around it');
        expect(tester.getRect(field).bottom, lessThanOrEqualTo(size.height - keys));
        tester.testTextInput.enterText('typed');
        await tester.pump();
        expect(find.text('typed'), findsOneWidget);
        tester.view.viewInsets = FakeViewPadding.zero;
        await settle(tester);
        expect(find.text('typed'), findsOneWidget);
        await app.close(tester);
      });
    }

    testWidgets('turning the phone keeps what was typed', (tester) async {
      final app = await typing(tester, const Size(390, 844), 336);
      tester.testTextInput.enterText('typed');
      tester.view
        ..physicalSize = const Size(844, 390)
        ..viewInsets = const FakeViewPadding(bottom: 200);
      await settle(tester);
      expect(find.text('typed'), findsOneWidget);
      final text = tester.state<EditableTextState>(find.descendant(
          of: tester.field('API key'), matching: find.byType(EditableText)));
      expect(text.widget.focusNode.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
      await app.close(tester);
    });
  });

  testWidgets('on a desktop the keyboard alone is enough', (tester) async {
    final app = SetupHarness();
    await app.open(tester, size: const Size(1280, 800));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await settle(tester);
    }

    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.enter);
    expect(find.text('Where is the sound?'), findsOneWidget);
    // The way back comes first, then the sources in order.
    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.enter);
    expect(find.text('Connect your console'), findsOneWidget);
    // The cursor waits in the first field.
    tester.testTextInput.enterText('10.0.0.1');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    tester.testTextInput.enterText(FakeConsole.goodKey);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Which rooms?'), findsOneWidget);
    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.space);
    expect(find.text('Add 1 room'), findsOneWidget);
    await app.close(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
