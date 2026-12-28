// Draws the pictures in docs/screenshots from the app itself, with made-up
// rooms. Run it again when the design changes:
//
//   flutter test tool/screenshots/screenshots.dart
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';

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
              },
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
  shot('playful-sessions', then: sessions);
  shot('playful-rooms');
  shot('playful-dress-up', rooms: _evening, then: (tester, app) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(DressUpScreen.route(cameraId: 'a', index: 0));
  });
  shot('playful-tablet', size: _tablet, rooms: _evening);
  shot('plain-monitor', look: AppLook.plain, rooms: _evening);
  shot('plain-sessions', look: AppLook.plain, then: sessions);
  shot('setup-look', fresh: true);
}
