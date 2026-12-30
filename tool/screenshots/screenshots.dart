// Draws the pictures in docs/screenshots from the app itself, with made-up
// rooms. Run it again when the design changes:
//
//   flutter test tool/screenshots/screenshots.dart
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/media_volume_provider.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/picture_editor_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/dress_option.dart';

import '../../test/features/onboarding/setup_harness.dart';
import 'stage.dart';

void main() {
  setUpAll(() async {
    await loadStageFonts();
    Directory('docs/screenshots').createSync(recursive: true);
  });

  void shot(
    String name, {
    Size size = phoneSize,
    AppLook look = AppLook.toy,
    List<CameraAudioState>? rooms,
    bool fresh = false,
    bool phone = false,
    Future<void> Function(WidgetTester tester, SetupHarness app)? then,
  }) {
    testWidgets(name, (tester) async {
      final app = await openStage(tester,
          size: size, look: look, rooms: rooms, fresh: fresh, phone: phone);
      await settle(tester);
      await then?.call(tester, app);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final image = await captureStage(tester, size);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('docs/screenshots/$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
      await app.close(tester);
    });
  }

  Future<void> sessions(WidgetTester tester, SetupHarness app) async =>
      app.router.go('/sessions');

  shot('playful-monitor', rooms: eveningRooms);
  shot('playful-trouble', rooms: troubledRooms);
  shot('playful-volume', rooms: eveningRooms, then: (tester, app) async {
    app.container.read(mediaVolumeProvider.notifier).state = 0.13;
  });
  shot('playful-sessions', then: sessions);
  shot('playful-rooms');
  shot('playful-dress-up', rooms: eveningRooms, then: (tester, app) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(DressUpScreen.route(cameraId: 'a', index: 0));
  });
  shot('playful-colour', rooms: eveningRooms, then: (tester, app) async {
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
    await tester.runAsync(() async => picture = await toyFox());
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
            builder: (_) => withPictures(eveningRooms, which)));
    await settle(tester);
  }

  shot('playful-picture',
      size: const Size(390, 760),
      rooms: eveningRooms,
      then: (tester, _) => pictures(tester, {'a'}));
  shot('playful-pictures',
      size: const Size(780, 316),
      rooms: eveningRooms,
      then: (tester, _) => pictures(tester, {'a', 'b', 'c'}));
  shot('playful-tablet', size: tabletSize, rooms: [...eveningRooms, workshop],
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
  shot('plain-monitor', look: AppLook.plain, rooms: eveningRooms);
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
