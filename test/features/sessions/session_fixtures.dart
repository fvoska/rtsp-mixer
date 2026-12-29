import 'package:rtsp_mixer/features/monitoring/models/health_event.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';

/// 27 December 2026 22:48, the night on the canvas.
final night = DateTime(2026, 12, 27, 22, 48);

const nursery = (id: 'a', name: 'Nursery');
const bigKid = (id: 'b', name: 'Big kid room');

DateTime at(int hour, int minute, [int second = 0]) =>
    DateTime(2026, 12, hour < 12 ? 28 : 27, hour, minute, second);

HealthEvent event(
  HealthEventType type,
  DateTime when, [
  String? camera,
  String? detail,
]) =>
    HealthEvent(
      timestamp: when,
      type: type,
      cameraId: camera,
      cameraName: camera == null ? null : 'Room $camera',
      detail: detail,
    );

HealthEvent opened(DateTime when) =>
    event(HealthEventType.monitoringStarted, when);
HealthEvent live(String camera, DateTime when, [String? detail]) =>
    event(HealthEventType.streamStarted, when, camera, detail);
HealthEvent lost(String camera, DateTime when) =>
    event(HealthEventType.streamError, when, camera);
HealthEvent back(String camera, DateTime when) =>
    event(HealthEventType.reconnectSuccess, when, camera);

/// The start every session records: monitoring on, then each room live a few
/// seconds later.
List<HealthEvent> begin(DateTime start, List<String> cameras) => [
      opened(start),
      for (final (i, c) in cameras.indexed)
        live(c, start.add(Duration(seconds: 3 + i))),
    ];

Session session({
  String id = 's',
  DateTime? start,
  DateTime? end,
  bool running = false,
  List<({String id, String name})> cameras = const [nursery],
  required List<HealthEvent> events,
}) =>
    Session(
      id: id,
      startedAt: start ?? night,
      endedAt: running ? null : end ?? at(6, 31),
      events: events,
      cameras: cameras,
    );
