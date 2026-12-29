import '../../monitoring/models/session.dart';
import '../models/camera_sort.dart';
import '../models/protect_camera.dart';

/// How much each camera was listened to, by camera id. Derived from the
/// session history the app already keeps, so it covers nights from before
/// this feature existed.
class CameraUsage {
  const CameraUsage({this.lastUsed = const {}, this.sessions = const {}});

  /// End of the latest session the camera was in; now, if it still is.
  final Map<String, DateTime> lastUsed;

  /// Sessions within the counting window.
  final Map<String, int> sessions;
}

/// Summarise [history] (running session included). A session counts towards
/// [CameraUsage.sessions] when any part of it falls in the last [days] days.
CameraUsage cameraUsage(
  Iterable<Session> history, {
  required DateTime now,
  required int days,
}) {
  final windowStart = now.subtract(Duration(days: days));
  final lastUsed = <String, DateTime>{};
  final sessions = <String, int>{};
  for (final session in history) {
    final end = session.endedAt ?? now;
    for (final id in session.cameras.map((c) => c.id).toSet()) {
      final known = lastUsed[id];
      if (known == null || end.isAfter(known)) lastUsed[id] = end;
      if (end.isAfter(windowStart)) sessions[id] = (sessions[id] ?? 0) + 1;
    }
  }
  return CameraUsage(lastUsed: lastUsed, sessions: sessions);
}

/// [cameras] in the chosen order. Ties, and cameras the order says nothing
/// about (never used, never dragged), keep their place in the incoming list.
List<ProtectCamera> orderCameras(
  List<ProtectCamera> cameras, {
  required CameraSort sort,
  List<String> customOrder = const [],
  CameraUsage usage = const CameraUsage(),
}) {
  int byRecency(ProtectCamera a, ProtectCamera b) {
    final x = usage.lastUsed[a.id], y = usage.lastUsed[b.id];
    if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
    return y.compareTo(x);
  }

  int rank(ProtectCamera c) {
    final i = customOrder.indexOf(c.id);
    return i < 0 ? customOrder.length : i;
  }

  final int Function(ProtectCamera, ProtectCamera) compare = switch (sort) {
    CameraSort.custom => (a, b) => rank(a).compareTo(rank(b)),
    CameraSort.alphabetical => (a, b) => _compareNames(a.name, b.name),
    CameraSort.recentlyUsed => byRecency,
    CameraSort.mostUsed => (a, b) {
        final byCount =
            (usage.sessions[b.id] ?? 0).compareTo(usage.sessions[a.id] ?? 0);
        return byCount != 0 ? byCount : byRecency(a, b);
      },
  };

  // List.sort is not stable; the original index settles ties.
  final indexed = cameras.indexed.toList()
    ..sort((a, b) {
      final c = compare(a.$2, b.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, camera) in indexed) camera];
}

/// Whether [camera] is left out where rooms are chosen. Only those of the
/// console can be: the others are removed instead.
bool isHiddenCamera(ProtectCamera camera, Set<String> hidden) =>
    camera.isUnifi && hidden.contains(camera.id);

/// [items] in the user's own order ([customOrder], camera ids). Those it does
/// not mention go last and keep their places among themselves.
List<T> inOrderOf<T>(
  List<T> items,
  List<String> customOrder, {
  required String Function(T item) idOf,
}) {
  final rank = <String, int>{};
  for (final id in customOrder) {
    rank.putIfAbsent(id, () => rank.length);
  }
  final indexed = items.indexed.toList()
    ..sort((a, b) {
      final x = rank[idOf(a.$2)] ?? rank.length;
      final y = rank[idOf(b.$2)] ?? rank.length;
      return x != y ? x.compareTo(y) : a.$1.compareTo(b.$1);
    });
  return [for (final (_, item) in indexed) item];
}

List<ProtectCamera> inCustomOrder(
        List<ProtectCamera> cameras, List<String> customOrder) =>
    inOrderOf(cameras, customOrder, idOf: (c) => c.id);

/// The order to save after the camera at [from] in [shown] was dropped at
/// [to]. Ids in [saved] that are not on screen right now (console offline, for
/// one) are kept at the end instead of being forgotten.
List<String> reorderedIds(
  List<String> shown, {
  required int from,
  required int to,
  List<String> saved = const [],
}) {
  final ids = [...shown];
  ids.insert(to, ids.removeAt(from));
  return [...ids, ...saved.where((id) => !shown.contains(id))];
}

/// The order to save after the rooms of a session were rearranged among
/// themselves to [moved]. They share out the places they had in [saved]; the
/// others stay where they are.
List<String> rearrangedIds(List<String> saved, List<String> moved) {
  final next = moved.iterator, among = moved.toSet();
  return [
    for (final id in saved)
      if (!among.contains(id)) id else if (next.moveNext()) next.current,
    ...moved.where((id) => !saved.contains(id)),
  ];
}

final _chunks = RegExp(r'\d+|\D+');

/// Case-insensitive, with digits compared as numbers ("Room 2" before
/// "Room 10"). Unnamed cameras go last.
int _compareNames(String? a, String? b) {
  if (a == null || b == null) return a == b ? 0 : (a == null ? 1 : -1);
  final x = _chunks.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = _chunks.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final m = BigInt.tryParse(x[i]), n = BigInt.tryParse(y[i]);
    final c = m != null && n != null ? m.compareTo(n) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}
