import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/sessions_list_screen.dart';
import 'package:rtsp_mixer/features/sessions/widgets/cassette_painter.dart';
import 'package:rtsp_mixer/features/sessions/widgets/live_uptime.dart';
import 'package:rtsp_mixer/features/sessions/widgets/name_tag.dart';
import 'package:rtsp_mixer/features/sessions/widgets/night_tape.dart';
import 'package:rtsp_mixer/features/sessions/widgets/plain_sessions.dart';
import 'package:rtsp_mixer/features/sessions/widgets/running_session.dart';
import 'package:rtsp_mixer/features/sessions/widgets/session_tap.dart';
import 'package:rtsp_mixer/features/sessions/widgets/session_timeline.dart';
import 'package:rtsp_mixer/features/sessions/widgets/tape_colors.dart';
import 'package:rtsp_mixer/features/sessions/widgets/tape_row.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_palette.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';

import '../../sessions/session_fixtures.dart';

/// Test doubles — stub build() so no disk or players are touched.
class _FakeSessionHistory extends SessionHistoryNotifier {
  _FakeSessionHistory(this.seed);
  final SessionHistory seed;

  @override
  Future<SessionHistory> build() async => seed;
}

class _FakeAudio extends AudioPlayerNotifier {
  _FakeAudio(this.seed);
  final MonitoringState seed;

  @override
  Future<MonitoringState> build() async => seed;
}

class _FakeSettings extends SettingsNotifier {
  _FakeSettings(this.look, this.order);
  final AppLook look;
  final List<String> order;

  @override
  AppSettings build() => AppSettings(look: look, cameraOrder: order);
}

class _FakeDress extends ChannelDressNotifier {
  _FakeDress(this.dresses);
  final Map<String, ChannelDress> dresses;

  @override
  Map<String, ChannelDress> build() => dresses;
}

CameraAudioState _cam(CameraConnectionStatus status, {String id = 'cam1'}) =>
    CameraAudioState(
      cameraId: id,
      cameraName: 'Nursery',
      connectionStatus: status,
      activeQuality: 'low',
      availableQualities: const {'low': 'a'},
    );

Session _liveSession() => Session(
      id: 'sess-1',
      startedAt: DateTime.now().subtract(const Duration(minutes: 3)),
      endedAt: null,
      events: const [],
      cameras: const [(id: 'cam1', name: 'Nursery')],
    );

Session _pastSession() => Session(
      id: 'sess-0',
      startedAt: DateTime.now().subtract(const Duration(hours: 2)),
      endedAt: DateTime.now().subtract(const Duration(hours: 1)),
      events: const [],
      cameras: const [(id: 'cam1', name: 'Nursery')],
    );

