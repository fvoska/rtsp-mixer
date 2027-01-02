import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/status_colors.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_status.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_channel.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_desk_header.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_fader.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_label.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_monitor.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_picture_keys.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_picture_look.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_picture_tile.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_room_tags.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/screens/toy_picture_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_monitor.dart';

/// Records what the desk asks of the player and never touches one.
class _Audio extends AudioPlayerNotifier {
  _Audio(this.start);
  final List<CameraAudioState> start;
  final calls = <String>[];

  @override
  Future<MonitoringState> build() async => MonitoringState(cameras: start);

  List<CameraAudioState> get rooms => state.value!.cameras;
  void put(List<CameraAudioState> cameras) =>
      state = AsyncData(MonitoringState(cameras: cameras));

  @override
  void setVolume(int cameraIndex, double volume) {
    calls.add('volume ${rooms[cameraIndex].cameraId} ${volume.round()}');
    state = AsyncData(state.value!.copyWithCamera(
        cameraIndex, rooms[cameraIndex].copyWith(volume: volume)));
  }

  @override
  void toggleMute(int cameraIndex) {
    final room = rooms[cameraIndex];
    calls.add('mute ${room.cameraId}');
    state = AsyncData(state.value!
        .copyWithCamera(cameraIndex, room.copyWith(isMuted: !room.isMuted)));
  }

  @override
  Future<void> setVideoEnabledForCamera(String cameraId, bool enabled) async =>
      calls.add('video $cameraId ${enabled ? 'on' : 'off'}');

  @override
  Future<void> removeCamera(String cameraId) async {
    calls.add('remove $cameraId');
    put([...rooms.where((c) => c.cameraId != cameraId)]);
  }

  @override
  Future<void> startMonitoring(
      {bool videoPreview = false, bool audible = false}) async =>
      calls.add('start');

  @override
  Future<void> stopMonitoring() async => calls.add('stop');

  @override
  Future<void> stopMonitoringAndCleanup() async => calls.add('stop');
}

class _Session extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async => SessionHistory(
        current: Session(
          id: 's',
          startedAt:
              DateTime.now().subtract(const Duration(hours: 6, minutes: 12)),
          endedAt: null,
          events: const [],
          cameras: const [],
        ),
      );
}

class _Auth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      AuthState.authenticated(host: 'h', resumeMonitoring: false);
}

class _Settings extends SettingsNotifier {
  _Settings(this._saver);
  final bool _saver;

  @override
  AppSettings build() =>
      AppSettings(look: AppLook.plain, batterySaverMode: _saver);

  void wear(AppLook look) => state = state.copyWith(look: look);
}

const _names = [
  'Nursery',
  'Big kid room',
  'Guest room',
  'Kitchen',
  'Dog’s corner',
  'Garage',
];

CameraAudioState _room(
  int i, {
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  CameraSource source = CameraSource.unifi,
  bool muted = false,
  double silence = 0,
  double level = 0,
  String? error,
  String? name,
  BatteryStatus? battery,
}) =>
    CameraAudioState(
      cameraId: 'c$i',
      cameraName: name ?? _names[i],
      connectionStatus: status,
      source: source,
      isMuted: muted,
      volume: 60,
      silenceDuration: silence,
      audioLevel: level,
      errorMessage: error,
      hostBattery: battery,
      availableQualities: const {'high': 'a', 'low': 'b'},
      activeQuality: 'low',
    );

List<CameraAudioState> _rooms(int n) => [for (var i = 0; i < n; i++) _room(i)];

const _pic = ColoredBox(key: ValueKey('pic'), color: Colors.blueGrey);

Future<_Audio> _pump(
  WidgetTester tester,
  List<CameraAudioState> rooms, {
  Size size = const Size(390, 732),
  ThemeData? theme,
  double textScale = 1,
  bool saver = false,
  Widget home = const MonitoringScreen(),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final audio = _Audio(rooms);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      storageProvider.overrideWithValue(StorageService.inMemory()),
      settingsProvider.overrideWith(() => _Settings(saver)),
      audioPlayerProvider.overrideWith(() => audio),
      sessionHistoryProvider.overrideWith(_Session.new),
      authNotifierProvider.overrideWith(_Auth.new),
    ],
    child: MaterialApp(theme: theme ?? AppTheme.dark, home: home),
  ));
  await _settle(tester);
  return audio;
}

