// What the Android pictures and videos show. The skill android-screenshots
// says how to change this.
//
// [Scene.headline] is stored text: it stays as it is until what it says about
// the app is no longer true. The report refuses a new one without a reason.
//
// ignore_for_file: invalid_use_of_protected_member
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/theme_colors.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/media_volume_provider.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';

import '../../../test/features/onboarding/setup_harness.dart';
import '../poster.dart';
import '../stage.dart';

typedef Act = Future<void> Function(WidgetTester tester, SetupHarness app);

class Scene {
  const Scene(
    this.id, {
    required this.features,
    this.headline,
    this.backdrop = Backdrop.cream,
    this.rooms,
    this.phone = false,
    this.wide = false,
    this.act,
    this.looks = const {AppLook.toy},
  });

  final String id;

  /// The words on the store page. A scene without is for the website only.
  final String? headline;

  /// Ids in docs/features/features.json.
  final List<String> features;
  final Backdrop backdrop;

  /// Who is listening; null when nobody is.
  final List<CameraAudioState>? rooms;

  /// Whether a phone is paired.
  final bool phone;

  /// Whether it says something on a tablet or a foldable that it does not on a
  /// phone.
  final bool wide;

  /// What happens before the picture is taken.
  final Act? act;

  /// The looks it exists in, for the website.
  final Set<AppLook> looks;
}

Act goTo(String place) => (tester, app) async => app.router.go(place);

Act push(Route<void> Function() route) => (tester, app) async {
      tester.state<NavigatorState>(find.byType(Navigator).first).push(route());
    };

/// The monitor with a drawn picture for each of [pictures], and with keys that
/// open and close them. Where there is space, [wide] are open.
Act showPictures(Set<String> pictures, {Set<String>? wide}) =>
    push(() => MaterialPageRoute<void>(builder: (context) {
          var open = MediaQuery.sizeOf(context).width > 500
              ? wide ?? pictures
              : pictures;
          return StatefulBuilder(
            builder: (context, setState) => Consumer(
              builder: (context, ref, _) => withPictures(
                ref.watch(audioPlayerProvider).value?.cameras ?? const [],
                open,
                onPictures: (next) => setState(() => open = next),
              ),
            ),
          );
        }));

/// The date in the pictures. Always the same one, or every run would look
/// different from the one before.
final madeUpToday = DateTime(DateTime.now().year, 10, 14);

final both = AppLook.values.toSet();

/// In the order of the store page. The first two show in the search results.
final scenes = [
  Scene(
    'monitor',
    headline: 'Hear every room at once',
    features: const [
      'listen-together', 'room-volume', 'level-meter', 'last-minute', //
      'look-playful', 'look-plain', 'mufflers', 'dark-mode', 'any-screen',
    ],
    backdrop: Backdrop.cream,
    rooms: eveningRooms,
    wide: true,
    looks: both,
  ),
  Scene(
    'room-lost',
    headline: 'Tells you when a room drops',
    features: const ['honest-status', 'auto-reconnect'],
    backdrop: Backdrop.tomato,
    rooms: troubledRooms,
    wide: true,
    looks: both,
  ),
  Scene(
    'picture',
    headline: 'Have a look without getting up',
    features: const ['picture-preview'],
    backdrop: Backdrop.blue,
    rooms: eveningRooms,
    wide: true,
    act: showPictures({'a'}, wide: {'a', 'b', 'c'}),
  ),
  Scene(
    'spare-phone',
    headline: 'No camera? Use a spare phone',
    features: const ['phone-microphone', 'phone-battery', 'landing'],
    backdrop: Backdrop.mint,
    phone: true,
    act: goTo('/landing'),
    looks: both,
  ),
  Scene(
    'sessions',
    headline: 'See how the night went',
    features: const ['sessions'],
    backdrop: Backdrop.cream,
    wide: true,
    act: goTo('/sessions'),
    looks: both,
  ),
  Scene(
    'dress-up',
    headline: 'Give every room its own look',
    features: const ['dress-up'],
    backdrop: Backdrop.tomato,
    rooms: eveningRooms,
    act: push(() => DressUpScreen.route(cameraId: 'a', index: 0)),
  ),
  Scene(
    'low-volume',
    features: const ['low-volume-warning'],
    rooms: eveningRooms,
    act: (tester, app) async =>
        app.container.read(mediaVolumeProvider.notifier).state = 0.13,
    looks: both,
  ),
  Scene(
    'themes',
    features: const ['themes', 'dark-mode'],
    act: (tester, app) async {
      app.router.go('/settings/appearance');
      await settle(tester);
      app.container
          .read(settingsProvider.notifier)
          .setColors(const ThemeColors(theme: ColorTheme.plum));
    },
    looks: both,
  ),
  Scene(
    'copy-settings',
    features: const ['copy-settings'],
    act: (tester, app) async {
      app.router.go('/copy');
      await settle(tester);
      await tester.tap(find.text('Show QR code'));
    },
  ),
];

/// Under the name of the app, in the banner and at the end of the video.
const tagline = 'Listens all night, so you can sleep';

/// Four rooms, each in its own colours, where there is space for them.
void dressForTablet(SetupHarness app) {
  app.player.show([...eveningRooms, workshop]);
  app.container.read(channelDressProvider.notifier)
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
}