Future<GoRouter> _pumpList(
  WidgetTester tester, {
  required List<CameraAudioState> cameras,
  AppLook look = AppLook.plain,
  ThemeData? theme,
  bool withCurrent = true,
  Session? current,
  List<Session> past = const [],
  Map<String, ChannelDress> dresses = const {},
  List<String> order = const [],
}) async {
  final router = GoRouter(
    initialLocation: '/sessions',
    routes: [
      GoRoute(
        path: '/sessions',
        builder: (_, _) => const SessionsListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                Scaffold(body: Text('detail ${state.pathParameters['id']}')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        sessionHistoryProvider.overrideWith(
          () => _FakeSessionHistory(
            SessionHistory(
              current: withCurrent ? current ?? _liveSession() : null,
              past: past,
            ),
          ),
        ),
        audioPlayerProvider
            .overrideWith(() => _FakeAudio(MonitoringState(cameras: cameras))),
        settingsProvider.overrideWith(() => _FakeSettings(look, order)),
        channelDressProvider.overrideWith(() => _FakeDress(dresses)),
      ],
      child: MaterialApp.router(
        theme: theme ??
            (look == AppLook.toy ? ToyTheme.night : AppTheme.dark),
        routerConfig: router,
      ),
    ),
  );
  // Two frames: the AsyncNotifiers resolve between the first and the second.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return router;
}

/// [count] nights back from the 27th, the newest first.
List<Session> _nights(int count) => [
      for (var i = 0; i < count; i++)
        session(
          id: 'n$i',
          start: night.subtract(Duration(days: i)),
          end: at(6, 31).subtract(Duration(days: i)),
          cameras: const [nursery, bigKid],
          events: [
            ...begin(night.subtract(Duration(days: i)), ['a', 'b']),
            if (i.isEven) ...[
              lost('a', at(2, 14).subtract(Duration(days: i))),
              back('a', at(2, 14, 40).subtract(Duration(days: i))),
            ],
          ],
        ),
    ];

/// The night nobody wants: long names and a drop every few minutes.
Session _badNight() => session(
      id: 'bad',
      cameras: const [
        (id: 'a', name: 'The guest room on the second floor, by the window'),
        (id: 'b', name: 'Supercalifragilisticexpialidociousroom'),
        (id: 'c', name: ''),
      ],
      events: [
        ...begin(night, ['a', 'b']),
        for (var i = 1; i < 80; i++) ...[
          lost('a', night.add(Duration(minutes: 5 * i))),
          back('a', night.add(Duration(minutes: 5 * i, seconds: 20))),
        ],
        opened(at(6, 0)),
        live('a', at(6, 1)),
      ],
    );

void main() {
  // The live row's badge is a health claim, not just "a session exists" — an
  // "In progress" chip over a failed mix is exactly the lie a parent would
  // sleep through.
  for (final look in AppLook.values) {
    group('live session badge, ${look.name}', () {
      testWidgets('all-live mix reads "In progress"', (tester) async {
        await _pumpList(tester, look: look, cameras: [_cam(CameraConnectionStatus.playing)]);
        expect(find.text('In progress'), findsOneWidget);
      });

      testWidgets('reconnecting mix reads "Reconnecting…"', (tester) async {
        await _pumpList(
          tester,
          look: look,
          cameras: [_cam(CameraConnectionStatus.reconnecting)],
        );
        expect(find.text('In progress'), findsNothing);
        expect(find.text('Reconnecting…'), findsOneWidget);
      });

      testWidgets('a failed camera reads "Stream failed"', (tester) async {
        await _pumpList(
          tester,
          look: look,
          cameras: [
            _cam(CameraConnectionStatus.playing),
            _cam(CameraConnectionStatus.error, id: 'cam2'),
          ],
        );
        expect(find.text('In progress'), findsNothing);
        expect(find.text('Stream failed'), findsOneWidget);
      });

      testWidgets('a still-connecting camera reads "Connecting…"',
          (tester) async {
        await _pumpList(
          tester,
          look: look,
          cameras: [_cam(CameraConnectionStatus.connecting)],
        );
        expect(find.text('In progress'), findsNothing);
        expect(find.text('Connecting…'), findsOneWidget);
      });

      testWidgets('finalized rows carry no badge at all', (tester) async {
        await _pumpList(
          tester,
          look: look,
          cameras: const [],
          withCurrent: false,
          past: [_pastSession()],
        );
        expect(find.text('In progress'), findsNothing);
        expect(find.text('Connecting…'), findsNothing);
        expect(find.text('Reconnecting…'), findsNothing);
        expect(find.text('Stream failed'), findsNothing);
        // The finalized row itself still renders.
        expect(find.text('1h 00m'), findsOneWidget);
        expect(find.text('Uptime'), findsNothing);
      });
    });
  }

  for (final look in AppLook.values) {
    final toy = look == AppLook.toy;
    final latest = toy ? find.byType(NightTape) : find.byType(PlainNight);
    final rows = toy ? find.byType(TapeRow) : find.byType(PlainSessionRow);

    group('list, ${look.name}', () {
      testWidgets('nothing recorded yet', (tester) async {
        await _pumpList(tester,
            look: look, cameras: const [], withCurrent: false);
        expect(find.text('No sessions yet'),
            findsOneWidget);
        expect(find.byType(SessionTap), findsNothing);
      });

      testWidgets('the running session counts along', (tester) async {
        await _pumpList(
          tester,
          look: look,
          cameras: [_cam(CameraConnectionStatus.playing)],
        );
        expect(find.text('Uptime'), findsOneWidget);
        expect(find.text('3m'), findsOneWidget);
        expect(latest, findsNothing, reason: 'it has not finished');
        expect(find.textContaining('No drops'), findsNothing,
            reason: 'its log is empty');
      });

      testWidgets('the latest night, then the earlier ones', (tester) async {
        tester.view.physicalSize = const Size(390, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _pumpList(
          tester,
          look: look,
          cameras: const [],
          withCurrent: false,
          past: _nights(7),
        );
        expect(find.text('Sessions'), findsOneWidget);
        expect(find.text('7 in December'), findsOneWidget);
        expect(rows, findsNWidgets(6));

        Finder inLatest(Finder f) => find.descendant(of: latest, matching: f);
        for (final words in [
          'Sun 27 Dec',
          '22:48 to 06:31',
          '7h 43m',
          'Nursery',
          'Dropped at 02:14, back in 40s',
          'Big kid room',
          'No drops',
        ]) {
          expect(inLatest(find.text(words)), findsOneWidget, reason: words);
        }
        expect(
          inLatest(find.byType(toy ? TapeTimeline : ChartTimeline)),
          findsNWidgets(2),
        );
      });

      testWidgets('any session opens its details', (tester) async {
        tester.view.physicalSize = const Size(390, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final running = _liveSession();
        for (final (index, id) in ['sess-1', 'n0', 'n1'].indexed) {
          await _pumpList(
            tester,
            look: look,
            cameras: [_cam(CameraConnectionStatus.playing)],
            current: running,
            past: _nights(2),
          );
          await tester.tap(find.byType(SessionTap).at(index));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('detail $id'), findsOneWidget);
        }
      });

      testWidgets('is read out as whole sentences', (tester) async {
        final handle = tester.ensureSemantics();
        await _pumpList(
          tester,
          look: look,
          cameras: const [],
          withCurrent: false,
          past: _nights(1),
        );
        expect(
          tester.getSemantics(latest),
          isSemantics(
            label: 'Sun 27 Dec, 22:48 to 06:31, 7h 43m. '
                'Nursery: Dropped at 02:14, back in 40s. '
                'Big kid room: No drops.',
            isButton: true,
            hasTapAction: true,
          ),
        );
        handle.dispose();
      });

      testWidgets('nothing overflows, whatever the size of screen and text',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final scale in [1.0, 1.3, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          for (final size in const [
            Size(320, 480),
            Size(390, 844),
            Size(560, 260),
            Size(720, 480),
            Size(1280, 800),
          ]) {
            tester.view.physicalSize = size;
            for (final past in [
              const <Session>[],
              [_badNight()],
              [_badNight(), ..._nights(6), _badNight()],
            ]) {
              for (final withCurrent in [true, false]) {
                await _pumpList(
                  tester,
                  look: look,
                  cameras: [_cam(CameraConnectionStatus.reconnecting)],
                  withCurrent: withCurrent,
                  current: Session(
                    id: 'now',
                    startedAt:
                        DateTime.now().subtract(const Duration(hours: 30)),
                    endedAt: null,
                    events: _badNight().events,
                    cameras: _badNight().cameras,
                  ),
                  past: past,
                );
                final where = '$size x$scale, ${past.length} past';
                expect(tester.takeException(), isNull, reason: where);
                // Reach the bottom as well.
                final list = find.byType(Scrollable).last;
                await tester.drag(list, const Offset(0, -3000));
                await tester.pump();
                expect(tester.takeException(), isNull, reason: '$where, end');
              }
            }
          }
        }
      });
    });
  }

  group('names on their own colour', () {
    const dresses = {
      'a': ChannelDress(plastic: ToyPlastic.grape),
      'b': ChannelDress(plastic: ToyPlastic.pink),
    };

    List<NameTag> tagsIn(WidgetTester tester, Finder card) => tester
        .widgetList<NameTag>(
            find.descendant(of: card, matching: find.byType(NameTag)))
        .toList();

    Future<void> pump(WidgetTester tester,
        {List<String> order = const [], List<CameraAudioState>? cameras}) {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return _pumpList(
        tester,
        look: AppLook.toy,
        cameras: cameras ??
            [
              _cam(CameraConnectionStatus.playing, id: 'a'),
              _cam(CameraConnectionStatus.playing, id: 'b'),
            ],
        current: Session(
          id: 'now',
          startedAt: DateTime.now().subtract(const Duration(minutes: 3)),
          endedAt: null,
          events: const [],
          cameras: const [nursery, bigKid],
        ),
        past: _nights(2),
        dresses: dresses,
        order: order,
      );
    }

    testWidgets('every card has all rooms of its session', (tester) async {
      await pump(tester);
      for (final card in [ToyRunningSession, NightTape, TapeRow]) {
        final tags = tagsIn(tester, find.byType(card));
        expect([for (final t in tags) (t.name, t.plastic)], [
          ('Nursery', ToyPlastic.grape),
          ('Big kid room', ToyPlastic.pink),
        ], reason: '$card');
      }
      final cassette = tester.widget<CustomPaint>(find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is CassettePainter));
      expect((cassette.painter! as CassettePainter).colors.band, [
        tapeFill(ToyPlastic.grape, ToyMode.night),
        tapeFill(ToyPlastic.pink, ToyMode.night),
      ]);
    });

    testWidgets('in the order of the monitor', (tester) async {
      await pump(tester, order: ['b', 'a']);
      for (final card in [ToyRunningSession, NightTape, TapeRow]) {
        expect([for (final t in tagsIn(tester, find.byType(card))) t.name],
            ['Big kid room', 'Nursery'],
            reason: '$card');
      }
    });

    testWidgets('the running session reads them out', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      expect(tester.getSemantics(find.byType(ToyRunningSession)).label,
          endsWith('Nursery, Big kid room'));
      handle.dispose();
    });

    testWidgets('the plain look has none', (tester) async {
      await _pumpList(tester, cameras: const [], past: _nights(2));
      expect(find.byType(NameTag), findsNothing);
    });
  });

  testWidgets('the clock of the running session rests on a hidden tab',
      (tester) async {
    for (final shown in [true, false]) {
      await tester.pumpWidget(MaterialApp(
        home: TickerMode(
          enabled: shown,
          child: LiveUptime(startedAt: night, style: null),
        ),
      ));
      await tester.pump();
      await tester.binding.delayed(const Duration(seconds: 2));
      expect(tester.binding.hasScheduledFrame, shown);
    }
  });
}