/// The monitor with pictures that show something, which the fake player of
/// the whole screen has not.
Future<void> _pumpMonitor(
  WidgetTester tester,
  List<CameraAudioState> rooms,
  Set<String> pictures, {
  Size size = const Size(390, 732),
}) =>
    _pump(
      tester,
      rooms,
      size: size,
      home: Scaffold(
        body: PlainMonitor(
          props: LiveDeskProps(
            cameras: rooms,
            status: sessionStatusOf(rooms),
            pictures: pictures,
            onPictures: (_) {},
            onAddRoom: () {},
            onStop: () {},
            onRemoveRoom: (_) {},
            onReorder: (_) {},
            picture: (_) => _pic,
          ),
        ),
      ),
    ).then((_) {});

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Finder _channel(int i) => find.byWidgetPredicate(
    (w) => w is PlainChannel && w.camera.cameraId == 'c$i');
Finder _tile(int i) => find.byWidgetPredicate(
    (w) => w is PlainPictureTile && w.camera.cameraId == 'c$i');
Finder _in(Finder where, Finder what) =>
    find.descendant(of: where, matching: what);

RoomActions _actions(WidgetTester tester, int i) =>
    tester.widget<PlainChannel>(_channel(i)).actions;

Future<void> _show(WidgetTester tester, Iterable<int> rooms) async {
  for (final i in rooms) {
    _actions(tester, i).onToggleVideo!();
    await _settle(tester);
  }
}

Color? _titleColour(WidgetTester tester, String title) =>
    tester
        .widget<Text>(_in(find.byType(PlainDeskHeader), find.text(title)))
        .style
        ?.color;

PlainTone _tone(WidgetTester tester, String text) =>
    tester.widget<PlainLabel>(find.widgetWithText(PlainLabel, text)).tone;

