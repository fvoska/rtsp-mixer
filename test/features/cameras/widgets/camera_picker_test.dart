import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/models/app_error.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/cameras/models/camera_sort.dart';
import 'package:rtsp_mixer/features/cameras/widgets/loose_cable.dart';
import 'package:rtsp_mixer/features/cameras/widgets/picker_button.dart';
import 'package:rtsp_mixer/features/cameras/widgets/room_row.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_palette.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';

import 'picker_harness.dart';

Finder _row(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(RoomRow));

Finder _in(String room, Finder what) =>
    find.descendant(of: _row(room), matching: what);

FilledButton _start(WidgetTester tester) => tester.widget<FilledButton>(find
    .descendant(
        of: find.byType(StartButton), matching: find.byType(FilledButton)));

String _startWords(WidgetTester tester) => tester
    .widget<Text>(find.descendant(
        of: find.byType(StartButton), matching: find.byType(Text)))
    .data!;

Color _face(WidgetTester tester, String room) =>
    tester.widget<RoomRow>(_row(room)).skin.face;

void main() {
  final two = [consoleCamera('n', 'Nursery'), consoleCamera('k', 'Kitchen')];

  for (final look in AppLook.values) {
    group(appLookLabel(look), () {
      testWidgets('nothing plugged in', (tester) async {
        final picker = await pumpPicker(tester, look: look);
        expect(find.text('Nothing plugged in yet'), findsOneWidget);
        expect(
            find.text('Add a camera, or put a spare phone in the room and use '
                'its microphone.'),
            findsOneWidget);
        expect(find.byType(LooseCable),
            look == AppLook.toy ? findsOneWidget : findsNothing);
        expect(find.byType(StartButton), findsNothing);
        expect(find.textContaining('RTSP'), findsOneWidget);

        await tester.tap(find.text('Refresh'));
        expect(picker.cameras.loads, ['console']);

        await tester.tap(find.text('Add a camera'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Pair a spare phone'));
        await tester.pumpAndSettle();
        expect(find.text('PAIR'), findsOneWidget);
      });

      testWidgets('without a console there is nothing to refresh',
          (tester) async {
        await pumpPicker(tester, look: look, console: false);
        expect(find.text('Refresh'), findsNothing);
        expect(find.textContaining('RTSP'), findsNothing);
      });

      testWidgets('a tap anywhere on a room switches it', (tester) async {
        final picker = await pumpPicker(tester,
            look: look, cameras: two, chosen: {'n'});
        expect(_in('Nursery', find.text('Will listen')), findsOneWidget);
        expect(_in('Kitchen', find.text('Off')), findsOneWidget);
        expect(find.textContaining('Listening'), findsNothing);

        await tester.tap(find.text('Kitchen'));
        await tester.pumpAndSettle();
        expect(picker.chosen, {'n', 'k'});
        await tester.tap(_in('Nursery', find.byType(RoomSwitch)));
        await tester.pumpAndSettle();
        expect(picker.chosen, {'k'});
        expect(_in('Nursery', find.text('Off')), findsOneWidget);
      });

      testWidgets('a room reads as one switch', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpPicker(tester, look: look, cameras: two, chosen: {'n'});
        final node = tester.getSemantics(_row('Kitchen'));
        expect(node.label, startsWith('Kitchen, Off'));
        expect(node.flagsCollection.isToggled, Tristate.isFalse);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(
            tester
                .getSemantics(_row('Nursery'))
                .flagsCollection
                .isToggled,
            Tristate.isTrue);
        handle.dispose();
      });

      testWidgets('the start button counts rooms and says what is missing',
          (tester) async {
        final picker =
            await pumpPicker(tester, look: look, cameras: two, chosen: {});
        expect(_startWords(tester), 'Switch on a room to start');
        expect(_start(tester).onPressed, isNull);

        await tester.tap(find.text('Kitchen'));
        await tester.pumpAndSettle();
        expect(_startWords(tester), 'Start listening to 1 room');
        await tester.tap(find.text('Nursery'));
        await tester.pumpAndSettle();
        expect(_startWords(tester), 'Start listening to 2 rooms');

        await tester.tap(find.byType(StartButton));
        await tester.pumpAndSettle();
        expect(picker.starts, [
          {'n', 'k'}
        ]);
      });

      testWidgets('a camera with RTSP off is grey, says why and how to fix it',
          (tester) async {
        final picker = await pumpPicker(tester, look: look, cameras: [
          consoleCamera('n', 'Nursery'),
          consoleCamera('d', 'Front door', rtsp: false),
        ]);
        expect(_in('Front door', find.byType(RoomSwitch)), findsNothing);
        expect(_in('Front door', find.text('RTSP is off for this camera')),
            findsOneWidget);
        expect(_startWords(tester), 'Start listening to 1 room');
        if (look == AppLook.toy) {
          expect(
              _face(tester, 'Front door'),
              ChannelPalette.of(ToyPlastic.tomato, ToyMode.night, gone: true)
                  .base);
        }

        await tester.tap(find.text('Fix this'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Switch on RTSP'), findsWidgets);
        picker.cameras.answer = [
          consoleCamera('n', 'Nursery'),
          consoleCamera('d', 'Front door'),
        ];
        await tester.tap(find.text('Check again'));
        await tester.pumpAndSettle();
        expect(picker.cameras.loads, ['console']);
        expect(find.text('Fix this'), findsNothing);
        expect(_in('Front door', find.text('Will listen')), findsOneWidget);
        expect(_startWords(tester), 'Start listening to 2 rooms');
      });

      testWidgets('removing a camera asks first', (tester) async {
        final picker = await pumpPicker(tester, look: look, cameras: [
          consoleCamera('n', 'Nursery'),
          addressCamera('w', 'Workshop'),
          phoneCamera('p', 'Grandma'),
        ]);
        expect(find.byTooltip('Remove camera'), findsNWidgets(2));
        expect(_in('Nursery', find.byTooltip('Remove camera')), findsNothing);

        await tester
            .tap(_in('Workshop', find.byTooltip('Remove camera')));
        await tester.pumpAndSettle();
        expect(find.text('Remove Workshop?'), findsOneWidget);
        expect(find.textContaining('address'), findsOneWidget);
        await tester.tap(find.text('Keep'));
        await tester.pumpAndSettle();
        expect(picker.cameras.removed, isEmpty);

        await tester.tap(_in('Grandma', find.byTooltip('Remove camera')));
        await tester.pumpAndSettle();
        expect(find.textContaining('pair'), findsOneWidget);
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        expect(picker.cameras.removed, ['p']);
        expect(find.text('Grandma'), findsNothing);
        expect(picker.chosen, contains('w'));
      });

      testWidgets('neither token nor password is shown or read out',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pumpPicker(tester, look: look, cameras: [
          consoleCamera('n', 'Nursery'),
          addressCamera('w', 'Workshop'),
          phoneCamera('p', 'Grandma'),
        ]);
        expect(find.textContaining('192.168.1.50'), findsOneWidget);
        expect(find.textContaining('192.168.1.23'), findsOneWidget);
        for (final secret in ['s3cret', 'hunter2', 'token']) {
          expect(find.textContaining(secret), findsNothing);
          expect(find.bySemanticsLabel(RegExp(secret)), findsNothing);
        }
        // Where a camera comes from matters once there is more than one kind.
        expect(_in('Nursery', find.text('UniFi')), findsOneWidget);
        handle.dispose();
      });

      testWidgets('more than two rooms warns about the battery',
          (tester) async {
        await pumpPicker(tester,
            look: look,
            cameras: [...two, consoleCamera('g', 'Guest room')],
            chosen: {'n', 'k'});
        expect(find.textContaining('battery'), findsNothing);
        await tester.tap(find.text('Guest room'));
        await tester.pumpAndSettle();
        expect(find.textContaining('battery'), findsOneWidget);
      });

      testWidgets('an error can be tried again', (tester) async {
        final picker = await pumpPicker(tester,
            look: look,
            state: const AsyncError(
                AppError(
                    type: AppErrorType.timeout,
                    message: 'Connection timed out.'),
                StackTrace.empty));
        expect(find.text('Your rooms did not load'), findsOneWidget);
        expect(find.text('Connection timed out.'), findsOneWidget);
        picker.cameras.answer = two;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(picker.cameras.loads, ['console']);
        expect(find.text('Nursery'), findsOneWidget);
      });

      testWidgets('a console that never answers offers a way out',
          (tester) async {
        final picker = await pumpPicker(tester,
            look: look, state: const AsyncLoading(), settle: false);
        await tester.pump();
        expect(find.text('Looking for your cameras'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
        await tester.pump(const Duration(seconds: 9));
        await tester.tap(find.text('Try again'));
        expect(picker.cameras.loads, ['console']);
        await tester.pump();
        expect(find.text('Try again'), findsNothing);
        await tester.pump(const Duration(seconds: 9));
        expect(find.text('Try again'), findsOneWidget);
      });

      testWidgets('two columns when wide, in reading order', (tester) async {
        await pumpPicker(tester,
            look: look,
            size: const Size(1280, 800),
            cameras: [
              for (final n in ['Delta', 'Alpha', 'Echo', 'Charlie', 'Bravo'])
                consoleCamera(n, n),
            ]);
        Offset at(String n) => tester.getTopLeft(_row(n));
        expect(at('Alpha').dy, at('Bravo').dy);
        expect(at('Alpha').dx, lessThan(at('Bravo').dx));
        expect(at('Charlie').dx, at('Alpha').dx);
        expect(at('Charlie').dy, greaterThan(at('Alpha').dy));
        expect(at('Delta').dy, at('Charlie').dy);
        expect(at('Echo').dx, at('Alpha').dx);
        expect(tester.getSize(_row('Alpha')).width, lessThan(500));
      });

      testWidgets('one comfortable column while reordering', (tester) async {
        await pumpPicker(tester,
            look: look,
            size: const Size(1280, 800),
            sort: CameraSort.custom,
            cameras: two);
        expect(find.byIcon(Icons.drag_indicator), findsNWidgets(2));
        expect(tester.getTopLeft(_row('Nursery')).dx,
            tester.getTopLeft(_row('Kitchen')).dx);
        expect(tester.getSize(_row('Nursery')).width, lessThanOrEqualTo(640));
      });
    });
  }

  testWidgets('the start button waits for the start and survives a failure',
      (tester) async {
    final picker = await pumpPicker(tester, cameras: two, onStart: () async {
      await Future<void>.delayed(const Duration(seconds: 1));
      throw StateError('no player');
    });
    await tester.tap(find.byType(StartButton));
    await tester.pump();
    expect(_startWords(tester), 'Starting');
    await tester.tap(find.byType(StartButton));
    await tester.pump(const Duration(seconds: 2));
    expect(picker.starts, hasLength(1));
    expect(tester.takeException(), isNull);
    expect(_startWords(tester), 'Start listening to 2 rooms');
  });

  testWidgets('a start leaves out what cannot be heard', (tester) async {
    final picker = await pumpPicker(tester, cameras: [
      consoleCamera('n', 'Nursery'),
      consoleCamera('d', 'Front door', rtsp: false),
    ]);
    expect(picker.chosen, {'n', 'd'});
    await tester.tap(find.byType(StartButton));
    await tester.pumpAndSettle();
    expect(picker.starts, [
      {'n'}
    ]);
  });

  testWidgets('no camera that works', (tester) async {
    await pumpPicker(tester, cameras: [
      consoleCamera('d', 'Front door', rtsp: false),
      consoleCamera('g', 'Garden', rtsp: false, state: 'DISCONNECTED'),
    ]);
    expect(_startWords(tester), 'No room can be heard yet');
    expect(_start(tester).onPressed, isNull);
    expect(_in('Garden', find.text('Check again')), findsOneWidget);
    expect(_in('Garden', find.textContaining('Offline')), findsOneWidget);
  });

  testWidgets('an offline camera with a stream can be switched on',
      (tester) async {
    await pumpPicker(tester,
        cameras: [consoleCamera('g', 'Garden', state: 'DISCONNECTED')]);
    expect(_in('Garden', find.byType(RoomSwitch)), findsOneWidget);
    expect(_in('Garden', find.text('Offline')), findsOneWidget);
  });

  group('plastic', () {
    Color plastic(ToyPlastic p) => ChannelPalette.of(p, ToyMode.night).base;

    testWidgets('follows the place a room was added in, not the sort order',
        (tester) async {
      await pumpPicker(tester, cameras: two);
      expect(tester.getTopLeft(_row('Kitchen')).dy,
          lessThan(tester.getTopLeft(_row('Nursery')).dy));
      expect(_face(tester, 'Nursery'), plastic(ToyPlastic.tomato));
      expect(_face(tester, 'Kitchen'), plastic(ToyPlastic.sunflower));
    });

    testWidgets('is what someone dressed the camera in', (tester) async {
      final picker = await pumpPicker(tester, cameras: two);
      picker.container
          .read(channelDressProvider.notifier)
          .setDress('k', const ChannelDress(plastic: ToyPlastic.grape));
      await tester.pumpAndSettle();
      expect(_face(tester, 'Kitchen'), plastic(ToyPlastic.grape));
    });
  });

  group('the loose cable', () {
    testWidgets('swings and then hangs still', (tester) async {
      await pumpPicker(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(LooseCable.swing);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('does not move with reduced motion', (tester) async {
      await pumpPicker(tester, still: true, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('a camera is added once its address will do', (tester) async {
    final picker = await pumpPicker(tester, console: false);
    await tester.tap(find.text('Add a camera'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsOneWidget);

    await tester.enterText(fields.at(0), 'Kitchen');
    await tester.enterText(fields.at(1), 'http://10.0.0.2/a');
    await tester.enterText(fields.at(2), 'nonsense');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a valid rtsp'), findsNWidgets(2));
    expect(picker.cameras.added, isEmpty);

    await tester.enterText(fields.at(1), 'rtsp://10.0.0.2/a');
    await tester.enterText(fields.at(2), '');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(picker.cameras.added,
        [(url: 'rtsp://10.0.0.2/a', name: 'Kitchen', remoteUrl: '')]);
  });

  testWidgets('the add menu offers both kinds', (tester) async {
    await pumpPicker(tester, cameras: two);
    await tester.tap(find.byTooltip('Add camera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pair a spare phone'));
    await tester.pumpAndSettle();
    expect(find.text('PAIR'), findsOneWidget);
  });

  testWidgets('a drag saves the order, also for rows that stack',
      (tester) async {
    final storage = StorageService.inMemory();
    await pumpPicker(tester,
        size: const Size(320, 640),
        sort: CameraSort.custom,
        storage: storage,
        cameras: [addressCamera('w', 'Workshop'), phoneCamera('p', 'Grandma')]);
    final handles = find.byIcon(Icons.drag_indicator);
    // A tap on the handle is not a tap on the room.
    await tester.tap(handles.first);
    await tester.pumpAndSettle();
    expect(_in('Workshop', find.text('Will listen')), findsOneWidget);

    final from = tester.getCenter(handles.at(1));
    final travel = tester.getCenter(handles.at(0)) - from;
    final drag = await tester.startGesture(from);
    for (var i = 1; i <= 10; i++) {
      await drag.moveTo(from + travel * (i / 10) * 1.1);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(await storage.read('app_settings'), contains('["p","w"]'));
  });

  test('every face can be read', () {
    // Status words sit on the plastic, so ink against face is what counts.
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final mode in ToyMode.values) {
      for (final p in [
        ...ToyPlastic.values,
        for (final code in ['#e9dcbe', '#ffe000', '#3a7bd5', '#6b0f2a'])
          ToyPlastic.parse(code),
      ]) {
        for (final gone in [false, true]) {
          final skin = RoomRowSkin.toy(
              ChannelPalette.of(p, mode, gone: gone), mode);
          expect(contrast(skin.ink, skin.face), greaterThan(4.4),
              reason: '$mode $p $gone');
          expect(contrast(skin.keyInk, skin.key), greaterThan(4.4),
              reason: '$mode $p $gone');
        }
      }
    }
  });
}
