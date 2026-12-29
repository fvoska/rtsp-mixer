// Draws the pictures in docs/screenshots from the app itself, with made-up
// rooms. Run it again when the design changes:
//
//   flutter test tool/screenshots/screenshots.dart
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/media_volume_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_status.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/picture_editor_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/dress_option.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_monitor.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';
import 'package:rtsp_mixer/features/transfer/services/settings_link.dart';

import '../../test/features/onboarding/setup_harness.dart';

const _phone = Size(390, 844);
const _tablet = Size(1180, 760);

/// A minute of a room: quiet, with someone stirring [at] some moments.
List<double> _minute(int seed, List<double> at, {double loud = 0.85}) {
  final random = math.Random(seed);
  return [
    for (var i = 0; i < 240; i++)
      (0.06 +
              random.nextDouble() * 0.07 +
              at.fold(0.0, (sum, moment) {
                final d = (i / 240 - moment) * 14;
                return sum +
                    math.exp(-d * d) * loud * (0.6 + random.nextDouble() * 0.4);
              }))
          .clamp(0.0, 1.0),
  ];
}

CameraAudioState _room(
  String id,
  String name, {
  double volume = 80,
  bool muted = false,
  List<double> history = const [],
  CameraConnectionStatus status = CameraConnectionStatus.playing,
}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: name,
      volume: volume,
      isMuted: muted,
      connectionStatus: status,
      audioLevel: history.isEmpty ? 0 : history.last,
      levelHistory: history,
      availableQualities: const {'low': 'x', 'high': 'y'},
      activeQuality: 'low',
    );

final _nursery =
    _room('a', 'Nursery', volume: 85, history: _minute(1, [0.3, 0.55, 0.98]));
final _bigKid = _room('b', 'Big kid room',
    volume: 60, history: _minute(2, [0.72], loud: 0.4));
final _guest = _room('c', 'Guest room',
    volume: 70, muted: true, history: _minute(3, []));

final _workshop = _room('d', 'Workshop',
    volume: 45, history: _minute(5, [0.5, 0.62], loud: 0.3));

final _evening = [_nursery, _bigKid, _guest];

/// One room lost in the middle of the night.
final _trouble = [
  _nursery.copyWith(audioLevel: 0.08, levelHistory: _minute(4, [0.2])),
  _room('b', 'Big kid room',
      volume: 60, status: CameraConnectionStatus.reconnecting),
];

Session _night(DateTime from, Duration length, {int? dropAt, bool on = false}) {
  final events = <HealthEvent>[];
  void add(int seconds, HealthEventType type, [String? id, String? name]) =>
      events.add(HealthEvent(
        timestamp: from.add(Duration(seconds: seconds)),
        type: type,
        cameraId: id,
        cameraName: name,
      ));
  add(0, HealthEventType.monitoringStarted);
  add(2, HealthEventType.streamStarted, 'a', 'Nursery');
  add(3, HealthEventType.streamStarted, 'b', 'Big kid room');
  if (dropAt != null) {
    add(dropAt, HealthEventType.streamError, 'a', 'Nursery');
    add(dropAt + 2, HealthEventType.reconnectAttempt, 'a', 'Nursery');
    add(dropAt + 40, HealthEventType.reconnectSuccess, 'a', 'Nursery');
  }
  if (!on) add(length.inSeconds, HealthEventType.monitoringStopped);
  return Session(
    id: '${from.day}',
    startedAt: from,
    endedAt: on ? null : from.add(length),
    cameras: const [(id: 'a', name: 'Nursery'), (id: 'b', name: 'Big kid room')],
    events: events,
  );
}

SessionHistory _history({required bool listening}) {
  final now = DateTime.now();
  DateTime evening(int daysAgo, int minute) =>
      DateTime(now.year, now.month, now.day - daysAgo, 22, minute);
  return SessionHistory(
    current: listening
        ? _night(now.subtract(const Duration(hours: 6, minutes: 12)),
            Duration.zero, on: true)
        : null,
    past: [
      _night(evening(1, 48), const Duration(hours: 7, minutes: 43),
          dropAt: 12360),
      _night(evening(2, 21), const Duration(hours: 8, minutes: 5)),
      _night(evening(3, 57), const Duration(hours: 7, minutes: 20),
          dropAt: 9000),
      _night(evening(4, 33), const Duration(hours: 6, minutes: 51)),
      _night(evening(5, 40), const Duration(hours: 7, minutes: 58)),
    ],
  );
}

/// What a camera sees at night, drawn: no pictures of real rooms here.
class _NightView extends CustomPainter {
  const _NightView(this.room);

