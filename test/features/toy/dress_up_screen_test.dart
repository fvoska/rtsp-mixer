import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/audio_level_meter.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/toy/helpers/dress_preview.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_geometry.dart';
import 'package:rtsp_mixer/features/toy/models/channel_mood.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/dress_option.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_key.dart';

import '../../support/logging.dart';

CameraAudioState _room(
  String id,
  String name, {
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  double level = 0.1,
  double volume = 80,
  bool muted = false,
}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: name,
      connectionStatus: status,
      audioLevel: level,
      volume: volume,
      isMuted: muted,
    );

/// Records every call that would touch a stream.
class _Audio extends AudioPlayerNotifier {
  _Audio(this.rooms);

  final List<CameraAudioState> rooms;
  final calls = <String>[];

  @override
  Future<MonitoringState> build() async => MonitoringState(cameras: rooms);

  void show(List<CameraAudioState> rooms) =>
      state = AsyncData(MonitoringState(cameras: rooms));

  @override
  void setVolume(int cameraIndex, double volume) => calls.add('volume');

  @override
  void toggleMute(int cameraIndex) => calls.add('mute');

  @override
  Future<void> removeCamera(String cameraId) async => calls.add('remove');

  @override
  Future<void> setVideoEnabledForCamera(String cameraId, bool enabled) async =>
      calls.add('video');
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  installAppLoggerTestIsolation();

  late StorageService storage;
  late _Audio audio;
  late ProviderContainer container;

