import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/camera_sort.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/cameras/widgets/picker_button.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/session_status.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_monitor.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/toy_picture_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/picture_tile.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_channel.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_display.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_fader.dart';
import 'package:rtsp_mixer/features/toy/widgets/toy_monitor.dart';

/// Records what the desk asks of the player and never touches one.
class _Audio extends AudioPlayerNotifier {
  _Audio(this.start);

  /// Null: still starting.
  final MonitoringState? start;
  final calls = <String>[];
  bool videoFails = false;
  bool keepsRooms = false;

  @override
  Future<MonitoringState> build() =>
      start == null ? Completer<MonitoringState>().future : Future.value(start);

  List<CameraAudioState> get rooms => state.value?.cameras ?? const [];
  void put(List<CameraAudioState> cameras) =>
      state = AsyncData(MonitoringState(cameras: cameras));

  @override
  void setVolume(int cameraIndex, double volume) =>
      calls.add('volume ${rooms[cameraIndex].cameraId} ${volume.round()}');

  @override
  void toggleMute(int cameraIndex) =>
      calls.add('mute ${rooms[cameraIndex].cameraId}');

  @override
  Future<void> setVideoEnabledForCamera(String cameraId, bool enabled) async {
    calls.add('video $cameraId ${enabled ? 'on' : 'off'}');
    if (videoFails) throw StateError('no such track');
  }

  @override
  Future<void> removeCamera(String cameraId) async {
    calls.add('remove $cameraId');
    if (keepsRooms) return;
    put([...rooms.where((c) => c.cameraId != cameraId)]);
  }

  @override
  Future<void> addCameraToSession(String cameraId,
      {bool videoPreview = false}) async {
    calls.add('add $cameraId video=$videoPreview');
    put([...rooms, _room(cameraId)]);
  }

  @override
  Future<void> stopMonitoringAndCleanup() async => calls.add('stop');

  @override
  Future<void> startMonitoring(
      {bool videoPreview = false, bool audible = false}) async {
    calls.add('start');
    put([_room('c0')]);
  }
}

class _Session extends SessionHistoryNotifier {
  _Session(this.running);
  final bool running;

  @override
  Future<SessionHistory> build() async => _history(running);

  void run(bool running) => state = AsyncData(_history(running));

  static SessionHistory _history(bool running) => running
      ? SessionHistory(
          current: Session(
            id: 's',
            startedAt:
                DateTime.now().subtract(const Duration(hours: 6, minutes: 12)),
            endedAt: null,
            events: const [],
            cameras: const [],
          ),
        )
      : const SessionHistory();
}

class _Auth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      AuthState.authenticated(host: 'h', resumeMonitoring: false);
}

class _Cameras extends CameraNotifier {
  @override
  Future<CameraState> build() async => CameraState(
        cameras: [
          for (var i = 0; i < 8; i++)
            ProtectCamera(
              id: 'c$i',
              name: _names[i],
              state: 'CONNECTED',
              rtspsStreamUrls:
                  i == 7 ? const {} : const {'low': 'rtsps://h:7441/x'},
            ),
        ],
        selectedIds: const {'c0'},
      );
}

class _Settings extends SettingsNotifier {
  _Settings(this.start);
  final AppSettings start;

  @override
  AppSettings build() => start;
}

const _names = [
  'Nursery',
  'Big kid room',
  'Guest room',
  'Kitchen',
  'Dog’s corner',
  'Garage',
  'Attic',
  'Shed',
];

CameraAudioState _room(
  String id, {
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  CameraSource source = CameraSource.unifi,
  bool muted = false,
  double silence = 0,
  double level = 0,
  String? error,
  String? url,
  Map<String, String> qualities = const {'high': 'a', 'low': 'b'},
}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: _names[int.parse(id.substring(1))],
      connectionStatus: status,
      source: source,
      isMuted: muted,
      silenceDuration: silence,
      audioLevel: level,
      errorMessage: error,
      activeStreamUrl: url,
      availableQualities: qualities,
      activeQuality: 'low',
    );

List<CameraAudioState> _rooms(int n) => [for (var i = 0; i < n; i++) _room('c$i')];

Future<_Audio> _pump(
  WidgetTester tester,
  List<CameraAudioState>? rooms, {
  Size size = const Size(390, 844),
  AppSettings settings = const AppSettings(),
  bool running = true,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final audio =
      _Audio(rooms == null ? null : MonitoringState(cameras: rooms));
  await tester.pumpWidget(ProviderScope(
    // A new container for every pump, also twice in one test.
    key: UniqueKey(),
    overrides: [
      storageProvider.overrideWithValue(StorageService.inMemory()),
      settingsProvider.overrideWith(() => _Settings(settings)),
      audioPlayerProvider.overrideWith(() => audio),
      sessionHistoryProvider.overrideWith(() => _Session(running)),
      authNotifierProvider.overrideWith(_Auth.new),
      cameraNotifierProvider.overrideWith(_Cameras.new),
    ],
    child: MaterialApp(theme: ToyTheme.night, home: const MonitoringScreen()),
  ));
  await _settle(tester);
  return audio;
}

/// Long enough for a page or sheet to come or go. Not `pumpAndSettle`: a live
/// desk never comes to rest.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Finder _channel(String id) => find.byWidgetPredicate(
    (w) => w is ToyChannel && w.camera.cameraId == id);
Finder _tile(String id) => find.byWidgetPredicate(
    (w) => w is PictureTile && w.camera.cameraId == id);

