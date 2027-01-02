import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/audio_level_meter.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_geometry.dart';
import 'package:rtsp_mixer/features/toy/models/channel_mood.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel_art.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel_painter.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_fader.dart';

CameraAudioState _cam({
  String id = 'c',
  String name = 'Nursery',
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  double level = 0,
  double volume = 80,
  bool muted = false,
  double silence = 0,
  int? battery,
  List<double> history = const [],
}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: name,
      connectionStatus: status,
      audioLevel: level,
      volume: volume,
      isMuted: muted,
      silenceDuration: silence,
      levelHistory: history,
      hostBattery: battery == null
          ? null
          : BatteryStatus(percent: battery, plugged: false),
    );

/// Every state a room can be in, with whether battery saver is on.
final _states = <String, (CameraAudioState, bool)>{
  'quiet': (_cam(level: 0.1), false),
  'some noise': (_cam(level: 0.4), false),
  'loud': (_cam(level: 0.9), false),
  'connecting': (_cam(status: CameraConnectionStatus.connecting), false),
  'reconnecting': (_cam(status: CameraConnectionStatus.reconnecting), false),
  'silent': (_cam(silence: 42), false),
  'lost': (_cam(status: CameraConnectionStatus.error), false),
  'lost and muted': (
    _cam(status: CameraConnectionStatus.error, muted: true),
    false
  ),
  'muted': (_cam(level: 0.9, muted: true), false),
  'low battery': (_cam(battery: 18), false),
  'battery saver': (_cam(level: 0.9), true),
};

const _sizes = <ChannelForm, Size>{
  ChannelForm.strip: Size(178, 620),
  ChannelForm.radio: Size(366, 640),
  ChannelForm.row: Size(366, 156),
  ChannelForm.slim: Size(366, 112),
};

const _smallest = <(ChannelForm, Size)>[
  (ChannelForm.strip, Size(100, 330)),
  (ChannelForm.strip, Size(100, 640)),
  (ChannelForm.strip, Size(178, 330)),
  (ChannelForm.radio, Size(280, 330)),
  (ChannelForm.row, Size(300, 156)),
  (ChannelForm.slim, Size(300, 112)),
];

/// A room whose state answers its actions, like the monitor does.
class _Desk {
  _Desk(this.camera, {this.answers = true});

  CameraAudioState camera;

  /// False: the state behind the fader never follows.
  final bool answers;
  final calls = <String>[];
  final volumes = <double>[];
  StateSetter? _setState;

  void show(CameraAudioState next) => _setState!(() => camera = next);

  RoomActions actions({bool video = true, bool quality = true}) => RoomActions(
        onVolume: (v) {
          volumes.add(v);
          if (answers) show(camera.copyWith(volume: v));
        },
        onToggleMute: () {
          calls.add('mute');
          if (answers) show(camera.copyWith(isMuted: !camera.isMuted));
        },
        onToggleVideo: video ? () => calls.add('video') : null,
        onDressUp: () => calls.add('dress'),
        onQuality: quality ? () => calls.add('quality') : null,
        onDetails: () => calls.add('details'),
        onRemove: () => calls.add('remove'),
        onReorder: () => calls.add('reorder'),
      );
}

Future<void> _pump(
  WidgetTester tester,
  _Desk desk, {
  ChannelForm form = ChannelForm.strip,
  Size? size,
  ChannelDress dress = const ChannelDress(),
  bool still = false,
  bool saver = false,
  bool pictureOn = false,
  bool video = true,
  bool quality = true,
  bool showMenu = true,
  double textScale = 1,
}) {
  tester.view.physicalSize = const Size(600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(MaterialApp(
    theme: ToyTheme.night,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: still,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Center(
          child: SizedBox.fromSize(
            size: size ?? _sizes[form],
            child: StatefulBuilder(builder: (context, setState) {
              desk._setState = setState;
              return ToyChannel(
                camera: desk.camera,
                form: form,
                dress: dress,
                actions: desk.actions(video: video, quality: quality),
                batterySaver: saver,
                pictureOn: pictureOn,
                showMenu: showMenu,
              );
            }),
          ),
        ),
      ),
    ),
  ));
}

ChannelGeometry _geometry(WidgetTester tester) =>
    tester.widget<ToyFader>(find.byType(ToyFader)).geometry;