  ProviderContainer open({
    List<CameraAudioState>? rooms,
    Random? random,
  }) {
    final c = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(storage),
      audioPlayerProvider.overrideWith(
        () => audio = _Audio(rooms ?? [_room('a', 'Nursery')]),
      ),
      if (random != null) dressRandomProvider.overrideWithValue(random),
    ]);
    addTearDown(c.dispose);
    return container = c;
  }

  setUp(() => storage = StorageService.inMemory());

  /// Shows the screen on top of another one, as the app does.
  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    String id = 'a',
    int index = 0,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: navigator,
        theme: theme ?? ToyTheme.night,
        home: const Scaffold(body: Text('Monitor')),
      ),
    ));
    navigator.currentState!
        .push(DressUpScreen.route(cameraId: id, index: index));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  ToyChannel preview(WidgetTester tester) =>
      tester.widget<ToyChannel>(find.byType(ToyChannel));
  ChannelDress dress([String id = 'a']) =>
      container.read(channelDressProvider)[id]!;

  Finder option(String label) => find.byWidgetPredicate(
      (w) => w is DressOption && w.label == label);
  Future<void> pick(WidgetTester tester, String label) async {
    await tester.ensureVisible(option(label));
    await tester.tap(option(label));
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.text(key));
    await tester.pump();
  }

  /// Puts an emoji on through the sheet.
  Future<void> stick(WidgetTester tester, String name) async {
    await pick(tester, 'Emoji sticker');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.bySemanticsLabel(name));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('picking', () {
    final picks = <String, ChannelDress>{
      'Grape plastic': const ChannelDress(plastic: ToyPlastic.grape),
      'Sun rays speaker': const ChannelDress(speaker: ToySpeaker.sun),
      'Toy car fader': const ChannelDress(knob: ToyKnob.car),
      'Sun fader': const ChannelDress(knob: ToyKnob.sun),
      'Mitten when muted': const ChannelDress(muffler: ToyMuffler.mitten),
    };
    for (final MapEntry(key: label, value: expected) in picks.entries) {
      testWidgets('$label is worn at once', (tester) async {
        open();
        await show(tester);
        expect(tester.widget<DressOption>(option(label)).selected, isFalse);
        await pick(tester, label);
        expect(dress(), expected);
        expect(preview(tester).dress, expected);
        expect(tester.widget<DressOption>(option(label)).selected, isTrue);
      });
    }

    testWidgets('any colour can be the plastic, dragged or typed',
        (tester) async {
      open();
      await show(tester);
      await pick(tester, 'Your own colour');
      await tester.pump(const Duration(seconds: 1));
      final field = find.bySemanticsLabel(RegExp('^Shades'));
      await tester.dragFrom(
          tester.getCenter(field), tester.getSize(field).bottomRight(Offset.zero));
      await tester.pump();
      await tester.tap(find.text('Use this colour'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final dragged = HSVColor.fromColor(dress().plastic.color!);
      expect(dragged.saturation, 1);
      expect(dragged.value, closeTo(0.42, 0.01));

      Future<void> type(String code) async {
        await pick(tester, 'Your own colour ${dress().plastic.name}');
        await tester.pump(const Duration(seconds: 1));
        await tester.enterText(find.byType(TextField), code);
        await tester.pump();
      }

      await type('#3A7BD5');
      await tester.tap(find.text('Use this colour'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(dress().plastic.name, '#3a7bd5');

      await pick(tester, 'Your own colour #3a7bd5');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Use this colour'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(dress().plastic.name, '#3a7bd5', reason: 'opening changes nothing');

      await type('808080');
      expect(find.textContaining('Grey is for lost rooms'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'no code');
      await tester.pump();
      expect(find.textContaining('A code looks like'), findsOneWidget);
      Navigator.of(tester.element(find.byType(TextField))).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(dress().plastic.name, '#3a7bd5', reason: 'nothing was chosen');

      await pick(tester, 'Pink plastic');
      expect(dress().plastic, ToyPlastic.pink);
    });

    testWidgets('any emoji can be the sticker, picked or typed',
        (tester) async {
      open();
      await show(tester);
      await pick(tester, 'Emoji sticker');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.bySemanticsLabel('Fox'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(dress().emoji, '🦊');

      await pick(tester, 'Emoji sticker 🦊');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      expect(find.text('That is not an emoji.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'x🐧');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(dress().emoji, '🐧');

      await pick(tester, 'No sticker');
      expect(dress().emoji, isNull);
    });

    testWidgets('one part keeps the others, "none" takes the sticker off',
        (tester) async {
      open();
      await show(tester);
      await stick(tester, 'Owl');
      await pick(tester, 'Leaf plastic');
      expect(
        dress(),
        const ChannelDress(plastic: ToyPlastic.leaf, emoji: '🦉'),
      );
      await pick(tester, 'No sticker');
      expect(dress(), const ChannelDress(plastic: ToyPlastic.leaf));
    });

    testWidgets('goes back to the last picture sticker, also after a restart',
        (tester) async {
      final one = base64.encode(img.encodeJpg(img.Image(width: 9, height: 9)));
      final two = base64.encode(img.encodeJpg(img.Image(width: 8, height: 8)));
      const last = 'Last picture sticker';
      open();
      container
          .read(channelDressProvider.notifier)
          .setDress('a', ChannelDress(picture: one));
      await show(tester);
      expect(option(last), findsNothing, reason: 'it is the one worn');
      await stick(tester, 'Fox');
      await tester.pumpWidget(const SizedBox());
      container.dispose();

      open();
      await show(tester);
      expect(dress().emoji, '🦊');
      await pick(tester, last);
      expect((dress().picture, dress().emoji), (one, null));
      expect(option(last), findsNothing);
      await pick(tester, 'No sticker');
      await pick(tester, last);
      expect(dress().picture, one);

      // Two pictures take turns.
      container
          .read(channelDressProvider.notifier)
          .setDress('a', dress().copyWith(picture: two));
      await tester.pump();
      await pick(tester, last);
      expect(dress().picture, one);
      await pick(tester, last);
      expect(dress().picture, two);
    });

    testWidgets('starts from what the camera wears by its place in the mix',
        (tester) async {
      open(rooms: [_room('a', 'Nursery'), _room('b', 'Kitchen')]);
      await show(tester, id: 'b', index: 1);
      expect(preview(tester).dress, ChannelDress.defaultFor(1));
      await pick(tester, 'Ball fader');
      expect(dress('b'), ChannelDress.defaultFor(1).copyWith(knob: ToyKnob.ball));
      expect(container.read(channelDressProvider).containsKey('a'), isFalse);
    });

    testWidgets('survives a restart', (tester) async {
      open();
      await show(tester);
      await pick(tester, 'Pink plastic');
      await stick(tester, 'Fox');
      await tester.pumpWidget(const SizedBox());
      container.dispose();

      open();
      await show(tester);
      expect(
        preview(tester).dress,
        const ChannelDress(plastic: ToyPlastic.pink, emoji: '🦊'),
      );
    });

    testWidgets('every option says what it is and whether it is worn',
        (tester) async {
      final semantics = tester.ensureSemantics();
      open();
      await show(tester);
      const worn = {
        'Tomato plastic',
        'Dots speaker',
        'Block fader',
        'No sticker',
        'Sock when muted',
      };
      const others = {
        'Sunflower plastic', 'Tangerine plastic', 'Pink plastic',
        'Grape plastic', 'Sky plastic', 'Leaf plastic', 'Your own colour',
        'Slots speaker', 'Sun rays speaker', 'Grid speaker', 'Rings speaker',
        'Swirl speaker', 'Honeycomb speaker', 'Waves speaker',
        'Ball fader', 'Toy car fader', 'Brick fader', 'Sun fader',
        'Flower fader', 'Star fader', 'Cloud fader',
        'Emoji sticker', 'Picture sticker',
        'Your own picture when muted', 'Mitten when muted', 'Pillow when muted',
        'Woolly hat when muted', 'Pacifier when muted', 'Teddy when muted',
        'Rubber duck when muted',
      };
      expect(find.byType(DressOption), findsNWidgets(35));
      for (final label in {...worn, ...others}) {
        expect(
          tester.getSemantics(option(label)),
          isSemantics(
            label: label,
            isButton: true,
            hasSelectedState: true,
            isSelected: worn.contains(label),
            hasTapAction: true,
          ),
        );
      }
      semantics.dispose();
    });

    testWidgets('works from a screen reader and has room for a thumb',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final size in const [Size(390, 844), Size(320, 480)]) {
        open();
        await show(tester, size: size);
        for (final e in find.byType(DressOption).evaluate()) {
          expect(e.size!.shortestSide, greaterThanOrEqualTo(48));
        }
      }
      tester.semantics.performAction(
        find.semantics.byLabel('Sky plastic'),
        SemanticsAction.tap,
      );
      await tester.pump();
      expect(dress().plastic, ToyPlastic.sky);
      semantics.dispose();
    });
  });

  group('preview', () {
    testWidgets('plays made-up sound, whatever the room does',
        (tester) async {
      open();
      await show(tester);
      for (final rooms in [
        [_room('a', 'Nursery', level: 0)],
        [_room('a', 'Nursery', level: 0.9)],
        for (final status in CameraConnectionStatus.values)
          [_room('a', 'Nursery', status: status)],
        [_room('a', 'Nursery').copyWith(silenceDuration: 42)],
        <CameraAudioState>[],
      ]) {
        audio.show(rooms);
        await tester.pump();
        final words = <String>{};
        for (var i = 0; i < 60; i++) {
          final before = preview(tester).camera;
          await tester.pump(kLevelPollInterval);
          final camera = preview(tester).camera;
          expect(camera.levelSamples, before.levelSamples + 1);
          expect(camera.levelHistory, hasLength(kLevelHistoryCapacity));
          expect(camera.levelHistory.last, camera.audioLevel);
          expect(ChannelMood.of(camera).isGone, isFalse);
          words.add(ChannelMood.of(camera).words);
        }
        expect(words, {'Quiet', 'Some noise', 'Loud'});
      }
      expect(audio.calls, isEmpty);
    });

    testWidgets('starts with something to hear', (tester) async {
      open();
      await show(tester);
      expect(ChannelMood.of(preview(tester).camera).words, isNot('Quiet'));
    });

    test('bars of the sample keep their height while they move', () {
      List<double?> bars(int sample) => levelBars(
            previewRoom(id: 'a', name: 'A', sample: sample).levelHistory,
            12,
            total: sample + 1,
          );
      // The first and the last one are only partly in the window.
      expect(bars(kSampleStart + 20).sublist(1, 10),
          bars(kSampleStart).sublist(2, 11));
      expect(bars(kSampleStart), everyElement(isNotNull));
    });

    testWidgets('rests when it should not move or cannot be seen',
        (tester) async {
      Future<void> expectMoving(bool moving, String reason) async {
        await tester.pump();
        final before = preview(tester).camera.levelSamples;
        await tester.pump(const Duration(seconds: 1));
        expect(preview(tester).camera.levelSamples,
            moving ? greaterThan(before) : before,
            reason: reason);
      }

      open();
      await show(tester);
      await expectMoving(true, 'to begin with');

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await expectMoving(false, 'reduced motion');
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await expectMoving(true, 'motion again');

      container.read(settingsProvider.notifier).setBatterySaverMode(true);
      await expectMoving(false, 'battery saver');
      container.read(settingsProvider.notifier).setBatterySaverMode(false);
      await expectMoving(true, 'no battery saver');

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      final before = preview(tester).camera.levelSamples;
      await tester.pump(const Duration(seconds: 1));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      expect(preview(tester).camera.levelSamples, before, reason: 'screen off');
      await expectMoving(true, 'screen on');
    });

    testWidgets('starts as loud as the room and muted like it', (tester) async {
      open(rooms: [_room('a', 'Nursery', volume: 35, muted: true)]);
      await show(tester);
      expect(preview(tester).camera.volume, 35);
      expect(preview(tester).camera.isMuted, isTrue);
    });

    testWidgets('puts "Sample sound" right under the preview, readable',
        (tester) async {
      for (final theme in [ToyTheme.night, ToyTheme.day, ToyTheme.nightOled]) {
        for (final (size, scale) in const [
          (Size(390, 844), 1.0),
          (Size(320, 480), 2.0),
          (Size(320, 640), 1.0),
          (Size(360, 640), 1.3),
          (Size(844, 390), 1.0),
          (Size(568, 320), 1.3),
          (Size(1024, 768), 1.0),
        ]) {
          open(rooms: []);
          await show(tester, size: size, textScale: scale, theme: theme);
          final reason = '$size x$scale';
          final line = find.text('Sample sound');
          final channel = tester.getRect(find.byType(ToyChannel));
          final text = tester.getRect(line);
          expect(text.top - channel.bottom, inInclusiveRange(0, 8),
              reason: reason);
          expect(text.center.dx, closeTo(channel.center.dx, 1),
              reason: reason);
          expect(text.width, lessThanOrEqualTo(channel.width + 1),
              reason: reason);
          expect(
            _contrast(tester.widget<Text>(line).style!.color!,
                theme.scaffoldBackgroundColor),
            greaterThanOrEqualTo(4.5),
          );
          expect(tester.takeException(), isNull, reason: reason);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('has its own fader and mute, and no way to the stream',
        (tester) async {
      open();
      await show(tester);
      final before = container.read(audioPlayerProvider).value;
      preview(tester).actions.onVolume(35);
      await tester.pump();
      expect(preview(tester).camera.volume, 35);
      preview(tester).actions.onToggleMute();
      await tester.pump();
      expect(preview(tester).camera.isMuted, isTrue);
      preview(tester).actions.onToggleMute();
      await tester.pump();
      expect(preview(tester).camera.isMuted, isFalse);

      final actions = preview(tester).actions;
      expect(actions.onToggleVideo, isNull);
      expect(actions.onQuality, isNull);
      actions.onDressUp();
      actions.onDetails();
      actions.onRemove();
      actions.onVolume(double.nan);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(preview(tester).camera.volume, 35);
      expect(find.byType(DressUpScreen), findsOneWidget);
      expect(audio.calls, isEmpty);
      expect(container.read(audioPlayerProvider).value, same(before));
    });

    testWidgets('can be played with by hand without reaching the stream',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final size in const [Size(390, 844), Size(320, 480), Size(844, 390)]) {
        open();
        await show(tester, size: size);
        final before = container.read(audioPlayerProvider).value;
        Future<void> touch(String label) async {
          await tester.tap(find.bySemanticsLabel(label));
          await tester.pump(const Duration(milliseconds: 500));
        }

        await touch('Mute Nursery');
        expect(preview(tester).camera.isMuted, isTrue);
        await touch('Unmute Nursery');
        expect(preview(tester).camera.isMuted, isFalse);

        final cap = find.descendant(
          of: find.byType(ToyChannel),
          matching: find.text('80%'),
        );
        final standing = preview(tester).form == ChannelForm.strip;
        await tester.dragFrom(
          tester.getCenter(cap),
          standing ? const Offset(0, 60) : const Offset(-60, 0),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(preview(tester).camera.volume, lessThan(80), reason: '$size');

        expect(tester.takeException(), isNull);
        expect(audio.calls, isEmpty);
        expect(container.read(audioPlayerProvider).value, same(before));
        await tester.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });

    testWidgets('has no key for more, so no way to remove the room',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final size in const [Size(390, 844), Size(320, 480), Size(844, 390)]) {
        open();
        await show(tester, size: size);
        expect(find.bySemanticsLabel('Mute Nursery'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('More options')), findsNothing);
        expect(find.text('Remove'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });

    testWidgets('shows the muffler for three seconds, then plays on',
        (tester) async {
      open();
      await show(tester);
      await pick(tester, 'Mitten when muted');
      expect(preview(tester).camera.isMuted, isTrue);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(preview(tester).camera.isMuted, isTrue);
      // Another one starts the three seconds again.
      await pick(tester, 'Pillow when muted');
      await tester.pump(const Duration(milliseconds: 2900));
      expect(preview(tester).camera.isMuted, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(preview(tester).camera.isMuted, isFalse);
      expect(audio.calls, isEmpty);
    });

    testWidgets('goes back to muted when it was muted before', (tester) async {
      open();
      await show(tester);
      preview(tester).actions.onToggleMute();
      await tester.pump();
      await pick(tester, 'Pillow when muted');
      await tester.pump(const Duration(seconds: 4));
      expect(preview(tester).camera.isMuted, isTrue);
    });

    testWidgets('unmuting ends the muffler early', (tester) async {
      open();
      await show(tester);
      await pick(tester, 'Pillow when muted');
      preview(tester).actions.onToggleMute();
      await tester.pump();
      expect(preview(tester).camera.isMuted, isFalse);
      await tester.pump(const Duration(seconds: 4));
      expect(preview(tester).camera.isMuted, isFalse);
    });

    testWidgets('another part is shown awake', (tester) async {
      open(rooms: [_room('a', 'Nursery', muted: true)]);
      await show(tester);
      expect(preview(tester).camera.isMuted, isTrue);
      await pick(tester, 'Sky plastic');
      expect(preview(tester).camera.isMuted, isFalse);
      await pick(tester, 'Pillow when muted');
      await pick(tester, 'Grid speaker');
      expect(preview(tester).camera.isMuted, isFalse);
    });
  });

  group('plug', () {
    bool plugged(WidgetTester tester) => preview(tester).camera.isLive;
    Finder button(String label) => find.bySemanticsLabel(label);

    /// Taps a spot given in the preview's own coordinates.
    Future<void> tapAt(WidgetTester tester, Offset spot) async {
      final box = tester.renderObject<RenderBox>(find.byType(ToyChannel));
      await tester.tapAt(box.localToGlobal(spot));
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('comes out and goes back in with a tap, only here',
        (tester) async {
      final semantics = tester.ensureSemantics();
      open();
      await show(tester);
      final before = container.read(audioPlayerProvider).value;
      expect(plugged(tester), isTrue);
      expect(find.text('Sample sound'), findsOneWidget);

      await tester.tap(button('Unplug Nursery'));
      await tester.pump(const Duration(seconds: 1));
      expect(ChannelMood.of(preview(tester).camera).state, ChannelState.lost);
      expect(find.text('Sample sound'), findsNothing);
      expect(find.text('Just a preview'), findsOneWidget);
      expect(button('Unplug Nursery'), findsNothing);

      await tester.tap(button('Plug in Nursery'));
      await tester.pump(const Duration(seconds: 1));
      expect(plugged(tester), isTrue);
      expect(find.text('Sample sound'), findsOneWidget);

      expect(tester.takeException(), isNull);
      expect(audio.calls, isEmpty);
      expect(container.read(audioPlayerProvider).value, same(before));
      semantics.dispose();
    });

    testWidgets('can be taken anywhere on the plug or its cable',
        (tester) async {
      for (final size in const [
        Size(390, 844), Size(320, 480), Size(844, 390), Size(1024, 768), //
      ]) {
        open();
        await show(tester, size: size);
        final channel = preview(tester);
        final box = tester.getSize(find.byType(ToyChannel));
        final g = ChannelGeometry.of(channel.form, box, menuKey: false);
        final standing = g.standing;
        for (final spot in [
          g.plug,
          // On the bow, which is outside of the channel.
          standing ? Offset(g.plug.dx + 12, -8) : Offset(-6, g.plug.dy + 10),
          // Where the loose plug hangs.
          standing
              ? Offset(g.plug.dx - 32, 20)
              : Offset(20, g.plug.dy + 26),
        ]) {
          await tapAt(tester, spot);
          expect(plugged(tester), isFalse, reason: '$size out at $spot');
          await tapAt(tester, spot);
          expect(plugged(tester), isTrue, reason: '$size in at $spot');
        }
        // The speaker is no plug.
        await tapAt(tester, g.speaker.center);
        expect(plugged(tester), isTrue, reason: '$size');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('has room for a thumb on every screen', (tester) async {
      final semantics = tester.ensureSemantics();
      for (final size in const [
        Size(320, 480), Size(320, 640), Size(360, 800), Size(390, 844), //
        Size(568, 320), Size(844, 390), Size(1024, 768),
      ]) {
        open();
        await show(tester, size: size);
        final r = tester.getRect(find.byKey(const ValueKey('preview plug')));
        expect(r.shortestSide, greaterThanOrEqualTo(47.9), reason: '$size $r');
        expect(r.left >= 0 && r.right <= size.width, isTrue, reason: '$size');
        await tester.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });

    testWidgets('goes in by itself when a part is picked', (tester) async {
      open();
      await show(tester);
      Future<void> unplug() async {
        await tapAt(tester, ChannelGeometry.of(ChannelForm.strip,
            tester.getSize(find.byType(ToyChannel))).plug);
        expect(plugged(tester), isFalse);
      }

      await unplug();
      await pick(tester, 'Sky plastic');
      expect(plugged(tester), isTrue);
      await unplug();
      await pick(tester, 'Pillow when muted');
      expect(plugged(tester), isTrue);
      expect(preview(tester).camera.isMuted, isTrue);
      await unplug();
      await press(tester, 'Surprise me');
      expect(plugged(tester), isTrue);
    });

    testWidgets('works from the keyboard', (tester) async {
      open();
      await show(tester);
      Focus.of(tester.element(find.byKey(const ValueKey('plug face'))))
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(plugged(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(plugged(tester), isTrue);
    });
  });

  group('closing', () {
    for (final (how, tap) in [
      ('Done', (WidgetTester t) => t.tap(find.text('Done'))),
      ('back', (WidgetTester t) => t.tap(find.byTooltip('Back'))),
    ]) {
      testWidgets('$how while the muffler shows leaves no timer behind',
          (tester) async {
        open();
        await show(tester);
        await pick(tester, 'Mitten when muted');
        await tap(tester);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(DressUpScreen), findsNothing);
        expect(find.text('Monitor'), findsOneWidget);
        expect(dress().muffler, ToyMuffler.mitten);
        // The binding fails the test if a timer is still pending here.
      });
    }
  });

  group('title', () {
    testWidgets('names the room and keeps the name when the room leaves',
        (tester) async {
      open();
      await show(tester);
      expect(find.text('Dress up Nursery'), findsOneWidget);
      audio.show([]);
      await tester.pump();
      expect(find.text('Dress up Nursery'), findsOneWidget);
      await pick(tester, 'Sky plastic');
      expect(dress().plastic, ToyPlastic.sky);
      expect(tester.takeException(), isNull);
    });

    testWidgets('does without a name', (tester) async {
      for (final rooms in [
        <CameraAudioState>[],
        [_room('a', '  ')],
      ]) {
        open(rooms: rooms);
        await show(tester);
        expect(find.text('Dress up'), findsOneWidget);
        await pick(tester, 'Sky plastic');
        expect(dress().plastic, ToyPlastic.sky);
      }
    });
  });

  group('Surprise me', () {
    test('differs in three parts, never repeats, takes a free plastic', () {
      final random = Random(7);
      var current = const ChannelDress();
      ChannelDress? previous;
      final seen = <ChannelDress>{};
      for (var i = 0; i < 200; i++) {
        final taken = {
          for (var n = 0; n < i % 10; n++)
            ToyPlastic.values[random.nextInt(ToyPlastic.values.length)],
        };
        final next = surpriseDress(
          current: current,
          taken: taken,
          previous: previous,
          random: random,
        );
        expect(dressDifference(current, next), greaterThanOrEqualTo(3));
        expect(next, isNot(previous));
        if (taken.length < ToyPlastic.values.length) {
          expect(taken, isNot(contains(next.plastic)), reason: 'draw $i');
        }
        seen.add(next);
        previous = next;
        // Sometimes the person changes something in between.
        current = i.isEven ? next : next.copyWith(speaker: ToySpeaker.dots);
      }
      expect(seen.length, greaterThan(150));
      expect({for (final d in seen) d.plastic}, ToyPlastic.values.toSet());
      expect({for (final d in seen) d.muffler}, ToyMuffler.values.toSet());
    });

    test('does not hand back the previous result after a manual change', () {
      for (var seed = 0; seed < 200; seed++) {
        const current = ChannelDress();
        final previous = surpriseDress(
            current: current, taken: const {}, random: Random(seed));
        final again = surpriseDress(
          current: current,
          taken: const {},
          previous: previous,
          random: Random(seed),
        );
        expect(again, isNot(previous));
        expect(dressDifference(current, again), greaterThanOrEqualTo(3));
      }
    });

    test('copes with every plastic taken and with only its own left', () {
      const current = ChannelDress(plastic: ToyPlastic.leaf);
      for (var seed = 0; seed < 50; seed++) {
        final all = surpriseDress(
          current: current,
          taken: ToyPlastic.values.toSet(),
          random: Random(seed),
        );
        expect(dressDifference(current, all), greaterThanOrEqualTo(3));
        final own = surpriseDress(
          current: current,
          taken: ToyPlastic.values.toSet()..remove(ToyPlastic.leaf),
          random: Random(seed),
        );
        expect(own.plastic, ToyPlastic.leaf);
        expect(dressDifference(current, own), greaterThanOrEqualTo(3));
      }
    });

    testWidgets('dresses the channel and leaves the others their plastic',
        (tester) async {
      open(
        rooms: [_room('a', 'Nursery'), _room('b', 'Kitchen'), _room('c', 'Den')],
        random: Random(3),
      );
      container.read(channelDressProvider.notifier).setDress(
          'c', const ChannelDress(plastic: ToyPlastic.grape));
      await show(tester);
      // 'b' is undressed and wears the default of its place.
      final taken = {ChannelDress.defaultFor(1).plastic, ToyPlastic.grape};
      var last = preview(tester).dress;
      for (var i = 0; i < 40; i++) {
        await press(tester, 'Surprise me');
        expect(preview(tester).dress, dress());
        expect(dressDifference(last, dress()), greaterThanOrEqualTo(3));
        expect(taken, isNot(contains(dress().plastic)));
        last = dress();
      }
      expect(dress('c'), const ChannelDress(plastic: ToyPlastic.grape));
    });
  });

  testWidgets('says why grey is missing', (tester) async {
    open();
    await show(tester);
    expect(
      find.text('Grey isn’t a choice. A grey channel always means the room is '
          'lost.'),
      findsOneWidget,
    );
  });

  testWidgets('fits every size and text scale, preview and keys always there',
      (tester) async {
    const sizes = [
      Size(320, 480), Size(320, 640), Size(360, 640), Size(360, 800), //
      Size(390, 844), Size(430, 932), Size(568, 320), Size(640, 360),
      Size(740, 360), Size(844, 390), Size(932, 430), Size(600, 960),
      Size(768, 1024), Size(1024, 768), Size(1280, 800),
    ];
    for (final size in sizes) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        for (final name in const [
          'Nursery',
          'Grandmother’s upstairs guest bedroom, east side',
        ]) {
          open(rooms: [_room('a', name)]);
          await show(tester, size: size, textScale: scale);
          final reason = '$size x$scale "$name"';
          expect(tester.takeException(), isNull, reason: reason);
          final screen = Offset.zero & size;
          for (final f in [
            find.byType(ToyChannel),
            find.widgetWithText(ToyKey, 'Done'),
            find.widgetWithText(ToyKey, 'Surprise me'),
          ]) {
            final r = tester.getRect(f);
            expect(screen.contains(r.topLeft), isTrue, reason: reason);
            expect(
              r.right <= size.width && r.bottom <= size.height,
              isTrue,
              reason: '$reason $f $r',
            );
          }
          final channel = tester.getRect(find.byType(ToyChannel));
          await pick(tester, 'Mitten when muted');
          expect(dress().muffler, ToyMuffler.mitten, reason: reason);
          expect(tester.getRect(find.byType(ToyChannel)), channel,
              reason: '$reason: the preview stays while the options scroll');
          expect(tester.takeException(), isNull, reason: reason);
          await tester.pumpWidget(const SizedBox());
          container.dispose();
        }
      }
    }
  });

  testWidgets('keeps to the middle on a wide screen', (tester) async {
    open();
    await show(tester, size: const Size(1280, 800));
    final channel = tester.getRect(find.byType(ToyChannel));
    final last = tester.getRect(option('Pink plastic'));
    expect(last.right - channel.left, lessThan(560));
    expect((channel.left + last.right) / 2, closeTo(640, 12));
  });
}
