import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_channel.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_chart.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_fader.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';

import '../../support/logging.dart';
import 'plain_harness.dart';

const _strip = (form: ChannelForm.strip, size: Size(195, 600));
const _row = (form: ChannelForm.row, size: Size(390, 156));
const _slim = (form: ChannelForm.slim, size: Size(390, 112));

/// Sizes a monitor may ask for, at both ends and in between.
const _shapes = [
  (form: ChannelForm.strip, size: Size(100, 330)),
  (form: ChannelForm.strip, size: Size(100, 600)),
  (form: ChannelForm.strip, size: Size(130, 440)),
  (form: ChannelForm.strip, size: Size(195, 370)),
  (form: ChannelForm.strip, size: Size(195, 900)),
  (form: ChannelForm.radio, size: Size(300, 330)),
  (form: ChannelForm.radio, size: Size(390, 666)),
  (form: ChannelForm.radio, size: Size(480, 900)),
  (form: ChannelForm.slim, size: Size(300, 112)),
  (form: ChannelForm.slim, size: Size(480, 112)),
  (form: ChannelForm.row, size: Size(300, 140)),
  (form: ChannelForm.row, size: Size(390, 156)),
  (form: ChannelForm.row, size: Size(300, 240)),
  (form: ChannelForm.row, size: Size(480, 334)),
];

Finder _fader() => find.byType(PlainFader);
Finder _label(String label) => find.bySemanticsLabel(label);

/// Every piece of text on screen, with what it was given and what it shows.
Iterable<RenderParagraph> _paragraphs(WidgetTester tester) =>
    tester.renderObjectList<RenderParagraph>(find.descendant(
        of: find.byType(PlainChannel), matching: find.byType(RichText)));