  final String room;

  static Color _grey(int v) => Color.fromARGB(255, v, v, v);

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on 160 by 90 and cut to fit.
    final scale = math.max(size.width / 160, size.height / 90);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate((size.width - 160 * scale) / 2, (size.height - 90 * scale) / 2)
      ..scale(scale);
    void box(double l, double t, double w, double h, int v, [double r = 0]) =>
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
            Paint()..color = _grey(v));
    void oval(double x, double y, double rx, double ry, int v) =>
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset(x, y), width: rx * 2, height: ry * 2),
            Paint()..color = _grey(v));
    box(0, 0, 160, 90, 104);
    box(0, 62, 160, 28, 78);
    switch (room) {
      case 'a':
        // A cot with someone asleep, and a mobile above it.
        box(112, 8, 30, 30, 62, 2);
        box(114, 10, 12, 26, 138);
        box(128, 10, 12, 26, 138);
        box(56, 0, 1, 14, 60);
        box(42, 14, 30, 1.5, 60);
        for (final (x, y) in const [(43.0, 22.0), (57.0, 25.0), (70.0, 21.0)]) {
          box(x - 0.4, 15, 0.8, y - 15, 60);
          oval(x, y, 3.4, 3.4, 196);
        }
        box(22, 40, 78, 40, 150, 4);
        box(26, 44, 70, 24, 176, 3);
        oval(42, 57, 7, 6.5, 226);
        box(47, 51, 42, 14, 206, 7);
        for (var x = 24.0; x < 98; x += 6.6) {
          box(x, 42, 1.8, 36, 232, 0.9);
        }
        box(20, 38, 82, 4, 240, 2);
        box(20, 76, 82, 5, 240, 2);
      case 'b':
        // A bed under a shelf.
        box(94, 16, 48, 3, 62);
        for (final (x, h) in const [
          (97.0, 10.0), (102.0, 12.0), (107.0, 9.0), (113.0, 11.0), //
        ]) {
          box(x, 16 - h, 4, h, 160, 0.6);
        }
        oval(130, 12, 5, 4.5, 200);
        box(16, 30, 9, 48, 190, 3);
        box(22, 50, 112, 24, 160, 4);
        box(27, 44, 26, 12, 236, 5);
        oval(46, 45, 7, 6.5, 214);
        canvas.drawPath(
            Path()
              ..moveTo(52, 52)
              ..quadraticBezierTo(72, 36, 100, 46)
              ..quadraticBezierTo(126, 48, 134, 54)
              ..lineTo(134, 68)
              ..lineTo(52, 68)
              ..close(),
            Paint()..color = _grey(206));
        box(130, 44, 7, 34, 190, 3);
      default:
        // An armchair and a lamp that is off.
        box(112, 20, 2, 52, 60);
        canvas.drawPath(
            Path()
              ..moveTo(104, 12)
              ..lineTo(122, 12)
              ..lineTo(128, 28)
              ..lineTo(98, 28)
              ..close(),
            Paint()..color = _grey(186));
        oval(113, 73, 12, 3, 60);
        box(38, 28, 48, 40, 168, 9);
        box(30, 44, 14, 34, 196, 6);
        box(80, 44, 14, 34, 196, 6);
        box(42, 54, 40, 16, 214, 5);
    }
    // Darker to the edges, as those cameras see it.
    canvas
      ..drawRect(
        const Rect.fromLTWH(0, 0, 160, 90),
        Paint()
          ..shader = const RadialGradient(
            radius: 0.95,
            colors: [Color(0x00000000), Color(0x99000000)],
            stops: [0.45, 1],
          ).createShader(const Rect.fromLTWH(0, 0, 160, 90)),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_NightView old) => room != old.room;
}

