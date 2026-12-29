import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_starter.dart';
import 'package:rtsp_mixer/features/onboarding/helpers/setup_again.dart';

import '../../onboarding/setup_harness.dart';
import 'picker_harness.dart' show addressCamera, consoleCamera, pumpPicker;

const _hide = 'Hide cameras you don\'t use';

void main() {
  Future<SetupHarness> open(
    WidgetTester tester, {
    Map<String, String> stored = const {},
    AppLook look = AppLook.toy,
  }) async {
    final app = SetupHarness(
      stored: {
        ...SetupHarness.consoleUser,
        'onboarding_done': 'true',
        'selected_cameras': '["a","b"]',
        ...stored,
      },
      console: FakeConsole(cameras: [
        camera('a', 'Nursery'),
        camera('b', 'Kitchen'),
        camera('c', 'Garage'),
      ]),
    );
    await app.open(tester, look: look);
    return app;
  }

  Finder tile(String id) => find.byKey(ValueKey('show-$id'));
  Finder room(String id) => find.byKey(ValueKey('room-$id'));
  Future<void> flip(WidgetTester tester, String id) async {
    await tester.tap(tile(id));
    await settle(tester);
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    expect(find.text('Cameras to show'), findsNothing);
  }

  Set<String> chosen(SetupHarness app) =>
      app.container.read(cameraNotifierProvider).value!.selectedIds;

  for (final look in AppLook.values) {
    testWidgets('rooms go from the list and come back, in ${look.name}',
        (tester) async {
      final app = await open(tester, look: look);
      expect(find.textContaining('2 of 3 rooms'), findsOneWidget);
      await tester.tapOn(_hide);
      await flip(tester, 'b');
      await flip(tester, 'c');
      await closeSheet(tester);
      expect(room('a'), findsOneWidget);
      expect(room('b'), findsNothing);
      expect(room('c'), findsNothing);
      expect(find.textContaining('1 of 1 room '), findsOneWidget);
      expect(find.text('Start listening to 1 room'), findsOneWidget);
      expect(chosen(app), {'a'});

      await tester.tapOn('2 cameras hidden · Change');
      await flip(tester, 'b');
      await closeSheet(tester);
      expect(room('b'), findsOneWidget);
      expect(chosen(app), {'a'});
      expect(find.text('1 camera hidden · Change'), findsOneWidget);
      await app.close(tester);
    });
  }

  testWidgets('with every camera hidden there is a way back', (tester) async {
    final app = await open(tester);
    await tester.tapOn(_hide);
    for (final id in ['a', 'b', 'c']) {
      await flip(tester, id);
    }
    await closeSheet(tester);
    expect(find.text('Every camera is hidden.'), findsOneWidget);
    await tester.tapOn('Choose what to show');
    await flip(tester, 'a');
    await closeSheet(tester);
    expect(room('a'), findsOneWidget);
    expect(find.text('Every camera is hidden.'), findsNothing);
    await app.close(tester);
  });

  testWidgets('a room that is listened to cannot be hidden', (tester) async {
    final app = await open(tester);
    await app.container.read(sessionStarterProvider).start();
    app.router.push('/settings/cameras');
    await settle(tester);
    await tester.tapOn('Cameras to show');
    await flip(tester, 'a');
    await flip(tester, 'c');
    expect(app.container.read(settingsProvider).hiddenCameras, {'c'});
    expect(chosen(app), {'a', 'b'});
    expect(find.textContaining('In this session.'), findsNWidgets(2));

    await app.container.read(sessionStarterProvider).stop();
    app.container.read(authNotifierProvider.notifier).clearResumeFlag();
    await settle(tester);
    await flip(tester, 'a');
    expect(app.container.read(settingsProvider).hiddenCameras, {'a', 'c'});
    await app.close(tester);
  });

  testWidgets('the setup leaves them out and leads back to them',
      (tester) async {
    final app = await open(tester);
    app.container.read(settingsProvider.notifier).setCameraHidden('c', true);
    await settle(tester);
    showSetupAgain(tester.element(find.text('Which rooms?')));
    await settle(tester);
    await tester.tapOn('Playful');
    await tester.tapOn('Continue without adding');
    expect(find.text('2 rooms to choose from.'), findsOneWidget);
    expect(find.text('Garage'), findsNothing);
    await tester.tapOn('1 camera hidden');
    await flip(tester, 'c');
    await closeSheet(tester);
    expect(find.text('Garage'), findsOneWidget);
    expect(find.text('1 camera hidden'), findsNothing);
    await app.close(tester);
  });

  testWidgets('cameras added here have nothing to hide', (tester) async {
    await pumpPicker(tester,
        console: false, cameras: [addressCamera('m', 'Shed')]);
    expect(find.text(_hide), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pumpPicker(tester, cameras: [consoleCamera('n', 'Nursery')]);
    expect(find.text(_hide), findsOneWidget);
  });
}