/// A point of the channel in screen coordinates.
Offset _at(WidgetTester tester, Offset inChannel) =>
    tester.getTopLeft(find.byType(ToyChannel)) + inChannel;

/// Drags by [travel] after the few dp a gesture needs to be recognised, and
/// returns the pointer, still down.
Future<TestGesture> _dragFrom(
    WidgetTester tester, Offset from, Offset travel) async {
  final gesture = await tester.startGesture(_at(tester, from));
  await gesture.moveBy(travel / travel.distance * (kTouchSlop + 1));
  await gesture.moveBy(travel);
  await tester.pump();
  return gesture;
}

/// Runs [body] and collects every periodic timer it starts.
Future<List<(Duration, Timer)>> _periodicTimers(
    Future<void> Function() body) async {
  final timers = <(Duration, Timer)>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createPeriodicTimer: (self, parent, zone, period, callback) {
        final timer = parent.createPeriodicTimer(zone, period, callback);
        timers.add((period, timer));
        return timer;
      },
    ),
  );
  return timers;
}

void main() {
  test('the number on the car stays clear of its windscreen', () {
    for (final standing in [true, false]) {
      final label = ToyArt.capLabel(ToyKnob.car, standing);
      final number =
          Rect.fromCenter(center: label.at, width: label.room, height: 18);
      expect(number.overlaps(ToyArt.carWindscreen(standing)), isFalse);
      final roof = Rect.fromCenter(
          center: Offset.zero,
          width: standing ? 44 : 70,
          height: standing ? 70 : 44);
      expect(roof.deflate(3).expandToInclude(number), roof.deflate(3));
    }
  });

  setUpAll(() async {
    final font = FontLoader(ToyTheme.family);
    for (final weight in ['Bold', 'ExtraBold', 'Black']) {
      font.addFont(rootBundle.load('assets/fonts/MPLUSRounded1c-$weight.ttf'));
    }
    await font.load();
  });

  group('states', () {
    for (final form in ChannelForm.values) {
      testWidgets('${form.name}: every state says what is going on',
          (tester) async {
        for (final MapEntry(key: what, value: (camera, saver))
            in _states.entries) {
          await _pump(tester, _Desk(camera), form: form, saver: saver);
          await tester.pump(const Duration(seconds: 1));
          final mood = ChannelMood.of(camera, batterySaver: saver);
          expect(
            find.text(form == ChannelForm.slim ? mood.shortWords : mood.words),
            findsOneWidget,
            reason: what,
          );
          expect(find.text('Nursery'), findsOneWidget, reason: what);
          expect(tester.takeException(), isNull, reason: what);
        }
      });
    }

    testWidgets('narrow strips keep the words, short ones if need be',
        (tester) async {
      for (final MapEntry(key: what, value: (camera, saver))
          in _states.entries) {
        await _pump(tester, _Desk(camera),
            size: const Size(100, 640), saver: saver, still: true);
        final mood = ChannelMood.of(camera, batterySaver: saver);
        expect(
          find.text(mood.words).evaluate().length +
              find.text(mood.shortWords).evaluate().length,
          greaterThan(0),
          reason: what,
        );
      }
    });

    testWidgets('tape is only on a room that is live and muted',
        (tester) async {
      final desk = _Desk(_cam(muted: true));
      await _pump(tester, desk);
      expect(find.text('Muted'), findsOneWidget);
      expect(find.bySemanticsLabel('Unmute Nursery'), findsOneWidget);
      desk.show(_cam(muted: true, status: CameraConnectionStatus.error));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Muted'), findsNothing, reason: 'grey wins');
      expect(find.bySemanticsLabel('Unmute Nursery'), findsOneWidget,
          reason: 'the key still tells');
      desk.show(_cam());
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Muted'), findsNothing);
      expect(find.bySemanticsLabel('Mute Nursery'), findsOneWidget);
    });

    testWidgets('a picture takes nothing from the channel', (tester) async {
      await _pump(tester, _Desk(_cam()));
      final before = _geometry(tester);
      await _pump(tester, _Desk(_cam()), pictureOn: true);
      expect(_geometry(tester), before);
    });

    testWidgets('the picture has its own key, which tells whether it is on',
        (tester) async {
      final handle = tester.ensureSemantics();
      final key = find.bySemanticsLabel('Picture of Nursery');
      for (final form in ChannelForm.values) {
        final desk = _Desk(_cam());
        await _pump(tester, desk, form: form);
        expect(tester.getSemantics(key),
            isSemantics(hasToggledState: true, isToggled: false));
        await tester.tap(key);
        expect(desk.calls, ['video'], reason: form.name);
        await _pump(tester, desk, form: form, pictureOn: true);
        expect(tester.getSemantics(key),
            isSemantics(hasToggledState: true, isToggled: true));
        await _pump(tester, desk, form: form, video: false);
        expect(key, findsNothing);
      }
      handle.dispose();
    });
  });

  group('fader', () {
    testWidgets('moves by the travel of the finger, wherever it lands',
        (tester) async {
      final desk = _Desk(_cam(volume: 50));
      await _pump(tester, desk);
      final g = _geometry(tester);
      // Far below the cap: an absolute fader would jump to almost nothing.
      final gesture = await _dragFrom(
          tester, g.slot.bottomCenter.translate(0, -4), const Offset(0, -40));
      expect(desk.volumes, isNotEmpty);
      expect(desk.volumes.last, closeTo(50 + 40 / g.travel * 100, 1));
      expect(desk.volumes.every((v) => v >= 50 && v <= 100), isTrue);
      expect(find.text('${desk.volumes.last.round()}%'), findsOneWidget);
      await gesture.moveBy(const Offset(0, 40));
      await gesture.up();
      expect(desk.volumes.last, closeTo(50, 1));
    });

    testWidgets('lying down it moves sideways, and louder is right',
        (tester) async {
      for (final form in [ChannelForm.row, ChannelForm.slim]) {
        final desk = _Desk(_cam(volume: 50));
        await _pump(tester, desk, form: form);
        final g = _geometry(tester);
        final gesture = await _dragFrom(
            tester, g.slot.centerLeft.translate(4, 0), const Offset(30, 0));
        await gesture.up();
        expect(desk.volumes.last, closeTo(50 + 30 / g.travel * 100, 1));
      }
    });

    testWidgets('in a scrolling list, up and down scrolls and sideways mixes',
        (tester) async {
      final desk = _Desk(_cam(volume: 50));
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(builder: (context, setState) {
          desk._setState = setState;
          return ListView(controller: scroll, children: [
            ToyChannel(
              camera: desk.camera,
              form: ChannelForm.row,
              dress: const ChannelDress(),
              actions: desk.actions(),
            ),
            const SizedBox(height: 2000),
          ]);
        }),
      ));
      final fader = _geometry(tester);
      var gesture =
          await _dragFrom(tester, fader.slot.center, const Offset(0, -60));
      await gesture.up();
      expect(scroll.offset, greaterThan(40));
      expect(desk.volumes, isEmpty);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      gesture = await _dragFrom(tester, fader.slot.center, const Offset(30, 0));
      await gesture.up();
      expect(scroll.offset, 0);
      expect(desk.volumes.last, closeTo(50 + 30 / fader.travel * 100, 1));
    });

    testWidgets('a tap that trembles a little does nothing either',
        (tester) async {
      final desk = _Desk(_cam(volume: 50));
      await _pump(tester, desk);
      final gesture = await tester
          .startGesture(_at(tester, _geometry(tester).slot.center));
      await gesture.moveBy(const Offset(1, -3));
      await gesture.moveBy(const Offset(-1, 5));
      await gesture.up();
      expect(desk.volumes, isEmpty);
    });

    testWidgets('a step nobody takes is taken back', (tester) async {
      final handle = tester.ensureSemantics();
      final desk = _Desk(_cam(volume: 50), answers: false);
      await _pump(tester, desk);
      tester.semantics.increase(find.semantics.byLabel('Nursery volume'));
      await tester.pump();
      await tester.pump();
      expect(desk.volumes, [55]);
      expect(find.text('50%'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a tap on the slot does nothing', (tester) async {
      final desk = _Desk(_cam(volume: 50));
      for (final form in ChannelForm.values) {
        await _pump(tester, desk, form: form);
        final slot = _geometry(tester).slot;
        for (final at in [
          slot.topLeft + const Offset(4, 4),
          slot.center,
          slot.bottomRight - const Offset(4, 4),
        ]) {
          await tester.tapAt(_at(tester, at));
          await tester.pump();
        }
      }
      expect(desk.volumes, isEmpty);
      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('stops at both ends', (tester) async {
      final desk = _Desk(_cam(volume: 50));
      await _pump(tester, desk);
      final slot = _geometry(tester).slot;
      var gesture =
          await _dragFrom(tester, slot.center, const Offset(0, -900));
      await gesture.up();
      expect(desk.volumes.last, 100);
      gesture = await _dragFrom(tester, slot.center, const Offset(0, 900));
      await gesture.up();
      expect(desk.volumes.last, 0);
    });

    testWidgets('shows the finger while held, the state afterwards',
        (tester) async {
      final desk = _Desk(_cam(volume: 50), answers: false);
      await _pump(tester, desk);
      final gesture = await _dragFrom(
          tester, _geometry(tester).slot.center, const Offset(0, -40));
      final asked = desk.volumes.last.round();
      expect(asked, greaterThan(50));
      // A late state arrives in the middle of the drag.
      desk.show(_cam(volume: 51, level: 0.3));
      await tester.pump();
      expect(find.text('$asked%'), findsOneWidget);
      await gesture.up();
      await tester.pump();
      expect(find.text('51%'), findsOneWidget);
    });

    testWidgets('works while the room is muted or gone', (tester) async {
      for (final camera in [
        _cam(volume: 50, muted: true),
        _cam(volume: 50, status: CameraConnectionStatus.error),
        _cam(volume: 50, silence: 60),
      ]) {
        final desk = _Desk(camera);
        await _pump(tester, desk);
        await tester.pump(const Duration(seconds: 1));
        final gesture = await _dragFrom(
            tester, _geometry(tester).slot.center, const Offset(0, -30));
        await gesture.up();
        expect(desk.volumes.last, greaterThan(50));
      }
    });

    testWidgets('a two-finger scroll on a trackpad leaves it alone',
        (tester) async {
      final desk = _Desk(_cam(volume: 50));
      await _pump(tester, desk);
      final grip = find.descendant(
          of: find.byType(ToyFader), matching: find.byType(GestureDetector));
      await tester.trackpadFling(grip, const Offset(0, -200), 800);
      await tester.pump(const Duration(seconds: 1));
      expect(desk.volumes, isEmpty);
    });

    testWidgets('reads as a slider that steps by five', (tester) async {
      final handle = tester.ensureSemantics();
      final desk = _Desk(_cam());
      await _pump(tester, desk);
      final slider = find.semantics.byLabel('Nursery volume');
      expect(
        slider,
        isSemantics(
          isSlider: true,
          value: '80%',
          increasedValue: '85%',
          decreasedValue: '75%',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      tester.semantics.increase(slider);
      await tester.pump();
      expect(desk.volumes, [85]);
      tester.semantics.decrease(slider);
      tester.semantics.decrease(slider);
      await tester.pump();
      expect(desk.volumes, [85, 80, 75]);
      expect(find.text('75%'), findsOneWidget);
      desk.show(_cam(volume: 98));
      await tester.pump();
      tester.semantics.increase(slider);
      expect(desk.volumes.last, 100);
      handle.dispose();
    });

    testWidgets('listens to the arrow keys and shows that it does',
        (tester) async {
      final desk = _Desk(_cam());
      await _pump(tester, desk);
      PaintPattern ring() => paints
        ..something((method, args) =>
            method == #drawRRect &&
            (args[1] as Paint).style == PaintingStyle.stroke &&
            (args[1] as Paint).strokeWidth == 3);
      final fader = find
          .descendant(
              of: find.byType(ToyFader), matching: find.byType(CustomPaint))
          .first;
      expect(fader, isNot(ring()));
      // The key for the picture comes first.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(fader, ring());
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(desk.volumes, [85, 90, 85]);
    });
  });

  group('keys', () {
    testWidgets('mute says what it will do', (tester) async {
      final desk = _Desk(_cam());
      await _pump(tester, desk);
      await tester.tap(find.bySemanticsLabel('Mute Nursery'));
      await tester.pump(const Duration(seconds: 1));
      expect(desk.calls, ['mute']);
      await tester.tap(find.bySemanticsLabel('Unmute Nursery'));
      await tester.pump(const Duration(seconds: 1));
      expect(desk.calls, ['mute', 'mute']);
      expect(find.bySemanticsLabel('Mute Nursery'), findsOneWidget);
    });

    testWidgets('more opens inside the channel and closes again',
        (tester) async {
      for (final form in ChannelForm.values) {
        await _pump(tester, _Desk(_cam()), form: form);
        final before = tester.getSize(find.byType(ToyChannel));
        final more = find.bySemanticsLabel('More options for Nursery');
        expect(find.text('Details'), findsNothing);
        await tester.tap(more);
        await tester.pump();
        final channel = tester.getRect(find.byType(ToyChannel));
        for (final item in [
          'Dress up', 'Reorder', 'Quality', 'Details', 'Remove', //
        ]) {
          expect(find.text(item), findsOneWidget, reason: '${form.name} $item');
          final key = tester.getRect(find.bySemanticsLabel(item));
          expect(channel.contains(key.center), isTrue);
          expect(key.height, greaterThanOrEqualTo(44), reason: form.name);
        }
        expect(tester.getSize(find.byType(ToyChannel)), before);
        await tester.tap(more);
        await tester.pump();
        expect(find.text('Details'), findsNothing);
      }
    });

    testWidgets('a channel too small for its menu opens a sheet',
        (tester) async {
      final desk = _Desk(_cam());
      await _pump(tester, desk,
          form: ChannelForm.slim, size: const Size(216, 112));
      await tester.tap(find.bySemanticsLabel('More options for Nursery'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.widgetWithText(ListTile, 'Details'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(desk.calls, ['details']);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('a room without camera or choice of quality offers neither',
        (tester) async {
      await _pump(tester, _Desk(_cam()), video: false, quality: false);
      await tester.tap(find.bySemanticsLabel('More options for Nursery'));
      await tester.pump();
      expect(find.bySemanticsLabel('Picture of Nursery'), findsNothing);
      expect(find.text('Quality'), findsNothing);
      expect(find.text('Dress up'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
    });

    testWidgets('choosing closes the menu, then does it', (tester) async {
      final desk = _Desk(_cam());
      await _pump(tester, desk, pictureOn: true);
      for (final (label, call) in [
        ('Dress up', 'dress'),
        ('Reorder', 'reorder'),
        ('Quality', 'quality'),
        ('Details', 'details'),
        ('Remove', 'remove'),
      ]) {
        await tester.tap(find.bySemanticsLabel('More options for Nursery'));
        await tester.pump();
        await tester.tap(find.text(label));
        await tester.pump();
        expect(desk.calls.last, call);
        expect(find.text(label), findsNothing);
      }
      expect(desk.calls, hasLength(5));
    });

    testWidgets('without a menu there is no key for it, nor a trace of it',
        (tester) async {
      final handle = tester.ensureSemantics();
      final more = find.bySemanticsLabel('More options for Nursery');
      for (final form in ChannelForm.values) {
        final desk = _Desk(_cam(volume: 50));
        await _pump(tester, desk, form: form);
        final mute = tester.getSize(find.bySemanticsLabel('Mute Nursery'));
        // Open while the menu is taken away: closes with it.
        await tester.tap(more);
        await tester.pump();
        expect(find.text('Details'), findsOneWidget);
        await _pump(tester, desk, form: form, showMenu: false);
        expect(more, findsNothing, reason: form.name);
        expect(find.semantics.byLabel(RegExp('More')), findsNothing);
        expect(find.text('Details'), findsNothing);
        final wide = tester.getSize(find.bySemanticsLabel('Mute Nursery'));
        expect(wide.height, mute.height);
        final standing =
            form == ChannelForm.strip || form == ChannelForm.radio;
        expect(wide.width, standing ? greaterThan(mute.width + 44) : mute.width,
            reason: form.name);
        await tester.tap(find.bySemanticsLabel('Mute Nursery'));
        expect(desk.calls, ['mute']);
        expect(find.semantics.byLabel('Nursery volume'), findsOne);
        await _pump(tester, desk, form: form);
        expect(find.text('Details'), findsNothing, reason: 'stays closed');
      }
      handle.dispose();
    });

    for (final form in ChannelForm.values) {
      testWidgets('${form.name}: pulling the plug asks to remove the room',
          (tester) async {
        final desk = _Desk(_cam());
        await _pump(tester, desk, form: form);
        await tester.tapAt(_at(tester, _geometry(tester).plug));
        await tester.pump();
        expect(desk.calls, ['remove']);
        expect(desk.volumes, isEmpty);
      });
    }

    testWidgets('a loose plug does the same, and is read out', (tester) async {
      final desk = _Desk(_cam(status: CameraConnectionStatus.error));
      await _pump(tester, desk);
      await tester.tap(find.bySemanticsLabel('Unplug Nursery to remove it'));
      expect(desk.calls, ['remove']);
    });

    testWidgets('a channel to look at keeps its plug', (tester) async {
      final desk = _Desk(_cam());
      await _pump(tester, desk, showMenu: false);
      await tester.tapAt(_at(tester, _geometry(tester).plug));
      expect(desk.calls, isEmpty);
    });

    testWidgets('the menu shields the fader under it', (tester) async {
      final handle = tester.ensureSemantics();
      final desk = _Desk(_cam(volume: 50));
      await _pump(tester, desk);
      await tester.tap(find.bySemanticsLabel('More options for Nursery'));
      await tester.pump();
      final gesture = await _dragFrom(
          tester, _geometry(tester).slot.center, const Offset(0, -40));
      await gesture.up();
      expect(desk.volumes, isEmpty);
      expect(find.semantics.byLabel('Nursery volume'), findsNothing);
      handle.dispose();
    });

    testWidgets('keys answer to the keyboard', (tester) async {
      final desk = _Desk(_cam());
      await _pump(tester, desk);
      Future<void> next() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }

      await next();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await next();
      await next();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(desk.calls, ['video', 'mute']);
    });
  });

  group('odd data', () {
    final names = {
      'empty': '',
      'blank': '  \n ',
      'eighty characters': 'Upstairs bedroom at the far end of the hall ' * 2,
      'one long word': 'Schlafzimmerkameraüberwachung' * 3,
      'arabic': 'غرفة الأطفال الصغيرة في الطابق العلوي',
      'japanese': '子供部屋の赤ちゃん見守りカメラ二階',
      'half an emoji': 'Nursery \uD83D',
    };
    for (final MapEntry(key: what, value: name) in names.entries) {
      testWidgets('$what as a name, smallest sizes, largest text',
          (tester) async {
        for (final (form, size) in _smallest) {
          for (final (camera, saver) in _states.values) {
            await _pump(
              tester,
              _Desk(CameraAudioState(
                cameraId: 'c',
                cameraName: name,
                connectionStatus: camera.connectionStatus,
                isMuted: camera.isMuted,
                silenceDuration: camera.silenceDuration,
                hostBattery: camera.hostBattery,
                audioLevel: double.nan,
                volume: double.nan,
                levelHistory: const [double.nan, double.infinity, -4, 9],
              )),
              form: form,
              size: size,
              saver: saver,
              still: true,
              textScale: 2,
            );
            expect(tester.takeException(), isNull,
                reason: '$form $size ${camera.connectionStatus}');
            expect(find.text('0%'), findsOneWidget);
          }
          await tester.tap(find.bySemanticsLabel(RegExp('^More options for')));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$form $size menu');
          await tester.tap(find.text('Remove'));
          await tester.pump();
        }
      });
    }

    testWidgets('large text stops growing at 1.3', (tester) async {
      await _pump(tester, _Desk(_cam()), textScale: 1.3);
      final at13 = tester.getSize(find.text('Nursery'));
      await _pump(tester, _Desk(_cam()), textScale: 3);
      expect(tester.getSize(find.text('Nursery')), at13);
      await _pump(tester, _Desk(_cam()));
      expect(tester.getSize(find.text('Nursery')).width, lessThan(at13.width));
    });

    testWidgets('no size at all, and no bounds at all', (tester) async {
      for (final form in ChannelForm.values) {
        await _pump(tester, _Desk(_cam()), form: form, size: Size.zero);
        expect(tester.takeException(), isNull, reason: form.name);
        await tester.pumpWidget(MaterialApp(
          home: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ToyChannel(
                camera: _cam(),
                form: form,
                dress: const ChannelDress(),
                actions: _Desk(_cam()).actions(),
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull, reason: form.name);
      }
    });

    testWidgets('every dress in every state', (tester) async {
      for (var i = 0; i < ToyPlastic.values.length; i++) {
        T pick<T>(List<T> all) => all[i % all.length];
        for (final (camera, saver) in _states.values) {
          await _pump(
            tester,
            _Desk(camera),
            saver: saver,
            form: pick(ChannelForm.values),
            dress: ChannelDress(
              plastic: pick(ToyPlastic.values),
              speaker: pick(ToySpeaker.values),
              knob: pick(ToyKnob.values),
              emoji: pick(const [null, '🦊']),
              muffler: pick(ToyMuffler.values),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('motion', () {
    testWidgets('no timer and no frame with reduced motion', (tester) async {
      final timers = await _periodicTimers(() async {
        for (final (camera, saver) in _states.values) {
          final desk = _Desk(camera);
          await _pump(tester, desk, still: true, saver: saver);
          desk.show(_cam(level: 0.5, muted: true));
          await tester.pump();
          expect(tester.binding.transientCallbackCount, 0);
          desk.show(_cam(status: CameraConnectionStatus.error));
          await tester.pump();
          desk.show(_cam(level: 0.5));
          await tester.pump();
          expect(tester.binding.transientCallbackCount, 0);
          expect(tester.binding.hasScheduledFrame, isFalse);
        }
      });
      expect(timers, isEmpty);
    });

    testWidgets('no idle motion with battery saver', (tester) async {
      final timers = await _periodicTimers(() async {
        for (final (camera, _) in _states.values) {
          await _pump(tester, _Desk(camera), saver: true);
        }
      });
      expect(timers.where((t) => t.$2.isActive), isEmpty);
    });

    testWidgets('idles at ten frames a second at most, and stops for good',
        (tester) async {
      final timers = await _periodicTimers(() async {
        for (final (camera, _) in _states.values) {
          await _pump(tester, _Desk(camera));
          await tester.pump(const Duration(seconds: 3));
        }
      });
      expect(timers, isNotEmpty);
      for (final (period, _) in timers) {
        expect(period, greaterThanOrEqualTo(const Duration(milliseconds: 100)));
      }
      expect(timers.where((t) => t.$2.isActive).length, lessThanOrEqualTo(1));
      await tester.pumpWidget(const SizedBox());
      expect(timers.where((t) => t.$2.isActive), isEmpty);
    });

    testWidgets('rests while the app is hidden or the page is covered',
        (tester) async {
      final timers = await _periodicTimers(() async {
        await _pump(tester, _Desk(_cam(silence: 60)));
        for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        // Frames are off while hidden, so ask for the rebuild by hand.
        tester.binding.scheduleForcedFrame();
        await tester.pump();
      });
      expect(timers, hasLength(1));
      expect(timers.single.$2.isActive, isFalse);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }

      final covered = await _periodicTimers(() => tester.pumpWidget(MaterialApp(
            home: TickerMode(
              enabled: false,
              child: ToyChannel(
                camera: _cam(silence: 60),
                form: ChannelForm.slim,
                dress: const ChannelDress(),
                actions: _Desk(_cam()).actions(),
              ),
            ),
          )));
      expect(covered, isEmpty);
    });

    testWidgets('coming back and muting are answered, then it is calm',
        (tester) async {
      final desk = _Desk(_cam(status: CameraConnectionStatus.reconnecting));
      await _pump(tester, desk);
      expect(tester.binding.transientCallbackCount, 0,
          reason: 'no entrance when the screen opens');
      desk.show(_cam());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      desk.show(_cam(muted: true));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('a noisy room does not repaint its neighbour', (tester) async {
      late StateSetter update;
      var level = 0.1;
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: StatefulBuilder(builder: (context, setState) {
            update = setState;
            return Row(children: [
              for (final loud in [true, false])
                SizedBox(
                  width: 178,
                  child: ToyChannel(
                    key: ValueKey(loud),
                    camera: _cam(level: loud ? level : 0.1),
                    form: ChannelForm.strip,
                    dress: const ChannelDress(),
                    actions: _Desk(_cam()).actions(),
                  ),
                ),
            ]);
          }),
        ),
      ));
      // The recorded picture of a layer is only replaced by painting again.
      Object? picture(bool loud) {
        Layer? layer = tester
            .renderObject<RenderRepaintBoundary>(find
                .descendant(
                    of: find.byKey(ValueKey(loud)),
                    matching: find.byType(RepaintBoundary))
                .first)
            .debugLayer;
        while (layer is ContainerLayer) {
          layer = layer.firstChild;
        }
        return (layer as PictureLayer?)?.picture;
      }

      final own = picture(true), other = picture(false);
      expect(own, isNotNull);
      update(() => level = 0.9);
      await tester.pump();
      expect(identical(picture(true), own), isFalse);
      expect(identical(picture(false), other), isTrue);
    });
  });

  group('drawing', () {
    test('bars show the loudest moment of each stretch, newest right', () {
      expect(soundBars(const [], 12), List.filled(12, 0.0));
      final minute = List.filled(kLevelHistoryCapacity, 0.1);
      minute[kLevelHistoryCapacity - 1] = 0.9;
      minute[0] = 0.6;
      final bars = soundBars(minute, 12);
      expect(bars.first, closeTo(0.6, 0.02));
      expect(bars.last, closeTo(0.9, 0.02));
      expect(bars[5], closeTo(0.1, 0.02));

      final short = soundBars(const [0.5, 0.8], 24);
      expect(short.last, closeTo(0.8, 0.02));
      expect(short.take(23), everyElement(0));

      final long = soundBars(
          [1.0, ...List.filled(kLevelHistoryCapacity, 0.2)], 12);
      expect(long.first, closeTo(0.2, 0.02), reason: 'older than a minute');
      expect(soundBars(const [double.nan, 7, -1], 3), [0, 0, 1]);
      expect(soundBars(const [1], 0), isEmpty);
    });

    test('rings light up from the middle with the level', () {
      expect(SpeakerHoles.litRings(0), 0);
      expect(SpeakerHoles.litRings(0.25), 0);
      expect(SpeakerHoles.litRings(0.45), 1);
      expect(SpeakerHoles.litRings(0.7), 3);
      expect(SpeakerHoles.litRings(1), 4);
      expect(SpeakerHoles.litRings(double.nan), 0);
      for (final pattern in ToySpeaker.values) {
        for (final radius in [73.0, 29.0, 0.0]) {
          final holes = SpeakerHoles(pattern, radius);
          expect(holes.rings, hasLength(4));
          for (final ring in holes.rings) {
            final box = ring.getBounds();
            expect(box.isFinite, isTrue, reason: '$pattern $radius');
            expect(box.longestSide, lessThanOrEqualTo(2 * radius + 0.01));
            // So that every step of the level shows. On a small speaker the
            // shortest slots are left out.
            if (radius > 60) expect(box.isEmpty, isFalse, reason: '$pattern');
          }
          if (radius > 0) {
            expect(holes.centre.contains(Offset.zero), isTrue);
          }
        }
      }
    });

    test('no cable ends in the air: it bows over the edge and goes behind', () {
      for (final edge in [18.75, 26.0]) {
        for (final (loop, name) in [
          (ToyArt.cableLoop(edge, side: 28), 'right'),
          (ToyArt.cableLoop(edge, side: -27), 'down'),
          (ToyArt.cableLoop(edge, side: 28, lift: 34), 'being plugged in'),
          (ToyArt.looseLoop(edge), 'loose'),
        ]) {
          final line = loop.computeMetrics().single;
          final ends = [
            line.getTangentForOffset(0)!.position,
            line.getTangentForOffset(line.length)!.position,
          ];
          expect(ends.where((p) => p.dy > -edge + 10), isNotEmpty,
              reason: '$name: one end is behind the channel');
          final box = loop.getBounds();
          expect(box.top, lessThan(-edge - 6), reason: '$name: can be seen');
          expect(box.width, greaterThan(15), reason: '$name: is no line');
        }
      }
    });

    test('reads the path notation of the drawings', () {
      final box = toyPath('M1 2 h10 v5 H1 Z m2 1 l3 0');
      expect(box.getBounds(), const Rect.fromLTRB(1, 2, 11, 7));
      final round = toyPath('M-4 0 A4 4 0 1 0 4 0 A4 4 0 1 0 -4 0 Z');
      expect(round.getBounds().height, closeTo(8, 0.1));
      expect(toyPath('M0 0 Q nonsense').getBounds().isFinite, isTrue);
      expect(toyPath('M0 0 Z 1 2').getBounds().isFinite, isTrue);
    });
  });
}