/// A toy fox in front of a wall, for the editor: drawn like the rest.
Future<ui.Image> _toyFox() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 800, 640),
        Paint()..color = const Color(0xFFC9D8DC));
  final paint = Paint()..isAntiAlias = true;
  void shape(List<Offset> points, int color, {double round = 0}) {
    final path = Path()..addPolygon(points, true);
    paint
      ..color = Color(color)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = round
      ..strokeJoin = StrokeJoin.round;
    if (round > 0) canvas.drawPath(path, paint);
    paint.style = PaintingStyle.fill;
  }

  void dot(double x, double y, double r, int color) =>
      canvas.drawCircle(Offset(x, y), r, paint..color = Color(color));
  for (final side in const [-1, 1]) {
    double x(double from) => 400 + side * from;
    shape([Offset(x(190), 90), Offset(x(60), 190), Offset(x(200), 290)],
        0xFFD9692B, round: 40);
    shape([Offset(x(170), 130), Offset(x(100), 195), Offset(x(172), 250)],
        0xFF3B2A26, round: 16);
  }
  shape(const [
    Offset(200, 260), Offset(600, 260), Offset(560, 420), //
    Offset(400, 540), Offset(240, 420),
  ], 0xFFD9692B, round: 60);
  for (final side in const [-1, 1]) {
    double x(double from) => 400 + side * from;
    shape([Offset(x(200), 350), Offset(x(60), 400), Offset(x(6), 530),
      Offset(x(150), 440)], 0xFFF7EBDD, round: 24);
    dot(x(96), 330, 22, 0xFF1F1715);
    dot(x(90), 322, 7, 0xFFFFFFFF);
  }
  dot(400, 520, 30, 0xFF1F1715);
  final drawing = recorder.endRecording();
  return drawing.toImage(800, 640);
}