void main() {
  installAppLoggerTestIsolation();
  setUpAll(loadPlainFonts);

  group('sweep', () {
    for (final shape in _shapes) {
      final s = shape.size;
      testWidgets('${shape.form.name} ${s.width}x${s.height}: no state breaks',
          (tester) async {
        useLargeSurface(tester);
        for (final MapEntry(key: name, value: state) in roomStates.entries) {
          for (final scale in [1.0, 1.3, 2.0]) {
            for (final pictureOn in [false, true]) {
              final why = '$name, text $scale, picture $pictureOn';
              await tester.pumpWidget(framed(
                camera: state.camera,
                saver: state.saver,
                form: shape.form,
                size: s,
                textScale: scale,
                pictureOn: pictureOn,
              ));
              expect(tester.takeException(), isNull, reason: why);
              expect(tester.getSize(find.byType(PlainChannel)), s);
              for (final p in _paragraphs(tester)) {
                final text = p.text.toPlainText();
                expect(_brokenWords(p), isEmpty, reason: why);
                expect(p.didExceedMaxLines, isFalse,
                    reason: '$why: "$text" is cut');
                final at = p.localToGlobal(Offset.zero) & p.size;
                expect(
                  at.left >= -0.01 &&
                      at.top >= -0.01 &&
                      at.right <= s.width + 0.01 &&
                      at.bottom <= s.height + 0.01,
                  isTrue,
                  reason: '$why: "$text" at $at leaves the channel',
                );
              }
            }
          }
        }
      });
    }

    testWidgets('what it says fits its line and its height, at every width',
        (tester) async {
      useLargeSurface(tester);
      for (var w = 100.0; w <= 200; w += 7) {
        for (final state in ['reconnecting', 'silent', 'lost', 'low battery']) {
          for (final h in [350.0, 420.0, 560.0]) {
            await tester.pumpWidget(framed(
              camera: roomStates[state]!.camera,
              form: ChannelForm.strip,
              size: Size(w, h),
              textScale: 1.3,
            ));
            for (final p in _paragraphs(tester)) {
              final why = '$state ${w}x$h "${p.text.toPlainText()}"';
              expect(_brokenWords(p), isEmpty, reason: why);
              expect(p.didExceedMaxLines, isFalse, reason: why);
            }
          }
        }
      }
    });

    testWidgets('odd data draws a quiet channel', (tester) async {
      useLargeSurface(tester);
      final odd = [
        room(level: double.nan, history: const [double.nan, 0.5]),
        room(level: double.infinity, history: const []),
        room(level: -3, history: const [double.negativeInfinity, 7, -2]),
        room(volume: double.nan),
        room(volume: -10),
        room(volume: 400),
        room(silence: double.nan),
        room(silence: double.infinity),
        room(name: ''),
        room(name: '  \n '),
        room(name: 'Den \uD83D'),
        room(name: 'Kinderschlafzimmer im ersten Stock hinten links neben '
            'dem Bad mit dem Fenster'),
        room(name: 'W' * 80),
        room(name: '寝室の大きなカメラ'),
      ];
      for (final shape in _shapes) {
        for (final camera in odd) {
          for (final threshold in [0.25, 0.0, 1.0, double.nan]) {
            await tester.pumpWidget(framed(
              camera: camera,
              form: shape.form,
              size: shape.size,
              textScale: 1.3,
              threshold: threshold,
            ));
            expect(tester.takeException(), isNull,
                reason: '${shape.form} "${camera.cameraName}"');
          }
        }
      }
    });

    testWidgets('survives no room at all', (tester) async {
      for (final form in ChannelForm.values) {
        for (final size in const [Size.zero, Size(20, 20), Size(100, 90)]) {
          await tester
              .pumpWidget(framed(camera: room(), form: form, size: size));
          expect(tester.takeException(), isNull, reason: '$form $size');
        }
        await tester.pumpWidget(MaterialApp(
          home: SingleChildScrollView(
            child: PlainChannel(
              camera: room(),
              form: form,
              actions: ActionLog().actions(),
            ),
          ),
        ));
        expect(tester.takeException(), isNull, reason: '$form unbounded');
      }
    });

    testWidgets('large text grows up to 1.3 and no further', (tester) async {
      useLargeSurface(tester);
      Future<double> nameHeight(double scale) async {
        await tester.pumpWidget(framed(
            camera: room(),
            form: _strip.form,
            size: _strip.size,
            textScale: scale));
        return tester.getSize(find.text('Nursery')).height;
      }

      final normal = await nameHeight(1), large = await nameHeight(1.3);
      expect(large, closeTo(normal * 1.3, 0.6));
      expect(await nameHeight(3), large);
    });
  });

  group('what it shows', () {
    Future<void> show(
      WidgetTester tester,
      String state, {
      ({ChannelForm form, Size size}) shape = _strip,
    }) async {
      useLargeSurface(tester);
      final it = roomStates[state]!;
      await tester.pumpWidget(framed(
          camera: it.camera,
          saver: it.saver,
          form: shape.form,
          size: shape.size));
    }

    Finder chart() => find.byType(PlainChart);

    testWidgets('a live room: words, chart, time and percentage',
        (tester) async {
      await show(tester, 'loud');
      expect(find.text('Loud'), findsOneWidget);
      expect(find.text('60 s'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(chart(), findsOneWidget);
    });

    testWidgets('muted: says so, with the room still metered', (tester) async {
      for (final shape in [_strip, _row, _slim]) {
        await show(tester, 'muted, loud', shape: shape);
        expect(find.text('Muted, loud'), findsOneWidget);
        expect(find.text('Off'), findsOneWidget);
        expect(find.text('80%'), findsNothing);
      }
    });

    testWidgets('trouble explains itself where there is room', (tester) async {
      const explained = {
        'silent':
            'Connected, but silent for 42 seconds. The stream may be broken.',
        'lost': 'The camera did not answer. Roomtone keeps trying.',
        'low battery': 'Phone battery at 18% and not charging. Plug it in.',
      };
      for (final MapEntry(key: state, value: sentence) in explained.entries) {
        for (final shape in [_strip, _row]) {
          await show(tester, state, shape: shape);
          expect(find.text(sentence), findsOneWidget, reason: '$state $shape');
          expect(chart(), findsNothing);
        }
        await show(tester, state, shape: _slim);
        expect(find.text(sentence), findsNothing);
      }
      expect(find.text('Phone at 18%. Plug it in.'), findsOneWidget);
      await show(tester, 'silent', shape: _slim);
      expect(find.text('No sound for 42s'), findsOneWidget);
      await show(tester, 'lost', shape: _slim);
      expect(find.text('Camera unreachable'), findsOneWidget);
    });

    testWidgets('battery saver: rests without a chart or a level',
        (tester) async {
      for (final shape in [_strip, _row, _slim]) {
        await show(tester, 'battery saver', shape: shape);
        expect(find.text('Live, meter resting'), findsOneWidget);
        expect(chart(), findsNothing);
        expect(find.text('Now'), findsNothing);
      }
    });

    testWidgets('lying: a time axis only when there is height',
        (tester) async {
      await show(tester, 'quiet', shape: _row);
      expect(chart(), findsOneWidget);
      expect(find.text('Now'), findsNothing);
      await show(tester, 'quiet',
          shape: (form: ChannelForm.row, size: const Size(390, 240)));
      expect(find.text('60 s ago'), findsOneWidget);
      expect(find.text('30 s'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
    });

    testWidgets('the fader stays in place whatever the state', (tester) async {
      useLargeSurface(tester);
      const between = [
        (form: ChannelForm.strip, size: Size(100, 400)),
        (form: ChannelForm.strip, size: Size(130, 430)),
        (form: ChannelForm.strip, size: Size(130, 500)),
      ];
      for (final shape in [..._shapes, ...between]) {
        for (final scale in [1.0, 1.3]) {
          final places = <Rect>{};
          for (final state in roomStates.values) {
            await tester.pumpWidget(framed(
              camera: state.camera,
              saver: state.saver,
              form: shape.form,
              size: shape.size,
              textScale: scale,
            ));
            places.add(tester
                .getRect(find.byKey(const ValueKey('plain-fader-grip'))));
          }
          expect(places, hasLength(1), reason: '$shape text $scale');
        }
      }
    });
  });

  group('chart', () {
    PlainBars bars(List<double> history, {double threshold = 0.25}) =>
        PlainBars.of(history, count: 30, threshold: threshold);

    test('newest on the right, empty where nothing was heard yet', () {
      final few = bars([0.1, 0.9]);
      expect(few.values.last, 0.9);
      expect(few.values.take(29), everyElement(isNull));
      expect(bars(const []).values, everyElement(isNull));
    });

    test('a bar is loud only above the line', () {
      final b = bars([for (var i = 0; i < 240; i++) i < 120 ? 0.25 : 0.26]);
      expect(b.values, isNot(contains(null)));
      expect([for (var i = 0; i < 30; i++) b.isLoud(i)],
          [for (var i = 0; i < 30; i++) i >= 15]);
    });

    test('a short peak is never lost between two bars', () {
      for (var at = 0; at < 240; at++) {
        final b = bars([for (var i = 0; i < 240; i++) i == at ? 1.0 : 0.05]);
        expect(b.values.where((v) => v == 1), hasLength(1));
      }
    });

    test('odd samples count as silence, extra ones are ignored', () {
      final b = bars([
        ...List.filled(500, 1.0),
        ...List.filled(239, 0.0),
        double.nan,
      ]);
      expect(b.values, everyElement(0));
      expect(bars([5, -5], threshold: double.nan).values.last, 1);
    });
  });

  group('fader', () {
    Future<ActionLog> pump(
      WidgetTester tester, {
      ({ChannelForm form, Size size}) shape = _strip,
      CameraAudioState? camera,
      bool saver = false,
    }) async {
      useLargeSurface(tester);
      final log = ActionLog();
      await tester.pumpWidget(framed(
        camera: camera ?? room(volume: 50),
        form: shape.form,
        size: shape.size,
        actions: log.actions(),
        saver: saver,
      ));
      return log;
    }

    Rect grip(WidgetTester tester) =>
        tester.getRect(find.byKey(const ValueKey('plain-fader-grip')));

    for (final shape in [_strip, _row, _slim]) {
      final name = shape.form.name;
      final along = shape.form == ChannelForm.strip
          ? const Offset(0, -1)
          : const Offset(1, 0);

      testWidgets('$name: a drag moves by the finger, wherever it lands',
          (tester) async {
        final log = await pump(tester, shape: shape);
        final box = grip(tester);
        final lengths = <double>[];
        for (final start in [box.topLeft, box.bottomRight - const Offset(1, 1)]) {
          log.volumes.clear();
          final gesture = await tester.startGesture(
              start + (start == box.topLeft ? const Offset(1, 1) : Offset.zero));
          // Past the slop first: from there on every pixel counts.
          await gesture.moveBy(along * 20);
          await tester.pump();
          await gesture.moveBy(along * 30);
          await tester.pump();
          expect(log.volumes.last, inInclusiveRange(51, 90));
          lengths.add(log.volumes.last);
          await gesture.moveBy(along * -80);
          await tester.pump();
          expect(log.volumes.last, lessThan(50));
          await gesture.up();
          await tester.pump();
        }
        expect(lengths.first, lengths.last);
      });

      testWidgets('$name: a tap or a press does nothing', (tester) async {
        final log = await pump(tester, shape: shape);
        final box = grip(tester);
        for (final at in [box.topLeft, box.center, box.bottomRight]) {
          await tester.tapAt(Rect.fromLTRB(box.left + 2, box.top + 2,
                  box.right - 2, box.bottom - 2)
              .topLeft);
          await tester.longPressAt(Offset(
              at.dx.clamp(box.left + 2, box.right - 2),
              at.dy.clamp(box.top + 2, box.bottom - 2)));
          await tester.pump();
        }
        expect(log.volumes, isEmpty);
        expect(log.calls, isEmpty);
      });
    }

    testWidgets("shows the finger's value while dragging, also when muted",
        (tester) async {
      for (final camera in [
        room(volume: 50),
        room(volume: 50, muted: true),
        room(
            volume: 50,
            muted: true,
            status: CameraConnectionStatus.error),
      ]) {
        final log = await pump(tester, camera: camera);
        final gesture = await tester.startGesture(grip(tester).center);
        await gesture.moveBy(const Offset(0, -20));
        await gesture.moveBy(const Offset(0, -40));
        await tester.pump();
        expect(log.volumes, isNotEmpty);
        // The camera itself still says 50: nothing fed the change back.
        expect(find.text('${log.volumes.last.round()}%'), findsOneWidget);
        expect(find.text('Off'), findsNothing);
        await gesture.up();
        await tester.pump();
        expect(find.text(camera.isMuted ? 'Off' : '50%'), findsOneWidget);
      }
    });

    testWidgets('stops at both ends and comes back at once', (tester) async {
      final log = await pump(tester);
      final gesture = await tester.startGesture(grip(tester).center);
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveBy(const Offset(0, -900));
      await tester.pump();
      expect(log.volumes.last, 100);
      await gesture.moveBy(const Offset(0, 2000));
      await tester.pump();
      expect(log.volumes.last, 0);
      expect(log.volumes.every((v) => v >= 0 && v <= 100), isTrue);
      await gesture.up();
    });

    testWidgets('an unsteady tap changes nothing', (tester) async {
      final log = await pump(tester);
      for (final slip in const [Offset(0, -5), Offset(5, 0), Offset(3, 4)]) {
        final gesture = await tester.startGesture(grip(tester).center);
        for (var i = 0; i < 5; i++) {
          await gesture.moveBy(slip / 5);
        }
        await gesture.up();
        await tester.pump();
      }
      expect(log.volumes, isEmpty);
    });

    testWidgets('a trackpad scroll over it is not a drag', (tester) async {
      final log = await pump(tester);
      final pointer =
          await tester.createGesture(kind: PointerDeviceKind.trackpad);
      final at = grip(tester).center;
      await pointer.panZoomStart(at);
      await pointer.panZoomUpdate(at, pan: const Offset(0, -80));
      await pointer.panZoomUpdate(at, pan: const Offset(0, -160));
      await pointer.panZoomEnd();
      await tester.pump();
      expect(log.volumes, isEmpty);
    });

    testWidgets('is a slider for a screen reader, in steps of 5',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final camera in [
        room(volume: 80),
        room(volume: 80, muted: true),
        room(volume: 80, status: CameraConnectionStatus.error),
      ]) {
        for (final shape in [_strip, _slim]) {
          final log = await pump(tester, camera: camera, shape: shape);
          expect(
            tester.getSemantics(_label('Nursery volume')),
            isSemantics(
              isSlider: true,
              label: 'Nursery volume',
              value: '80%',
              increasedValue: '85%',
              decreasedValue: '75%',
              hasIncreaseAction: true,
              hasDecreaseAction: true,
            ),
          );
          final node = tester.getSemantics(_label('Nursery volume'));
          node.owner!.performAction(node.id, SemanticsAction.increase);
          node.owner!.performAction(node.id, SemanticsAction.decrease);
          expect(log.volumes, [85, 75]);
        }
      }
      semantics.dispose();
    });

    testWidgets('listens to the arrow keys and shows that it does',
        (tester) async {
      for (final shape in [_strip, _row]) {
        final log = await pump(tester, shape: shape);
        final before = tester.widget<PlainFader>(_fader());
        expect(before.volume, 50);
        expect(_focusRing(tester), isFalse);
        for (var i = 0; i < 6 && !_focusRing(tester); i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(_focusRing(tester), isTrue);
        for (final key in [
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.arrowLeft,
        ]) {
          await tester.sendKeyEvent(key);
        }
        expect(log.volumes, [55, 55, 45, 45]);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('another camera in its place does not inherit the finger',
        (tester) async {
      await pump(tester);
      final gesture = await tester.startGesture(grip(tester).center);
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      final log = await pump(tester, camera: room(name: 'Den', volume: 10));
      expect(find.text('10%'), findsOneWidget);
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      expect(log.volumes, isEmpty);
      await gesture.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('keys', () {
    testWidgets('mute says what it will do', (tester) async {
      useLargeSurface(tester);
      final semantics = tester.ensureSemantics();
      for (final shape in [_strip, _row, _slim]) {
        for (final muted in [false, true]) {
          final log = ActionLog();
          await tester.pumpWidget(framed(
            camera: room(muted: muted),
            form: shape.form,
            size: shape.size,
            actions: log.actions(),
          ));
          final key = _label(muted ? 'Unmute Nursery' : 'Mute Nursery');
          expect(tester.getSemantics(key),
              isSemantics(isButton: true, hasTapAction: true));
          expect(tester.getSize(key).shortestSide, greaterThanOrEqualTo(44));
          await tester.tap(key);
          await tester.pump(const Duration(milliseconds: 200));
          expect(log.calls, ['mute']);
        }
      }
      semantics.dispose();
    });

    testWidgets('a lost room keeps showing that it is muted', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(framed(
        camera: roomStates['lost and muted']!.camera,
        form: _strip.form,
        size: _strip.size,
      ));
      expect(_label('Unmute Nursery'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('keys work from a keyboard', (tester) async {
      useLargeSurface(tester);
      final log = ActionLog();
      await tester.pumpWidget(framed(
          camera: room(),
          form: _strip.form,
          size: _strip.size,
          actions: log.actions()));
      for (var i = 0; i < 6 && log.calls.isEmpty; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      expect(log.calls, ['mute']);
    });
  });

  group('menu', () {
    const all = ['Reorder', 'Quality', 'Details', 'Remove'];

    Future<ActionLog> open(
      WidgetTester tester, {
      ({ChannelForm form, Size size}) shape = _strip,
      bool video = true,
      bool quality = true,
      bool pictureOn = false,
      double textScale = 1,
      CameraAudioState? camera,
    }) async {
      useLargeSurface(tester);
      final log = ActionLog();
      await tester.pumpWidget(framed(
        camera: camera ?? room(),
        form: shape.form,
        size: shape.size,
        textScale: textScale,
        pictureOn: pictureOn,
        actions: log.actions(video: video, quality: quality),
      ));
      await tester.tap(_label('More options for Nursery'));
      await tester.pump(const Duration(milliseconds: 200));
      return log;
    }

    List<String> items(WidgetTester tester) => [
          for (final label in ['Video', 'Hide video', ...all, 'Dress up'])
            if (find.text(label).evaluate().isNotEmpty) label,
        ];

    testWidgets('holds what the room can do, and no dressing up',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(items(tester), all);
      await tester.pumpWidget(const SizedBox());
      await open(tester, video: false, quality: false);
      expect(items(tester), ['Reorder', 'Details', 'Remove']);
      // No room for a third key: the menu has it.
      const small = (form: ChannelForm.strip, size: Size(120, 380));
      for (final (on, words) in [(false, 'Video'), (true, 'Hide video')]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, shape: small, pictureOn: on);
        expect(items(tester), [words, ...all]);
      }
      semantics.dispose();
    });

    testWidgets('the picture has its own key, which tells whether it is on',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final shape in [_strip, _row, _slim]) {
        for (final on in [false, true]) {
          final log = ActionLog();
          useLargeSurface(tester);
          await tester.pumpWidget(framed(
            camera: room(),
            form: shape.form,
            size: shape.size,
            pictureOn: on,
            actions: log.actions(),
          ));
          final key = _label('Picture of Nursery');
          expect(tester.getSemantics(key),
              isSemantics(hasToggledState: true, isToggled: on));
          await tester.tap(key);
          await tester.pump(const Duration(milliseconds: 200));
          expect(log.calls, ['video']);
        }
      }
      semantics.dispose();
    });

    testWidgets('each entry does its thing and closes the menu',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final shape in [_strip, _row, _slim]) {
        for (final label in all) {
          final log = await open(tester, shape: shape);
          await tester.tap(find.text(label));
          await tester.pump(const Duration(milliseconds: 200));
          expect(log.calls, [label.toLowerCase()]);
          expect(items(tester), isEmpty);
          await tester.pumpWidget(const SizedBox());
        }
      }
      semantics.dispose();
    });

    testWidgets('fits every shape in large text without changing the size',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final shape in _shapes) {
        for (final scale in [1.0, 1.3]) {
          await open(tester, shape: shape, textScale: scale, pictureOn: true);
          final why = '$shape text $scale';
          expect(tester.takeException(), isNull, reason: why);
          expect(tester.getSize(find.byType(PlainChannel)), shape.size);
          // Four fit a narrow lying channel. Moving it by hand always works.
          expect(items(tester), containsAll(['Quality', 'Details', 'Remove']));
          for (final label in items(tester)) {
            final key = tester.getRect(_label(label));
            expect(key.height, greaterThanOrEqualTo(44), reason: why);
            final word = tester.renderObject<RenderParagraph>(find.descendant(
                of: find.text(label), matching: find.byType(RichText)));
            expect(word.didExceedMaxLines, isFalse, reason: '$why $label');
            expect(_brokenWords(word), isEmpty, reason: why);
            expect(tester.getRect(find.text(label)).height,
                lessThanOrEqualTo(key.height),
                reason: '$why $label');
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
      semantics.dispose();
    });

    testWidgets('what it covers can be neither dragged nor read out',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final shape in [_strip, _slim]) {
        final log = await open(tester, shape: shape);
        expect(find.semantics.byLabel('Nursery volume'), findsNothing);
        await tester.drag(find.text('Details'), const Offset(60, -60));
        await tester.pump();
        expect(log.volumes, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });

    testWidgets('leaves mute and fader alone where there is height',
        (tester) async {
      final log = await open(tester, shape: _row);
      await tester.drag(find.byKey(const ValueKey('plain-fader-grip')),
          const Offset(-60, 0));
      await tester.tap(_label('Mute Nursery'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(log.volumes, isNotEmpty);
      expect(log.calls, ['mute']);
      expect(items(tester), all);
    });

    testWidgets('closes with its key, with Escape and with its camera',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final more = _label('More options for Nursery');
      await open(tester);
      expect(tester.getSemantics(more),
          isSemantics(hasExpandedState: true, isExpanded: true));
      await tester.tap(more);
      await tester.pump(const Duration(milliseconds: 200));
      expect(items(tester), isEmpty);
      expect(tester.getSemantics(more),
          isSemantics(hasExpandedState: true, isExpanded: false));

      await tester.tap(more);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(items(tester), isEmpty);

      await tester.tap(more);
      await tester.pump();
      await tester.pumpWidget(framed(
          camera: room(name: 'Den'), form: _strip.form, size: _strip.size));
      expect(items(tester), isEmpty);
      semantics.dispose();
    });
  });

  group('nothing moves by itself', () {
    testWidgets('no timers and no frames once drawn', (tester) async {
      useLargeSurface(tester);
      var timers = 0;
      await runZoned(
        () async {
          for (final MapEntry(key: name, value: state) in roomStates.entries) {
            for (final shape in [_strip, _row, _slim]) {
              await tester.pumpWidget(framed(
                camera: state.camera,
                saver: state.saver,
                form: shape.form,
                size: shape.size,
              ));
              await tester.pump(const Duration(milliseconds: 200));
              timers = 0;
              await tester.pump(const Duration(seconds: 2));
              expect(tester.binding.transientCallbackCount, 0, reason: name);
              expect(tester.binding.hasScheduledFrame, isFalse, reason: name);
              expect(timers, 0, reason: name);
            }
          }
          // The same measure does notice something that moves.
          await tester.pumpWidget(const _Mover());
          expect(timers, greaterThan(0));
          expect(tester.binding.transientCallbackCount, greaterThan(0));
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, f) {
            timers++;
            return parent.createTimer(zone, duration, f);
          },
          createPeriodicTimer: (self, parent, zone, period, f) {
            timers++;
            return parent.createPeriodicTimer(zone, period, f);
          },
        ),
      );
    });

    testWidgets('a tap fades for 150 ms at most, or not at all',
        (tester) async {
      useLargeSurface(tester);
      for (final still in [false, true]) {
        await tester.pumpWidget(framed(
            camera: room(),
            form: _strip.form,
            size: _strip.size,
            still: still));
        final press =
            await tester.startGesture(tester.getCenter(_label('Mute Nursery')));
        // Long enough for the tap to be sure of itself.
        await tester.pump(kPressTimeout);
        await tester.pump();
        expect(tester.binding.transientCallbackCount, still ? 0 : 1);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);
        await press.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);
        expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
      }
    });
  });
}

/// Words that run over a line end.
List<String> _brokenWords(RenderParagraph p) => [
      for (final word in RegExp(r'\S+').allMatches(p.text.toPlainText()))
        if ({
          for (final box in p.getBoxesForSelection(TextSelection(
              baseOffset: word.start, extentOffset: word.end)))
            box.top.round(),
        }.length >
            1)
          word[0]!,
    ];

bool _focusRing(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.descendant(
        of: find.byType(PlainFader), matching: find.byType(CustomPaint)))
    .map((w) => w.painter)
    .whereType<PlainFaderPainter>()
    .single
    .focused;

class _Mover extends StatefulWidget {
  const _Mover();

  @override
  State<_Mover> createState() => _MoverState();
}

class _MoverState extends State<_Mover> with SingleTickerProviderStateMixin {
  late final _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 1))
        ..repeat();
  late final _tick = Timer.periodic(const Duration(seconds: 1), (_) {});

  @override
  void initState() {
    super.initState();
    _spin.value;
    _tick.isActive;
  }

  @override
  void dispose() {
    _tick.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}
