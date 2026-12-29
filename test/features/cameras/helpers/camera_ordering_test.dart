import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/cameras/helpers/camera_ordering.dart';
import 'package:rtsp_mixer/features/cameras/models/camera_sort.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';

ProtectCamera _cam(String id, [String? name]) =>
    ProtectCamera(id: id, name: name ?? id, state: 'CONNECTED');

final _now = DateTime(2026, 12, 28, 9);

/// A night that started [daysAgo] days ago and lasted eight hours.
Session _night(int daysAgo, List<String> ids) {
  final start = _now.subtract(Duration(days: daysAgo));
  return Session(
    id: 's$daysAgo-${ids.join()}',
    startedAt: start,
    endedAt: start.add(const Duration(hours: 8)),
    events: const [],
    cameras: [for (final id in ids) (id: id, name: id)],
  );
}

void main() {
  final cameras = [_cam('a', 'Nursery'), _cam('b', 'attic'), _cam('c', 'Hall')];

  List<String> order(
    CameraSort sort, {
    List<String> custom = const [],
    List<Session> sessions = const [],
    int days = 7,
    List<ProtectCamera>? of,
  }) =>
      orderCameras(
        of ?? cameras,
        sort: sort,
        customOrder: custom,
        usage: cameraUsage(sessions, now: _now, days: days),
      ).map((c) => c.id).toList();

  group('custom', () {
    test('without a saved order keeps the list as it is', () {
      expect(order(CameraSort.custom), ['a', 'b', 'c']);
    });

    test('follows the saved order, new cameras go last', () {
      expect(order(CameraSort.custom, custom: ['c', 'a']), ['c', 'a', 'b']);
    });

    test('ignores saved cameras that no longer exist', () {
      expect(order(CameraSort.custom, custom: ['gone', 'b']), ['b', 'a', 'c']);
    });
  });

  group('alphabetical', () {
    test('ignores case and puts unnamed cameras last', () {
      final list = [
        const ProtectCamera(id: 'x', state: 'CONNECTED'),
        ...cameras,
      ];
      expect(order(CameraSort.alphabetical, of: list), ['b', 'c', 'a', 'x']);
    });

    test('counts numbers as numbers', () {
      final list = [_cam('10', 'Room 10'), _cam('2', 'Room 2')];
      expect(order(CameraSort.alphabetical, of: list), ['2', '10']);
    });
  });

  group('recently used', () {
    test('latest session first, never used last in list order', () {
      expect(
        order(CameraSort.recentlyUsed, sessions: [
          _night(9, ['b']),
          _night(2, ['c']),
        ]),
        ['c', 'b', 'a'],
      );
    });

    test('a camera in the running session counts as used now', () {
      final running = Session(
        id: 'now',
        startedAt: _now.subtract(const Duration(days: 20)),
        endedAt: null,
        events: const [],
        cameras: const [(id: 'b', name: 'b')],
      );
      expect(
        order(CameraSort.recentlyUsed, sessions: [
          running,
          _night(1, ['c']),
        ]),
        ['b', 'c', 'a'],
      );
    });
  });

  group('most used', () {
    final history = [
      _night(1, ['a']),
      _night(2, ['b']),
      _night(3, ['b']),
      _night(20, ['c']),
      _night(21, ['c']),
      _night(22, ['c']),
    ];

    test('counts only sessions within the window', () {
      expect(order(CameraSort.mostUsed, sessions: history), ['b', 'a', 'c']);
    });

    test('a wider window changes the answer', () {
      expect(order(CameraSort.mostUsed, sessions: history, days: 30),
          ['c', 'b', 'a']);
    });

    test('a tie goes to the one used more recently', () {
      expect(
        order(CameraSort.mostUsed, sessions: [
          _night(1, ['c']),
          _night(4, ['a']),
        ]),
        ['c', 'a', 'b'],
      );
    });

    test('a night that began before the window but ran into it counts', () {
      final start = _now.subtract(const Duration(days: 7, hours: 4));
      final straddling = Session(
        id: 'edge',
        startedAt: start,
        endedAt: start.add(const Duration(hours: 8)),
        events: const [],
        cameras: const [(id: 'c', name: 'c')],
      );
      expect(order(CameraSort.mostUsed, sessions: [straddling]),
          ['c', 'a', 'b']);
    });
  });

  test('moving a camera keeps the place of ones that are not shown', () {
    expect(
      reorderedIds(['a', 'b', 'c'], from: 2, to: 0, saved: ['a', 'offline']),
      ['c', 'a', 'b', 'offline'],
    );
  });

  test('what the order does not mention goes last, as it came', () {
    expect(inOrderOf(['x', 'a', 'y', 'b'], ['b', 'a', 'b'], idOf: (s) => s),
        ['b', 'a', 'x', 'y']);
  });

  test('rearranging a session leaves the other cameras where they are', () {
    expect(rearrangedIds(['a', 'x', 'b', 'c'], ['c', 'a', 'b']),
        ['c', 'x', 'a', 'b']);
    expect(rearrangedIds(['x'], ['b', 'a']), ['x', 'b', 'a']);
    expect(rearrangedIds(const [], ['b', 'a']), ['b', 'a']);
  });
}