void main() {
  group('fits', () {
    for (final size in const [
      Size(320, 360),
      Size(320, 480),
      Size(390, 732),
      Size(764, 390),
      Size(1280, 800),
    ]) {
      testWidgets('1, 2, 3, 4 and 6 rooms at $size', (tester) async {
        for (final theme in [
          AppTheme.light,
          AppTheme.dark,
          AppTheme.darkOled,
        ]) {
          for (final n in [1, 2, 3, 4, 6]) {
            final scale = theme == AppTheme.dark ? 2.0 : 1.0;
            await _pump(tester, _rooms(n),
                size: size, theme: theme, textScale: scale);
            for (var i = 0; i <= n; i++) {
              final why = '$n rooms, $i pictures, x$scale';
              expect(tester.takeException(), isNull, reason: why);
              expect(find.byType(PlainChannel), findsNWidgets(n), reason: why);
              for (var j = 0; j < i; j++) {
                expect(_tile(j), findsOneWidget, reason: why);
              }
              if (i == n) break;
              _actions(tester, i).onToggleVideo!();
              await tester.pump(const Duration(milliseconds: 400));
            }
          }
        }
      });
    }

    testWidgets('survives every state and odd data at once', (tester) async {
      final rooms = [
        _room(0, status: CameraConnectionStatus.connecting),
        _room(1, status: CameraConnectionStatus.reconnecting, muted: true),
        _room(2, status: CameraConnectionStatus.error, name: ''),
        _room(3, silence: double.infinity),
        _room(4, level: double.nan, name: 'Broken \uD83D name ' * 9),
      ];
      for (final size in const [Size(390, 732), Size(320, 360), Size(1280, 800)]) {
        await _pumpMonitor(tester, rooms, {'c0', 'c1', 'c2', 'c3', 'c4'},
            size: size);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  });

  group('header', () {
    testWidgets('all is well: no colour, Add and Stop', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('6h 12m, all rooms live'), findsOneWidget);
      expect(_titleColour(tester, 'Listening'),
          AppTheme.dark.colorScheme.onSurface);
      expect(find.bySemanticsLabel('Hide all pictures'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Stop'));
      expect(audio.calls, ['stop']);
    });

    testWidgets('amber while a room comes back, red when it is gone or silent',
        (tester) async {
      for (final (room, title, line, colour) in [
        (
          _room(1, status: CameraConnectionStatus.reconnecting),
          'Reconnecting…',
          'Big kid room is off',
          StatusColors.dark.reconnecting
        ),
        (
          _room(1, status: CameraConnectionStatus.error),
          'Stream failed',
          'Big kid room is off',
          StatusColors.dark.offline
        ),
        (
          _room(1, silence: 42),
          'Check a room',
          'No sound from Big kid room',
          StatusColors.dark.offline
        ),
      ]) {
        await _pump(tester, [_room(0), room]);
        expect(_titleColour(tester, title), colour, reason: title);
        expect(find.text(line), findsOneWidget);
      }
    });

    testWidgets('the add key turns into "Hide all pictures"', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, [0, 1]);
      expect(find.bySemanticsLabel('Add a room'), findsNothing);
      audio.calls.clear();
      await tester.tap(find.bySemanticsLabel('Hide all pictures'));
      await _settle(tester);
      expect(audio.calls, ['video c0 off', 'video c1 off']);
      expect(find.byType(PlainPictureTile), findsNothing);
      expect(find.bySemanticsLabel('Add a room'), findsOneWidget);
    });

    testWidgets('has room for both on a wide screen', (tester) async {
      await _pump(tester, _rooms(2), size: const Size(1280, 800));
      await _show(tester, [0, 1]);
      expect(find.bySemanticsLabel('Hide all pictures'), findsOneWidget);
      expect(find.text('Add a room'), findsOneWidget);
    });
  });

  group('rooms', () {
    testWidgets('controls reach the right camera', (tester) async {
      final audio = await _pump(tester, _rooms(3));
      _actions(tester, 1)
        ..onVolume(33)
        ..onVolume(double.nan)
        ..onToggleMute();
      expect(audio.calls, ['volume c1 33', 'mute c1']);
    });

    testWidgets('details show why, how the phone is, and the stream',
        (tester) async {
      await _pump(tester, [
        _room(0,
            status: CameraConnectionStatus.error, error: 'No route to host'),
        _room(1,
            source: CameraSource.peer,
            battery: const BatteryStatus(percent: 73, plugged: true)),
      ]);
      _actions(tester, 0).onDetails();
      await _settle(tester);
      expect(find.text('No route to host'), findsOneWidget);
      expect(find.text('UniFi Protect camera'), findsOneWidget);
      Navigator.of(tester.element(find.text('No route to host'))).pop();
      await _settle(tester);
      _actions(tester, 1).onDetails();
      await _settle(tester);
      expect(find.text('Paired phone'), findsOneWidget);
      expect(find.textContaining('73%'), findsOneWidget);
      expect(find.text('Meter:'), findsOneWidget);
    });

    testWidgets('a phone that runs low says so, one that charges does not',
        (tester) async {
      Finder low() => find.textContaining('not charging. Plug it in.');
      for (final (battery, warns) in const [
        (BatteryStatus(percent: 18, plugged: false), true),
        (BatteryStatus(percent: 7, plugged: true), false),
      ]) {
        await _pump(tester,
            [_room(0, source: CameraSource.peer, battery: battery), _room(1)]);
        expect(low(), warns ? findsOneWidget : findsNothing);
      }
    });

    testWidgets('nothing moves by itself, whatever the state', (tester) async {
      await _pumpMonitor(tester, [
        _room(0, level: 0.9),
        _room(1, status: CameraConnectionStatus.reconnecting),
        _room(2, status: CameraConnectionStatus.error),
        _room(3, muted: true),
      ], {'c0', 'c1', 'c2', 'c3'});
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });
  });

  group('pictures', () {
    testWidgets('faders of neighbours stay level beside a picture',
        (tester) async {
      for (final size in const [Size(390, 844), Size(1280, 800)]) {
        await _pump(tester, _rooms(2), size: size);
        await _show(tester, [0]);
        final faders = [
          for (final f in find.byType(PlainFader).evaluate())
            tester.getRect(find.byWidget(f.widget)),
        ];
        expect(faders, hasLength(2));
        expect(faders[0].top, faders[1].top, reason: '$size');
        expect(faders[0].height, faders[1].height, reason: '$size');
      }
    });

    testWidgets('one picture can bring the others, or go', (tester) async {
      final audio = await _pump(tester, _rooms(3));
      await _show(tester, [1]);
      await tester.tap(find.bySemanticsLabel('Show all'));
      await _settle(tester);
      expect(audio.calls, ['video c1 on', 'video c0 on', 'video c2 on']);

      final two = await _pump(tester, _rooms(2));
      await _show(tester, [0]);
      expect(find.text('Show both'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Hide picture of Nursery'));
      await _settle(tester);
      expect(two.calls, ['video c0 on', 'video c0 off']);
    });

    testWidgets('the hole in the wall offers a picture, or only has sound',
        (tester) async {
      final audio = await _pump(tester, _rooms(4));
      await _show(tester, [0, 1, 2]);
      await tester.tap(find.bySemanticsLabel('Show picture of Kitchen'));
      await _settle(tester);
      expect(audio.calls.last, 'video c3 on');

      await _pump(tester,
          [for (var i = 0; i < 3; i++) _room(i), _room(3, source: CameraSource.peer)]);
      expect(_actions(tester, 3).onToggleVideo, isNull);
      await _show(tester, [0, 1, 2]);
      expect(_in(_tile(3), find.text('Sound only')), findsOneWidget);
    });

    testWidgets('lie edge to edge above their rooms', (tester) async {
      await _pumpMonitor(tester, _rooms(2), {'c0', 'c1'});
      expect(tester.getRect(_tile(0)), const Rect.fromLTWH(0, 60, 390, 219));
      expect(tester.getRect(_channel(0)).top, 279);
      expect(tester.getRect(_tile(1)).top, tester.getRect(_channel(0)).bottom);
      expect(tester.getRect(_channel(1)).bottom, 732);
    });

    testWidgets('the label turns teal while the room is loud', (tester) async {
      await _pumpMonitor(tester, [
        _room(0, level: 0.95),
        _room(1),
        _room(2, level: 0.95, muted: true),
      ], {'c0', 'c1', 'c2'});
      expect(_tone(tester, 'Nursery'), PlainTone.loud);
      expect(PlainTone.loud.fill, StatusColors.dark.live);
      expect(_tone(tester, 'Big kid room'), PlainTone.ordinary);
      expect(_tone(tester, 'Guest room'), PlainTone.ordinary);
      expect(_tone(tester, 'Muted'), PlainTone.muted);
    });

    testWidgets('a lost camera never leaves its last frame', (tester) async {
      await _pumpMonitor(tester, [
        _room(0, status: CameraConnectionStatus.reconnecting),
        _room(1, status: CameraConnectionStatus.error),
        _room(2, status: CameraConnectionStatus.connecting),
        _room(3, silence: 42),
      ], {'c0', 'c1', 'c2', 'c3'});
      final pic = find.byKey(const ValueKey('pic'));
      for (final (i, words) in [
        (0, 'Reconnecting…'),
        (1, 'Camera unreachable'),
        (2, 'Connecting…'),
      ]) {
        expect(_in(_tile(i), pic), findsNothing);
        expect(_in(_tile(i), find.text(words)), findsOneWidget);
      }
      expect(_tone(tester, 'Reconnecting…'), PlainTone.waiting);
      expect(_tone(tester, 'Camera unreachable'), PlainTone.grave);
      // Without sound the picture is the one way left to look after a room.
      expect(_in(_tile(3), pic), findsOneWidget);
      expect(_tone(tester, 'No sound for 42s'), PlainTone.grave);
    });

    testWidgets('go off in the background and come back (D-06)',
        (tester) async {
      final audio = await _pump(tester, _rooms(3));
      await _show(tester, [1]);
      audio.calls.clear();
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      expect(audio.calls, isEmpty);
      await tester.pump(const Duration(seconds: 30));
      expect(audio.calls, ['video c1 off']);
      audio.calls.clear();
      for (final s in const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      expect(audio.calls, ['video c1 on']);
    });
  });

  group('full screen', () {
    Future<_Audio> open(WidgetTester tester, List<CameraAudioState> rooms,
        {Size size = const Size(844, 390), ThemeData? theme}) async {
      final audio = await _pump(
        tester,
        rooms,
        size: size,
        theme: theme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(ToyPictureScreen.route(
              cameraId: 'c0',
              picture: (_) => _pic,
              onGoTo: (_) {},
              look: const PlainPictureLook(),
            )),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _settle(tester);
      return audio;
    }

    testWidgets('opens from a picture, in plain', (tester) async {
      await _pump(tester, _rooms(2));
      await _show(tester, [0]);
      await tester.tap(find.bySemanticsLabel('Nursery, full screen'));
      await _settle(tester);
      final screen =
          tester.widget<ToyPictureScreen>(find.byType(ToyPictureScreen));
      expect(screen.cameraId, 'c0');
      expect(screen.look, isA<PlainPictureLook>());
      expect(find.byType(ToyChannel), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    for (final (size, form) in const [
      (Size(844, 390), ChannelForm.strip),
      (Size(390, 844), ChannelForm.slim),
    ]) {
      testWidgets('$size: a plain channel, keys and tags', (tester) async {
        final audio = await open(
            tester,
            [
              _room(0),
              _room(1, level: 0.95),
              _room(2, status: CameraConnectionStatus.error),
            ],
            size: size);
        expect(tester.takeException(), isNull);
        final channel = tester.widget<PlainChannel>(find.byType(PlainChannel));
        expect(channel.form, form);
        expect(find.byType(PlainRoomTag), findsNWidgets(2));
        expect(find.bySemanticsLabel('Big kid room: loud'), findsOneWidget);
        expect(find.bySemanticsLabel('Guest room: gone'), findsOneWidget);

        channel.actions.onVolume(20);
        expect(audio.calls, ['volume c0 20']);

        await tester.tap(find.bySemanticsLabel('Zoom in'));
        await _settle(tester);
        expect(find.bySemanticsLabel('Show all'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Back to all rooms'));
        await _settle(tester);
        expect(find.byType(ToyPictureScreen), findsNothing);
      });
    }

    testWidgets('the other rooms stay, and a tap goes there', (tester) async {
      await open(tester, [
        ..._rooms(2),
        _room(2, source: CameraSource.peer),
      ]);
      await tester.pump(const Duration(seconds: 4));
      await _settle(tester);
      for (final tag in tester
          .elementList(find.byType(PlainRoomTag))
          .map((e) => find.byElementPredicate((x) => x == e))) {
        for (final fade in [
          find.ancestor(of: tag, matching: find.byType(FadeTransition)),
          find.descendant(of: tag, matching: find.byType(FadeTransition)),
        ]) {
          for (final f in tester.widgetList<FadeTransition>(fade)) {
            expect(f.opacity.value, 1);
          }
        }
        expect(tester.getSize(tag).height, greaterThanOrEqualTo(44));
      }
      // A paired phone has no picture to go to.
      await tester.tapAt(
          tester.getCenter(find.bySemanticsLabel('Guest room: quiet')));
      await _settle(tester);
      PlainChannel channel() => tester.widget(find.byType(PlainChannel));
      expect(channel().camera.cameraId, 'c0');
      await tester.tap(find.bySemanticsLabel('Big kid room: quiet'));
      await _settle(tester);
      expect(channel().camera.cameraId, 'c1');
      expect(find.bySemanticsLabel('Nursery: quiet'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('is dark by day too, and keeps the black of OLED',
        (tester) async {
      for (final (theme, ground) in [
        (AppTheme.light, AppTheme.dark.scaffoldBackgroundColor),
        (AppTheme.darkOled, AppTheme.darkOled.scaffoldBackgroundColor),
      ]) {
        await open(tester, _rooms(1), theme: theme);
        final context = tester.element(find.byType(PlainChannel));
        expect(Theme.of(context).brightness, Brightness.dark);
        expect(
            tester
                .widget<Scaffold>(find.descendant(
                    of: find.byType(ToyPictureScreen),
                    matching: find.byType(Scaffold)))
                .backgroundColor,
            ground);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a lost camera shows words instead of a picture',
        (tester) async {
      await open(
          tester, [_room(0, status: CameraConnectionStatus.error), _room(1)]);
      expect(find.byKey(const ValueKey('pic')), findsNothing);
      expect(_tone(tester, 'Camera unreachable'), PlainTone.grave);
      expect(find.byType(PlainZoomKeys), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('switching looks touches no stream and loses nothing',
      (tester) async {
    final audio = await _pump(tester, _rooms(3));
    final settings = ProviderScope.containerOf(
            tester.element(find.byType(MonitoringScreen)))
        .read(settingsProvider.notifier) as _Settings;
    await _show(tester, [0, 2]);
    _actions(tester, 1)
      ..onVolume(25)
      ..onToggleMute();
    await _settle(tester);
    // With a menu open, which belongs to the look.
    await tester
        .tap(find.bySemanticsLabel('More options for Nursery').hitTestable());
    await _settle(tester);
    expect(find.text('Quality'), findsOneWidget);
    audio.calls.clear();
    final before = audio.rooms;

    for (final look in [AppLook.toy, AppLook.plain, AppLook.toy]) {
      settings.wear(look);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Quality'), findsNothing);
      final toy = look == AppLook.toy;
      expect(find.byType(ToyMonitor), toy ? findsOneWidget : findsNothing);
      expect(find.byType(PlainMonitor), toy ? findsNothing : findsOneWidget);
      final props = toy
          ? tester.widget<ToyMonitor>(find.byType(ToyMonitor)).props
          : tester.widget<PlainMonitor>(find.byType(PlainMonitor)).props;
      expect(props.pictures, {'c0', 'c2'});
      expect(props.cameras, orderedEquals(before));
      expect((props.cameras[1].volume, props.cameras[1].isMuted), (25, true));
    }
    expect(audio.calls, isEmpty);
  });

  testWidgets('a room is moved by holding and dragging it', (tester) async {
    final audio = await _pump(tester, _rooms(2));
    List<String> order() => [
          for (final c in tester
              .widget<PlainMonitor>(find.byType(PlainMonitor))
              .props
              .cameras)
            c.cameraId,
        ];
    expect(order(), ['c0', 'c1']);
    // On the name, away from keys and fader.
    final from = tester.getCenter(find.text('Nursery'));
    final finger = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 1; i <= 5; i++) {
      await finger.moveBy(const Offset(39, 0));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await finger.up();
    await _settle(tester);
    expect(order(), ['c1', 'c0']);
    expect(audio.calls, isEmpty);
  });

  testWidgets('a removed room fades away, and the others close the gap',
      (tester) async {
    final audio = await _pump(tester, _rooms(3));
    _actions(tester, 0).onRemove();
    await _settle(tester);
    await tester.tap(find.text('Remove'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(audio.calls, isEmpty);
    final fading = tester.widget<Opacity>(
        find.ancestor(of: _channel(0), matching: find.byType(Opacity)).first);
    expect(fading.opacity, inExclusiveRange(0, 1));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull);
    }
    expect(audio.calls, ['remove c0']);
    expect(_channel(0), findsNothing);
    expect(tester.getTopLeft(_channel(1)).dx, 0);
  });
}