/// The live monitor with pictures. No video in here, so the desk gets drawn
/// ones instead.
Widget _withPictures(List<CameraAudioState> rooms, Set<String> pictures) =>
    Scaffold(
      body: SafeArea(
        child: ToyMonitor(
          props: LiveDeskProps(
            cameras: rooms,
            status: sessionStatusOf(rooms),
            pictures: pictures,
            onPictures: (_) {},
            onAddRoom: () {},
            onStop: () {},
            onRemoveRoom: (_) {},
            onReorder: (_) {},
            picture: (id) => CustomPaint(
              painter: _NightView(id),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );

/// A code to look at, with nothing behind it.
class _ShownLink extends SettingsLink implements SettingsOffer {
  const _ShownLink();

  @override
  Future<SettingsOffer> offer(SettingsBundle bundle) async => this;
  @override
  String get code => SettingsTicket(
        addresses: const ['192.168.1.20'],
        port: 40123,
        id: 'only-a-picture',
        key: Uint8List(SettingsTicket.keyBytes),
      ).code;
  @override
  Future<void> get delivered => Completer<void>().future;
  @override
  Future<void> close() async {}
}

void main() {
  setUpAll(() async {
    await loadSetupFonts();
    final icons = FontLoader('MaterialIcons')
      ..addFont(File('${Platform.environment['FLUTTER_ROOT']}'
              '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
          .readAsBytes()
          .then(ByteData.sublistView));
    final mono = FontLoader('Roboto Mono')
      ..addFont(File('assets/fonts/RobotoMono-Regular.ttf')
          .readAsBytes()
          .then(ByteData.sublistView));
    // The system draws emojis; here that has to be brought along.
    final emoji = File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
    if (emoji.existsSync()) {
      await (FontLoader('Noto Color Emoji')
            ..addFont(emoji.readAsBytes().then(ByteData.sublistView)))
          .load();
    }
    await icons.load();
    await mono.load();
    Directory('docs/screenshots').createSync(recursive: true);
  });

  void shot(
    String name, {
    Size size = _phone,
    AppLook look = AppLook.toy,
    List<CameraAudioState>? rooms,
    bool fresh = false,
    bool phone = false,
    Future<void> Function(WidgetTester tester, SetupHarness app)? then,
  }) {
    testWidgets(name, (tester) async {
      final app = SetupHarness(
        stored: fresh
            ? const {}
            : {
                ...SetupHarness.consoleUser,
                'onboarding_done': 'true',
                'selected_cameras': '["a","b"]',
                if (phone)
                  'peer_cameras': jsonEncode([
                    ProtectCamera.peer(
                      id: 'p',
                      hostId: 'h',
                      name: 'Old Pixel',
                      url: 'http://100.64.0.1:47831/roomtone/v1/audio.wav?token=t',
                    ).toJson(),
                  ]),
              },
        link: const _ShownLink(),
        phonesAnswer: true,
        permissions: FakePermissions(needed: false)
          ..notification = true
          ..battery = true,
        battery: phone
            ? const BatteryStatus(percent: 62, plugged: false)
            : null,
        console: FakeConsole(cameras: [
          camera('a', 'Nursery'),
          camera('b', 'Big kid room'),
          camera('c', 'Guest room'),
          const ProtectCamera(id: 'd', name: 'Front door', state: 'CONNECTED'),
        ]),
      );
      app.container.read(channelDressProvider.notifier)
        ..setDress(
            'a',
            const ChannelDress(
                emoji: '🌙', speaker: ToySpeaker.sun))
        ..setDress(
            'b',
            const ChannelDress(
                plastic: ToyPlastic.sunflower, knob: ToyKnob.car));
      await app.open(tester, size: size, look: fresh ? null : look);
      app.container.read(sessionHistoryProvider.notifier).state =
          AsyncData(_history(listening: rooms != null));
      if (rooms != null) {
        app.player.state = AsyncData(MonitoringState(cameras: rooms));
      }
      await settle(tester);
      await then?.call(tester, app);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final view = tester.binding.renderViews.single;
        final layer = view.debugLayer! as OffsetLayer;
        final image = await layer.toImage(Offset.zero & size, pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('docs/screenshots/$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
      await app.close(tester);
    });
  }

  Future<void> sessions(WidgetTester tester, SetupHarness app) async =>
      app.router.go('/sessions');

  shot('playful-monitor', rooms: _evening);
  shot('playful-trouble', rooms: _trouble);
  shot('playful-volume', rooms: _evening, then: (tester, app) async {
    app.container.read(mediaVolumeProvider.notifier).state = 0.13;
  });
  shot('playful-sessions', then: sessions);
  shot('playful-rooms');
  shot('playful-dress-up', rooms: _evening, then: (tester, app) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(DressUpScreen.route(cameraId: 'a', index: 0));
  });
  shot('playful-colour', rooms: _evening, then: (tester, app) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(DressUpScreen.route(cameraId: 'b', index: 1));
    await settle(tester);
    app.container.read(channelDressProvider.notifier).setDress(
        'b',
        ChannelDress(
            plastic: ToyPlastic.parse('#7fdcc4'),
            speaker: ToySpeaker.honeycomb,
            knob: ToyKnob.flower,
            emoji: '🦊'));
    await settle(tester);
    await tester.tap(find.byWidgetPredicate((w) =>
        w is DressOption && w.label.startsWith('Your own colour')));
  });
  shot('playful-cover', then: (tester, app) async {
    late ui.Image picture;
    await tester.runAsync(() async => picture = await _toyFox());
    tester.state<NavigatorState>(find.byType(Navigator).first).push(
        PictureEditorScreen.route(picture,
            const ChannelDress(plastic: ToyPlastic.grape, speaker: ToySpeaker.sun), PictureUse.cover));
    await settle(tester);
    await tester.tap(find.text('Cut out'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
  shot('playful-copy', then: (tester, app) async {
    app.router.go('/copy');
    await settle(tester);
    await tester.tap(find.text('Show QR code'));
  });

  Future<void> pictures(WidgetTester tester, Set<String> which) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).push(
        MaterialPageRoute<void>(
            builder: (_) => _withPictures(_evening, which)));
    await settle(tester);
  }

  shot('playful-picture',
      size: const Size(390, 760),
      rooms: _evening,
      then: (tester, _) => pictures(tester, {'a'}));
  shot('playful-pictures',
      size: const Size(780, 316),
      rooms: _evening,
      then: (tester, _) => pictures(tester, {'a', 'b', 'c'}));
  shot('playful-tablet', size: _tablet, rooms: [..._evening, _workshop],
      then: (tester, app) async {
    app.container.read(channelDressProvider.notifier)
      ..setDress(
          'b',
          ChannelDress(
              plastic: ToyPlastic.parse('#7fdcc4'),
              speaker: ToySpeaker.honeycomb,
              knob: ToyKnob.flower,
              emoji: '🦊'))
      ..setDress(
          'c',
          const ChannelDress(
              plastic: ToyPlastic.grape,
              knob: ToyKnob.cloud,
              muffler: ToyMuffler.teddy))
      ..setDress(
          'd',
          const ChannelDress(
              plastic: ToyPlastic.tangerine,
              speaker: ToySpeaker.waves,
              knob: ToyKnob.sun,
              emoji: '🔧'));
  });
  Future<void> landing(WidgetTester tester, SetupHarness app) async =>
      app.router.go('/landing');
  shot('playful-landing', phone: true, then: landing);
  shot('plain-landing', look: AppLook.plain, phone: true, then: landing);
  shot('plain-monitor', look: AppLook.plain, rooms: _evening);
  shot('plain-sessions', look: AppLook.plain, then: sessions);
  shot('playful-settings', then: (tester, app) async {
    app.router.go('/settings');
  });
  shot('playful-appearance', size: const Size(390, 1180),
      then: (tester, app) async {
    app.router.go('/settings/appearance');
    await settle(tester);
    app.container
        .read(settingsProvider.notifier)
        .setColors(const ThemeColors(theme: ColorTheme.plum));
  });
  shot('setup-look', fresh: true);
}