RoomActions _actions(WidgetTester tester, String id) =>
    tester.widget<ToyChannel>(_channel(id)).actions;

Set<String> _pictures(WidgetTester tester) =>
    tester.widget<ToyMonitor>(find.byType(ToyMonitor)).props.pictures;

Future<void> _show(WidgetTester tester, Iterable<String> ids) async {
  for (final id in ids) {
    _actions(tester, id).onToggleVideo!();
    await _settle(tester);
  }
}

void _background(WidgetTester tester) {
  for (final s in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

/// In the background for so long that the pictures rest.
Future<void> _away(WidgetTester tester) async {
  _background(tester);
  await tester.pump(const Duration(seconds: 30));
}

void _foreground(WidgetTester tester) {
  for (final s in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

void main() {
  group('display', () {
    DeskReading read(List<CameraAudioState> rooms,
            {SessionStatus? status, String? uptime = '6h 12m'}) =>
        DeskReading.of(
          cameras: rooms,
          status: status ?? sessionStatusOf(rooms),
          uptime: uptime,
        );
    void says(DeskReading r, String title, String line, {bool alert = false}) {
      expect((r.title, r.line, r.alert), (title, line, alert));
    }

    const connecting = CameraConnectionStatus.connecting;
    const reconnecting = CameraConnectionStatus.reconnecting;
    const lost = CameraConnectionStatus.error;

    test('everything live', () {
      says(read(_rooms(1)), 'Listening', '6h 12m, room live');
      says(read(_rooms(2)), 'Listening', '6h 12m, all rooms live');
      says(read(_rooms(2), uptime: null), 'Listening', 'All rooms live');
    });

    test('muted rooms are counted', () {
      says(read([_room('c0', muted: true)]), 'Paused', '6h 12m, room muted');
      says(read([_room('c0', muted: true), _room('c1')]), 'Listening',
          '6h 12m, 1 room muted');
      says(
          read([_room('c0', muted: true), _room('c1', muted: true), _room('c2')]),
          'Listening',
          '6h 12m, 2 rooms muted');
      says(read([_room('c0', muted: true), _room('c1', muted: true)]),
          'Paused', '6h 12m, all rooms muted');
    });

    test('a room turned all the way down is not called live', () {
      final down = _room('c0').copyWith(volume: 0);
      says(read([down, _room('c1')]), 'Listening', '6h 12m, 1 room at volume 0');
      says(read([down]), 'Volume is at 0', '6h 12m, room at volume 0');
    });

    test('rooms that are off are named or counted', () {
      says(read([_room('c0'), _room('c1', status: reconnecting)]),
          'Reconnecting…', 'Big kid room is off',
          alert: true);
      says(read([_room('c0', status: connecting), _room('c1')]), 'Connecting…',
          'Nursery is connecting',
          alert: true);
      says(read([_room('c0'), _room('c1', status: lost)]), 'Stream failed',
          'Big kid room is off',
          alert: true);
      says(
          read([_room('c0', status: reconnecting), _room('c1', status: lost)]),
          'Stream failed',
          '2 rooms are off',
          alert: true);
    });

    test('a silent room asks for a look', () {
      says(read([_room('c0', silence: 42), _room('c1')]), 'Check a room',
          'No sound from Nursery',
          alert: true);
      says(read([_room('c0', silence: 42), _room('c1', silence: 42)]),
          'Check 2 rooms', 'No sound from 2 rooms',
          alert: true);
      // A room that is off is the more urgent news.
      says(read([_room('c0', silence: 42), _room('c1', status: reconnecting)]),
          'Reconnecting…', 'Big kid room is off',
          alert: true);
    });

    test('never claims more than the rooms or the status say', () {
      final late = read([_room('c0'), _room('c1', status: reconnecting)],
          status: SessionStatus.playing);
      expect(late.alert, isTrue);
      expect(late.title, 'Reconnecting…');
      final early = read(_rooms(2), status: SessionStatus.error);
      expect(early.alert, isTrue);
      expect(early.line, isNot(contains('live')));
      final none = read(const [], status: SessionStatus.playing);
      expect(none.alert, isTrue);
      expect(none.title, 'Connecting…');
    });
  });

  group('screen', () {
    for (final size in const [
      Size(320, 480),
      Size(390, 844),
      Size(844, 390),
      Size(1280, 800),
    ]) {
      testWidgets('fits 1, 2, 3, 4 and 6 cameras at $size', (tester) async {
        for (final n in [1, 2, 3, 4, 6]) {
          for (final textScale in [1.0, 2.0]) {
            await _pump(tester, _rooms(n), size: size, textScale: textScale);
            expect(tester.takeException(), isNull, reason: '$n cameras');
            expect(find.byType(ErrorWidget), findsNothing);
            expect(find.byType(ToyChannel), findsNWidgets(n));
            // One picture more each time.
            for (var i = 0; i < n; i++) {
              _actions(tester, 'c$i').onToggleVideo!();
              await tester.pump(const Duration(milliseconds: 400));
              expect(tester.takeException(), isNull,
                  reason: '$n cameras, ${i + 1} pictures');
              expect(_pictures(tester), hasLength(i + 1));
              for (var j = 0; j <= i; j++) {
                expect(_tile('c$j'), findsOneWidget,
                    reason: '$n cameras, ${i + 1} pictures');
              }
            }
          }
        }
      });
    }

    testWidgets('survives every state at once', (tester) async {
      await _pump(tester, [
        _room('c0', status: CameraConnectionStatus.connecting),
        _room('c1', status: CameraConnectionStatus.reconnecting, muted: true),
        _room('c2', status: CameraConnectionStatus.error, error: 'gone'),
        _room('c3', silence: double.infinity),
        _room('c4', level: double.nan, source: CameraSource.peer),
      ]);
      _tapShowAllPictures(tester);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
    });

    testWidgets('has no app bar and no banner; Stop and Add work',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Monitoring active'), findsNothing);
      expect(find.text('Listening'), findsOneWidget);
      expect(find.text('6h 12m, all rooms live'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Add a room'));
      await _settle(tester);
      expect(find.text('Add camera to session'), findsOneWidget);
      await tester.tap(find.text('Kitchen'));
      await _settle(tester);
      expect(audio.calls, ['add c3 video=false']);
      expect(_channel('c3'), findsOneWidget);

      await tester.tap(find.text('Stop'));
      expect(audio.calls.last, 'stop');
    });

    testWidgets('a camera without a stream cannot be added, and says why',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await tester.tap(find.bySemanticsLabel('Add a room'));
      await _settle(tester);
      final reason = find.text('RTSP is off for this camera');
      await tester.scrollUntilVisible(reason, 80,
          scrollable: find.descendant(
              of: find.byType(BottomSheet), matching: find.byType(Scrollable)));
      await tester.tap(reason);
      await _settle(tester);
      expect(audio.calls, isEmpty);
    });

    testWidgets('idle motion of all rooms shares its frames', (tester) async {
      // Rooms that appear at different moments must not tick apart.
      final audio = await _pump(tester, _rooms(1));
      for (var i = 2; i <= 6; i++) {
        await tester.pump(const Duration(milliseconds: 37));
        audio.put(_rooms(i));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 3));
      var frames = 0;
      for (var ms = 0; ms < 1000; ms += 10) {
        await tester.binding.delayed(const Duration(milliseconds: 10));
        if (!tester.binding.hasScheduledFrame) continue;
        frames++;
        await tester.pump();
      }
      expect(frames, inInclusiveRange(1, 10));
    });

    testWidgets('shows the chosen rooms before the player knows them, and can '
        'be stopped', (tester) async {
      final audio = await _pump(tester, null);
      final card = tester.widget<ToyChannel>(_channel('c0')).camera;
      expect(card.connectionStatus, CameraConnectionStatus.connecting);
      expect(find.text('Nursery'), findsOneWidget);
      expect(find.text('Nursery is connecting'), findsOneWidget);
      expect(find.textContaining('live'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Stop'));
      expect(audio.calls, ['stop']);
    });

    group('order of the rooms', () {
      List<String> order(WidgetTester tester) => [
            for (final c in tester
                .widget<ToyMonitor>(find.byType(ToyMonitor))
                .props
                .cameras)
              c.cameraId,
          ];
      List<String> saved(WidgetTester tester) => ProviderScope.containerOf(
              tester.element(find.byType(MonitoringScreen)))
          .read(settingsProvider)
          .cameraOrder;

      testWidgets('is the user\'s own, whatever the picker sorts by',
          (tester) async {
        await _pump(tester, _rooms(3),
            settings: const AppSettings(
                cameraOrder: ['c2', 'c0'], cameraSort: CameraSort.alphabetical));
        expect(order(tester), ['c2', 'c0', 'c1']);
        final x = [
          for (final id in order(tester)) tester.getCenter(_channel(id)).dx,
        ];
        expect(x, [...x]..sort());
      });

      testWidgets('changes by holding a channel and dragging it',
          (tester) async {
        final audio = await _pump(tester, _rooms(3),
            settings: const AppSettings(cameraOrder: ['c0', 'c7', 'c1', 'c2']));
        final first = tester.getTopLeft(_channel('c0'));
        final last = tester.getTopLeft(_channel('c2'));
        // On the speaker, away from keys and fader.
        final hold = first + const Offset(57, 90);
        final finger = await tester.startGesture(hold);
        await tester.pump(kLongPressTimeout + kPressTimeout);
        for (var i = 1; i <= 5; i++) {
          await finger.moveTo(hold + (last - first) * (i / 5));
          await tester.pump(const Duration(milliseconds: 60));
        }
        await _settle(tester);
        // The others have made room, and it follows the finger.
        expect(tester.getTopLeft(_channel('c1')).dx, closeTo(first.dx, 0.5));
        expect(saved(tester), ['c0', 'c7', 'c1', 'c2'], reason: 'still held');
        await finger.up();
        await _settle(tester);
        expect(order(tester), ['c1', 'c2', 'c0']);
        // The shed is not on, and stays where it was.
        expect(saved(tester).take(4), ['c1', 'c7', 'c2', 'c0']);
        expect(tester.getTopLeft(_channel('c0')).dx, closeTo(last.dx, 0.5));
        expect(audio.calls, isEmpty, reason: 'no stream is touched');
      });

      testWidgets('a finger resting on key or fader lifts nothing',
          (tester) async {
        final audio = await _pump(tester, _rooms(2));
        for (final spot in [
          tester.getCenter(find.bySemanticsLabel('Mute Nursery')),
          tester.getBottomLeft(_channel('c0')) + const Offset(89, -130),
        ]) {
          final finger = await tester.startGesture(spot);
          await tester.pump(const Duration(seconds: 1));
          await finger.moveBy(const Offset(190, 0));
          await tester.pump();
          await finger.up();
          await _settle(tester);
        }
        expect(order(tester), ['c0', 'c1']);
        expect(saved(tester), isEmpty);
        expect(audio.calls.where((c) => c.startsWith('remove')), isEmpty);
      });

      testWidgets('changes in the sheet as well', (tester) async {
        await _pump(tester, _rooms(3));
        _actions(tester, 'c0').onReorder!();
        await _settle(tester);
        expect(find.text('Order of the rooms'), findsOneWidget);
        final handles = find.byIcon(Icons.drag_indicator);
        final from = tester.getCenter(handles.at(2));
        final to = tester.getCenter(handles.at(0));
        final finger = await tester.startGesture(from);
        for (var i = 1; i <= 10; i++) {
          await finger.moveTo(from + (to - from) * (i / 10) * 1.1);
          await tester.pump(const Duration(milliseconds: 50));
        }
        await finger.up();
        await _settle(tester);
        expect(order(tester), ['c2', 'c0', 'c1']);
      });

      testWidgets('is no question with a single room', (tester) async {
        await _pump(tester, _rooms(1));
        expect(_actions(tester, 'c0').onReorder, isNull);
      });
    });

    testWidgets('a wide header has room to add while pictures are on',
        (tester) async {
      await _pump(tester, _rooms(2), size: const Size(1280, 800));
      await _show(tester, ['c0', 'c1']);
      expect(find.bySemanticsLabel('Hide all pictures'), findsOneWidget);
      expect(find.text('Add a room'), findsOneWidget);
    });

    testWidgets('Plain has a monitor of its own', (tester) async {
      await _pump(tester, _rooms(2),
          settings: const AppSettings(look: AppLook.plain));
      expect(find.byType(ToyMonitor), findsNothing);
      expect(find.byType(PlainMonitor), findsOneWidget);
    });

    testWidgets('without a session both looks show the picker',
        (tester) async {
      await _pump(tester, const [], running: false);
      expect(find.byType(ToyMonitor), findsNothing);
      expect(find.text('Which rooms?'), findsOneWidget);
    });

    testWidgets('a channel survives a change of layout', (tester) async {
      await _pump(tester, _rooms(3), size: const Size(390, 732));
      final before = tester.state(_channel('c0'));
      expect(tester.widget<ToyChannel>(_channel('c0')).form, ChannelForm.strip);
      await _show(tester, ['c0', 'c1', 'c2']);
      expect(tester.widget<ToyChannel>(_channel('c0')).form, ChannelForm.slim);
      expect(tester.state(_channel('c0')), same(before));
    });

    testWidgets('faders of neighbours stay level under a picture',
        (tester) async {
      Rect grip(String id) => tester.getRect(find.descendant(
          of: _channel(id), matching: find.byType(ToyFader)));
      for (final (size, rooms) in const [
        (Size(390, 732), 2),
        (Size(390, 844), 3),
        (Size(1280, 800), 4),
      ]) {
        await _pump(tester, _rooms(rooms), size: size);
        final alone = tester.widget<ToyChannel>(_channel('c1'));
        expect(alone.pictureOn, isFalse);
        await _show(tester, ['c0']);
        for (var i = 0; i < rooms; i++) {
          final channel = tester.widget<ToyChannel>(_channel('c$i'));
          expect(channel.form, ChannelForm.strip, reason: '$size');
          expect(channel.pictureOn, i == 0);
          expect(grip('c$i').top, grip('c0').top, reason: '$size c$i');
          expect(grip('c$i').height, grip('c0').height, reason: '$size c$i');
        }
      }
    });

    testWidgets('the header lies over the cables', (tester) async {
      await _pump(tester, _rooms(2));
      final stack = tester.widget<Stack>(find
          .descendant(
              of: find.byType(ToyMonitor), matching: find.byType(Stack))
          .first);
      expect(stack.children.last.key, const ValueKey('header'));
    });

    testWidgets('neighbours are dressed differently', (tester) async {
      await _pump(tester, _rooms(4));
      final plastics = {
        for (final c in tester.widgetList<ToyChannel>(find.byType(ToyChannel)))
          c.dress.plastic,
      };
      expect(plastics, hasLength(4));
      expect(plastics, contains(ChannelDress.defaultFor(0).plastic));
    });
  });

  group('sound', () {
    testWidgets('volume and mute reach the right camera', (tester) async {
      final audio = await _pump(tester, _rooms(3));
      _actions(tester, 'c1')
        ..onVolume(33)
        ..onVolume(400)
        ..onVolume(double.nan)
        ..onToggleMute();
      expect(audio.calls, ['volume c1 33', 'volume c1 100', 'mute c1']);
    });

    testWidgets('an old action finds its camera at its new place',
        (tester) async {
      final audio = await _pump(tester, _rooms(3));
      final second = _actions(tester, 'c1'), first = _actions(tester, 'c0');
      audio.put([_room('c1'), _room('c2')]);
      second
        ..onVolume(20)
        ..onToggleMute();
      first
        ..onVolume(20)
        ..onToggleMute();
      expect(audio.calls, ['volume c1 20', 'mute c1']);
    });
  });

  group('pictures', () {
    testWidgets('are switched per camera, never all at once', (tester) async {
      final audio = await _pump(tester, _rooms(3));
      await _show(tester, ['c1']);
      expect(audio.calls, ['video c1 on']);
      expect(_tile('c1'), findsOneWidget);
      expect(tester.widget<ToyChannel>(_channel('c1')).pictureOn, isTrue);
      expect(tester.widget<ToyChannel>(_channel('c0')).pictureOn, isFalse);

      await tester.tap(find.text('Show all'));
      await _settle(tester);
      expect(audio.calls, ['video c1 on', 'video c0 on', 'video c2 on']);

      audio.calls.clear();
      expect(find.bySemanticsLabel('Add a room'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Hide all pictures'));
      await _settle(tester);
      expect(audio.calls, ['video c0 off', 'video c1 off', 'video c2 off']);
      expect(find.byType(PictureTile), findsNothing);
      expect(find.bySemanticsLabel('Add a room'), findsOneWidget);
    });

    testWidgets('the cross on a picture hides it', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, ['c0']);
      expect(find.text('Show both'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Hide picture of Nursery'));
      await _settle(tester);
      expect(audio.calls, ['video c0 on', 'video c0 off']);
      expect(find.byType(PictureTile), findsNothing);
    });

    testWidgets('the hole in the wall brings another one', (tester) async {
      final audio = await _pump(tester, _rooms(4));
      await _show(tester, ['c0', 'c1', 'c2']);
      await tester.tap(find.bySemanticsLabel('Show picture of Kitchen'));
      await _settle(tester);
      expect(audio.calls.last, 'video c3 on');
      expect(_pictures(tester), {'c0', 'c1', 'c2', 'c3'});
    });

    testWidgets('a paired phone never gets one', (tester) async {
      final audio = await _pump(tester, [
        _room('c0'),
        _room('c1', source: CameraSource.peer),
        _room('c2'),
      ]);
      expect(_actions(tester, 'c1').onToggleVideo, isNull);
      await _show(tester, ['c0']);
      await tester.tap(find.text('Show both'));
      await _settle(tester);
      expect(audio.calls, ['video c0 on', 'video c2 on']);
      expect(_pictures(tester), {'c0', 'c2'});
    });

    testWidgets('a lone picture has nobody to show next to it',
        (tester) async {
      await _pump(
          tester, [_room('c0'), _room('c1', source: CameraSource.peer)]);
      await _show(tester, ['c0']);
      expect(find.text('Show both'), findsNothing);
    });

    testWidgets('a player that refuses costs nothing but the picture',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      audio.videoFails = true;
      await _show(tester, ['c0']);
      await _away(tester);
      _foreground(tester);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(ToyChannel), findsNWidgets(2));
    });

    testWidgets('tapping one opens it over the whole screen', (tester) async {
      await _pump(tester, _rooms(2));
      await _show(tester, ['c0']);
      await tester.tap(find.bySemanticsLabel('Nursery, full screen'));
      await _settle(tester);
      final screen =
          tester.widget<ToyPictureScreen>(find.byType(ToyPictureScreen));
      expect(screen.cameraId, 'c0');
      expect(tester.takeException(), isNull);
    });
  });

  group('going from one full-screen picture to another', () {
    Finder tag(String id) => find.byKey(ValueKey('tag-$id'));

    Future<_Audio> open(WidgetTester tester, Iterable<String> shown,
        {String room = 'Nursery'}) async {
      final audio = await _pump(tester, _rooms(3), size: const Size(844, 390));
      await _show(tester, shown);
      await tester.tap(find.bySemanticsLabel('$room, full screen'));
      await _settle(tester);
      audio.calls.clear();
      return audio;
    }

    Future<void> goTo(WidgetTester tester, String id) async {
      await tester.tap(tag(id));
      await _settle(tester);
    }

    testWidgets('lends a picture for as long as it is looked at',
        (tester) async {
      final audio = await open(tester, ['c0']);
      await goTo(tester, 'c1');
      expect(audio.calls, ['video c1 on']);
      audio.calls.clear();
      await goTo(tester, 'c2');
      expect(audio.calls, ['video c1 off', 'video c2 on']);
      audio.calls.clear();
      await goTo(tester, 'c0');
      expect(audio.calls, ['video c2 off'], reason: 'the first was on anyway');
      audio.calls.clear();
      await goTo(tester, 'c1');
      audio.calls.clear();
      // At once, so that the monitor does not move under the next touch.
      await tester.tap(find.byTooltip('Back to all rooms'));
      await tester.pump();
      expect(audio.calls, ['video c1 off']);
      await _settle(tester);
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(_pictures(tester), {'c0'});
      expect(tester.takeException(), isNull);
    });

    testWidgets('leaves pictures alone that were on already', (tester) async {
      final audio = await open(tester, ['c0', 'c1']);
      await goTo(tester, 'c1');
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(audio.calls, isEmpty);
      expect(_pictures(tester), {'c0', 'c1'});
    });

    testWidgets('a lent picture rests in the background too', (tester) async {
      final audio = await open(tester, ['c0']);
      await goTo(tester, 'c1');
      audio.calls.clear();
      await _away(tester);
      expect(audio.calls, ['video c0 off', 'video c1 off']);
      audio.calls.clear();
      _foreground(tester);
      expect(audio.calls, ['video c0 on', 'video c1 on']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a room that leaves meanwhile takes its picture along',
        (tester) async {
      final audio = await open(tester, ['c0']);
      await goTo(tester, 'c1');
      audio.calls.clear();
      await audio.removeCamera('c1');
      await _settle(tester);
      expect(find.byType(ToyPictureScreen), findsNothing);
      expect(audio.calls, ['remove c1']);
      expect(_pictures(tester), {'c0'});
    });
  });

  group('background (D-06)', () {
    testWidgets('only the pictures that are on go off, and come back',
        (tester) async {
      final audio = await _pump(tester, _rooms(3));
      await _show(tester, ['c1']);
      audio.calls.clear();
      await _away(tester);
      expect(audio.calls, ['video c1 off']);
      audio.calls.clear();
      _foreground(tester);
      expect(audio.calls, ['video c1 on']);
      expect(_pictures(tester), {'c1'});
    });

    testWidgets('back within 30 seconds the pictures never went off',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, ['c1']);
      audio.calls.clear();
      _background(tester);
      await tester.pump(const Duration(seconds: 29));
      _foreground(tester);
      await tester.pump(const Duration(minutes: 1));
      expect(audio.calls, isEmpty);

      // The next time away has its full 30 seconds again.
      _background(tester);
      await tester.pump(const Duration(seconds: 29));
      expect(audio.calls, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(audio.calls, ['video c1 off']);
    });

    testWidgets('the 30 seconds begin when the app loses the focus',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, ['c1']);
      audio.calls.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 20));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(audio.calls, ['video c1 off']);
      _foreground(tester);
    });

    testWidgets('a camera that connects just after leaving goes dark with the '
        'others', (tester) async {
      final audio = await _pump(tester, [
        _room('c0'),
        _room('c1', status: CameraConnectionStatus.connecting),
      ]);
      await _show(tester, ['c0', 'c1']);
      _background(tester);
      audio.calls.clear();
      audio.put(_rooms(2));
      await tester.pump(const Duration(seconds: 10));
      expect(audio.calls, ['video c1 on']);
      audio.calls.clear();
      await tester.pump(const Duration(seconds: 20));
      expect(audio.calls, ['video c0 off', 'video c1 off']);
      _foreground(tester);
    });

    testWidgets('without pictures nothing is touched', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _away(tester);
      _foreground(tester);
      expect(audio.calls, isEmpty);
    });

    testWidgets('a camera that connects in the background stays dark until '
        'the app is back', (tester) async {
      final audio = await _pump(tester, [
        _room('c0'),
        _room('c1', status: CameraConnectionStatus.connecting),
      ]);
      await _show(tester, ['c1']);
      await _away(tester);
      audio.calls.clear();
      audio.put(_rooms(2));
      await tester.pump();
      expect(audio.calls, ['video c1 off']);
      audio.calls.clear();
      _foreground(tester);
      expect(audio.calls, ['video c1 on']);
    });

    testWidgets('a removed camera is forgotten', (tester) async {
      final audio = await _pump(tester, _rooms(3));
      await _show(tester, ['c0', 'c1']);
      await _removeByMenu(tester, 'c1');
      expect(audio.calls.last, 'remove c1');
      expect(_pictures(tester), {'c0'});

      audio.calls.clear();
      await _away(tester);
      _foreground(tester);
      expect(audio.calls, ['video c0 off', 'video c0 on']);

      // Added again it starts without a picture.
      audio.calls.clear();
      await audio.addCameraToSession('c1');
      await _settle(tester);
      expect(_pictures(tester), {'c0'});
    });

    testWidgets('a camera removed from another screen is forgotten too',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, ['c1']);
      // As the full-screen picture does it: past this screen's callback.
      await audio.removeCamera('c1');
      await audio.addCameraToSession('c1');
      await _settle(tester);
      expect(_pictures(tester), isEmpty);
      expect(_tile('c1'), findsNothing);
      expect(audio.calls, [
        'video c1 on',
        'remove c1',
        'add c1 video=false',
      ]);

      audio.calls.clear();
      await _away(tester);
      _foreground(tester);
      expect(audio.calls, isEmpty);
    });

    testWidgets('pictures return after the streams restart', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, ['c1']);
      audio.calls.clear();
      audio.put(const []);
      await _settle(tester);
      audio.put(_rooms(2));
      await _settle(tester);
      expect(audio.calls, contains('video c1 on'));
      expect(audio.calls, isNot(contains('video c0 on')));
      expect(_pictures(tester), {'c1'});
    });

    testWidgets('the next session starts without pictures', (tester) async {
      final audio = await _pump(tester, _rooms(1));
      final session = ProviderScope.containerOf(
              tester.element(find.byType(MonitoringScreen)))
          .read(sessionHistoryProvider.notifier) as _Session;
      await _show(tester, ['c0']);
      // The last room went from another screen, which ends the session.
      await audio.removeCamera('c0');
      session.run(false);
      await _settle(tester);
      audio.calls.clear();
      await tester.tap(find.byType(StartButton));
      session.run(true);
      await _settle(tester);
      expect(find.byType(ToyMonitor), findsOneWidget);
      expect(audio.calls, ['start']);
      expect(_pictures(tester), isEmpty);
    });
  });

  group('sheets', () {
    testWidgets('details follow the camera and show why it is lost',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      _actions(tester, 'c0').onDetails();
      await _settle(tester);
      expect(find.text('Nursery details'), findsOneWidget);
      expect(find.text('UniFi Protect camera'), findsOneWidget);
      expect(find.text('Device:'), findsOneWidget);

      audio.put([
        _room('c0',
            status: CameraConnectionStatus.error, error: 'No route to host'),
        _room('c1'),
      ]);
      await _settle(tester);
      expect(find.text('No route to host'), findsOneWidget);
      expect(find.text('Camera unreachable'), findsWidgets);
    });

    testWidgets('details never show the token of a paired phone',
        (tester) async {
      const url = 'http://192.168.1.9:8123/roomtone/v1/audio?token=s3cret';
      await _pump(tester, [
        _room('c0',
            source: CameraSource.peer,
            status: CameraConnectionStatus.error,
            url: url,
            error: 'player.open($url) exceeded 15s'),
      ]);
      _actions(tester, 'c0').onDetails();
      await _settle(tester);
      expect(find.text('Paired phone'), findsOneWidget);
      expect(find.textContaining('exceeded 15s'), findsOneWidget);
      expect(find.textContaining('192.168.1.9:8123'), findsWidgets);
      expect(find.textContaining('s3cret'), findsNothing);
    });

    testWidgets('every sheet closes when its camera leaves', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      final opens = <String, void Function(RoomActions)>{
        'Nursery details': (a) => a.onDetails(),
        'Nursery quality': (a) => a.onQuality!(),
        'Remove Nursery?': (a) => a.onRemove(),
      };
      for (final MapEntry(key: title, value: open) in opens.entries) {
        open(_actions(tester, 'c0'));
        await _settle(tester);
        expect(find.text(title), findsOneWidget);
        // Another camera leaving is none of its business.
        audio.put([_room('c0')]);
        await _settle(tester);
        expect(find.text(title), findsOneWidget);
        audio.put([_room('c1')]);
        await _settle(tester);
        expect(find.text(title), findsNothing, reason: title);
        expect(find.byType(ToyMonitor), findsOneWidget);
        audio.put(_rooms(2));
        await _settle(tester);
      }
      expect(audio.calls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a sheet under another page closes without that page',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      _actions(tester, 'c0').onDetails();
      await _settle(tester);
      Navigator.of(tester.element(find.text('Nursery details'))).push(
          MaterialPageRoute<void>(builder: (_) => const Text('On top')));
      await _settle(tester);
      audio.put([_room('c1')]);
      await _settle(tester);
      expect(find.text('On top'), findsOneWidget);
      Navigator.of(tester.element(find.text('On top'))).pop();
      await _settle(tester);
      expect(find.text('Nursery details'), findsNothing);
      expect(find.byType(ToyMonitor), findsOneWidget);
    });

    /// What is chosen in the open sheet.
    String chosen(WidgetTester tester) => tester
        .widget<Text>(find
            .descendant(
              of: find.ancestor(
                of: find.byIcon(Icons.radio_button_checked),
                matching: find.byType(ListTile),
              ),
              matching: find.byType(Text),
            )
            .first)
        .data!;
    Map<String, String> qualities(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(ToyMonitor)))
            .read(settingsProvider)
            .qualities;

    testWidgets('quality is on Auto until one is chosen, and is remembered',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      _actions(tester, 'c1').onQuality!();
      await _settle(tester);
      expect(find.textContaining('keeps playing'), findsOneWidget);
      expect(chosen(tester), 'Auto');
      expect(find.text('Follows the network'), findsOneWidget);
      // It moved up while the sheet was open.
      audio.put([_room('c1'), _room('c2')]);
      await _settle(tester);
      await tester.tap(find.text('High'));
      await _settle(tester);
      expect(find.text('Big kid room quality'), findsNothing);
      expect(qualities(tester), {'c1': 'high'});

      _actions(tester, 'c1').onQuality!();
      await _settle(tester);
      expect(chosen(tester), 'High');
      await tester.tap(find.text('Auto'));
      await _settle(tester);
      expect(qualities(tester), isEmpty);
      // The player hears of it through the settings.
      expect(audio.calls, isEmpty);
    });

    testWidgets('quality says what Auto shows right now', (tester) async {
      await _pump(tester, [_room('c0').copyWith(pictureQuality: 'high')]);
      _actions(tester, 'c0').onQuality!();
      await _settle(tester);
      expect(find.text('Follows the network, now High'), findsOneWidget);
    });

    testWidgets('quality says that battery saver keeps Auto low',
        (tester) async {
      await _pump(tester, _rooms(1),
          settings: const AppSettings(batterySaverMode: true));
      _actions(tester, 'c0').onQuality!();
      await _settle(tester);
      expect(find.text('Low while battery saver is on'), findsOneWidget);
    });

    testWidgets('quality can be chosen for a camera that is not live, not for '
        'one with a single stream', (tester) async {
      await _pump(tester, [
        _room('c0', status: CameraConnectionStatus.reconnecting),
        _room('c1', qualities: const {'low': 'a'}),
      ]);
      expect(_actions(tester, 'c1').onQuality, isNull);
      _actions(tester, 'c0').onQuality!();
      await _settle(tester);
      await tester.tap(find.text('Low'));
      await _settle(tester);
      expect(qualities(tester), {'c0': 'low'});
    });

    testWidgets('a chosen quality the camera no longer has counts as Auto',
        (tester) async {
      await _pump(tester, _rooms(1),
          settings: const AppSettings(qualities: {'c0': 'medium'}));
      _actions(tester, 'c0').onQuality!();
      await _settle(tester);
      expect(chosen(tester), 'Auto');
    });

    testWidgets('removing asks first', (tester) async {
      final audio = await _pump(tester, _rooms(2));
      _actions(tester, 'c0').onRemove();
      await _settle(tester);
      expect(find.textContaining('Stops just this camera.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(audio.calls, isEmpty);

      await _removeByMenu(tester, 'c0');
      expect(audio.calls, ['remove c0']);
      expect(_channel('c0'), findsNothing);
    });

    testWidgets('pulling the plug asks, then the room fades and is removed',
        (tester) async {
      final audio = await _pump(tester, _rooms(3));
      await _pullPlug(tester, 'c1');
      expect(find.textContaining('Stops just this camera.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(audio.calls, isEmpty);
      expect(_opacity(tester, 'c1'), 1);

      await _pullPlug(tester, 'c1');
      await tester.tap(find.text('Remove'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Still on its way out, and no longer to be used.
      expect(audio.calls, isEmpty);
      expect(tester.widget<ToyChannel>(_channel('c1')).unplugged, isTrue);
      expect(_opacity(tester, 'c1'), inExclusiveRange(0, 1));
      expect(_opacity(tester, 'c0'), 1);
      expect(_channel('c1').hitTestable(), findsNothing);
      _actions(tester, 'c1').onRemove();
      await tester.pump();

      final before = tester.getTopLeft(_channel('c2'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(audio.calls, ['remove c1']);
      await tester.pump();
      expect(_channel('c1'), findsNothing);
      // The others close the gap instead of jumping.
      await tester.pump(const Duration(milliseconds: 60));
      final between = tester.getTopLeft(_channel('c2'));
      await _settle(tester);
      final after = tester.getTopLeft(_channel('c2'));
      expect(between.dx, inExclusiveRange(after.dx, before.dx));
      expect(audio.calls, ['remove c1']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the last room can be unplugged as well', (tester) async {
      final audio = await _pump(tester, _rooms(1));
      await _pullPlug(tester, 'c0');
      await tester.tap(find.text('Remove'));
      await _settle(tester);
      expect(audio.calls, ['remove c0']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a room goes with its picture, and its cable comes off at once',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _show(tester, ['c0']);
      bool wired() => tester.widget<ToyChannel>(_channel('c0')).wired;
      expect(wired(), isTrue);
      await _pullPlug(tester, 'c0');
      await tester.tap(find.text('Remove'));
      await tester.pump();
      expect(wired(), isFalse);
      await _settle(tester);
      expect(audio.calls.last, 'remove c0');
      expect(_tile('c0'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a room that could not be removed comes back into view',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      audio.keepsRooms = true;
      await _removeByMenu(tester, 'c0');
      expect(audio.calls, ['remove c0']);
      expect(_opacity(tester, 'c0'), 1);
      expect(tester.widget<ToyChannel>(_channel('c0')).unplugged, isFalse);
    });

    testWidgets('the room is removed even when the screen goes off meanwhile',
        (tester) async {
      final audio = await _pump(tester, _rooms(2));
      await _pullPlug(tester, 'c0');
      await tester.tap(find.text('Remove'));
      await tester.pump();
      _background(tester);
      // No frame is drawn in the background, only time passes.
      await tester.binding.delayed(const Duration(milliseconds: 600));
      expect(audio.calls, ['remove c0']);
      _foreground(tester);
      await _settle(tester);
      expect(_channel('c0'), findsNothing);
    });

    testWidgets('with reduced motion it is gone at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      final audio = await _pump(tester, _rooms(2));
      await _pullPlug(tester, 'c0');
      await tester.tap(find.text('Remove'));
      await tester.pump();
      await tester.pump();
      expect(audio.calls, ['remove c0']);
      await _settle(tester);
    });

    testWidgets('a channel held by its plug is lifted, not removed',
        (tester) async {
      await _pump(tester, _rooms(2));
      final hold = await tester.startGesture(_plugOf(tester, 'c0'));
      await tester.pump(const Duration(milliseconds: 600));
      await hold.up();
      await _settle(tester);
      expect(find.textContaining('Stops just this camera.'), findsNothing);
    });

    testWidgets('dress up opens for the right room', (tester) async {
      await _pump(tester, _rooms(2));
      _actions(tester, 'c1').onDressUp();
      await _settle(tester);
      final screen = tester.widget<DressUpScreen>(find.byType(DressUpScreen));
      expect((screen.cameraId, screen.index), ('c1', 1));
      expect(tester.takeException(), isNull);
    });
  });
}

Offset _plugOf(WidgetTester tester, String id) =>
    tester.getTopLeft(_channel(id)) +
    tester
        .widget<ToyFader>(
            find.descendant(of: _channel(id), matching: find.byType(ToyFader)))
        .geometry
        .plug;

Future<void> _pullPlug(WidgetTester tester, String id) async {
  await tester.tapAt(_plugOf(tester, id));
  await _settle(tester);
}

/// How much of a channel can be seen while it leaves.
double _opacity(WidgetTester tester, String id) => tester
    .widget<Opacity>(
        find.ancestor(of: _channel(id), matching: find.byType(Opacity)).first)
    .opacity;

void _tapShowAllPictures(WidgetTester tester) {
  final props = tester.widget<ToyMonitor>(find.byType(ToyMonitor)).props;
  props.onPictures({for (final c in props.cameras) c.cameraId});
}

Future<void> _removeByMenu(WidgetTester tester, String id) async {
  _actions(tester, id).onRemove();
  await _settle(tester);
  await tester.tap(find.text('Remove'));
  await _settle(tester);
}
