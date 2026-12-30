import 'package:flutter/foundation.dart';

import '../../cameras/helpers/camera_ordering.dart' show inOrderOf;
import '../../monitoring/models/health_event.dart';
import '../../monitoring/models/session.dart';

/// What a room was doing during one part of a session.
enum StretchKind {
  /// Not in the session, or not connected yet.
  off,

  live,

  /// Lost, and being looked for.
  dropped,

  /// The app was closed, so nothing was written down.
  unknown,
}

@immutable
class Stretch {
  final DateTime from;
  final DateTime to;
  final StretchKind kind;

  const Stretch(this.from, this.to, this.kind);
}

enum DropEnding { back, removed, open }

/// One time a room (or, in [SessionSummary.outages], any room) was lost.
@immutable
class Drop {
  final DateTime at;
  final DateTime until;

  /// Null when the clock changed on the way and nobody can tell.
  final Duration? length;
  final DropEnding ending;

  const Drop({
    required this.at,
    required this.until,
    required this.length,
    required this.ending,
  });
}

/// One camera's part in a session.
@immutable
class RoomSummary {
  final String id;
  final String name;

  /// False when the session has no log: that says nothing about this room.
  final bool recorded;

  /// Cover the whole session, in order and without holes.
  final List<Stretch> stretches;
  final List<Drop> drops;

  /// First moment there was sound; null when it never connected.
  final DateTime? liveFrom;

  /// Set when the camera joined a session that was already running.
  final DateTime? addedAt;

  /// Set when the camera was taken out and not put back.
  final DateTime? removedAt;

  /// The app was closed while this room was live.
  final bool wasClosed;

  /// When the room was live again after that; null when it never was.
  final DateTime? closedUntil;

  const RoomSummary({
    required this.id,
    required this.name,
    required this.recorded,
    required this.stretches,
    required this.drops,
    required this.liveFrom,
    required this.addedAt,
    required this.removedAt,
    required this.wasClosed,
    required this.closedUntil,
  });

  bool get heard => liveFrom != null;
}

/// A session as its event log tells it. Nothing here is estimated: what the
/// log cannot tell is null or [StretchKind.unknown].
@immutable
class SessionSummary {
  final String id;

  /// The window everything is drawn in.
  final DateTime from;
  final DateTime to;

  /// Null when the clock went backwards or the end was never written.
  final Duration? length;
  final bool endKnown;
  final bool running;

  /// False when the log is empty.
  final bool recorded;
  final List<RoomSummary> rooms;

  /// Drops of all rooms, with the ones that overlap counted once.
  final List<Drop> outages;

  /// The last time the app was opened again after it had been closed.
  final DateTime? reopenedAt;

  const SessionSummary({
    required this.id,
    required this.from,
    required this.to,
    required this.length,
    required this.endKnown,
    required this.running,
    required this.recorded,
    required this.rooms,
    required this.outages,
    required this.reopenedAt,
  });
}

/// The words `AudioPlayerNotifier.addCameraToSession` puts in its event.
const _addedDetail = 'added to mix';

/// Steps back smaller than this are the clock being trimmed, not changed.
const _clockSlack = Duration(seconds: 2);

/// Reads [session]'s event log. [now] ends a [running] session. The rooms come
/// in the user's own [order] (camera ids), or as they were started.
SessionSummary summarizeSession(
  Session session, {
  bool running = false,
  DateTime? now,
  List<String> order = const [],
}) {
  final from = session.startedAt;
  final end = session.endedAt ?? (running ? now ?? DateTime.now() : null);
  final to = end != null && !end.isBefore(from)
      ? end
      : _latestAfter(from, session.events);

  final rooms = <String, _Room>{
    for (final c in session.cameras) c.id: _Room(c.id, c.name, from),
  };

  var last = _Moment(from, from, from, 0);
  var on = false;
  DateTime? reopenedAt;
  for (final e in session.events) {
    final raw = e.timestamp;
    // Local times repeat when summer time ends, and a clock can be corrected:
    // the order of the log is right even when its times are not.
    final turned = raw.isBefore(last.raw.subtract(_clockSlack));
    final clock = raw.isBefore(from) ? from : (raw.isAfter(to) ? to : raw);
    final at = clock.isBefore(last.at) ? last.at : clock;
    final moment = _Moment(at, raw, clock, turned ? last.era + 1 : last.era);

    final id = e.cameraId;
    if (id != null) {
      rooms
          .putIfAbsent(id, () => _Room(id, e.cameraName ?? '', from))
          .take(e, moment);
      on = true;
    } else if (e.type == HealthEventType.monitoringStarted) {
      if (on) {
        reopenedAt = at;
        for (final room in rooms.values) {
          room.appClosed(last.at);
        }
      }
      on = true;
    } else if (e.type == HealthEventType.monitoringStopped) {
      for (final room in rooms.values) {
        room.stop(moment);
      }
      on = false;
    }
    last = moment;
  }

  final close = _Moment(to, to, to, last.era);
  final summaries = inOrderOf(
    [
      for (final room in rooms.values)
        room.finish(close, recorded: session.events.isNotEmpty),
    ],
    order,
    idOf: (room) => room.id,
  );
  return SessionSummary(
    id: session.id,
    from: from,
    to: to,
    length: end == null || end.isBefore(from) ? null : end.difference(from),
    endKnown: end != null,
    running: running,
    recorded: session.events.isNotEmpty,
    rooms: List.unmodifiable(summaries),
    outages: _merge([for (final room in summaries) ...room.drops]),
    reopenedAt: reopenedAt,
  );
}

DateTime _latestAfter(DateTime from, List<HealthEvent> events) {
  var latest = from;
  for (final e in events) {
    if (e.timestamp.isAfter(latest)) latest = e.timestamp;
  }
  return latest;
}

List<Drop> _merge(List<Drop> drops) {
  final sorted = [...drops]..sort((a, b) => a.at.compareTo(b.at));
  final merged = <Drop>[];
  for (final drop in sorted) {
    final before = merged.lastOrNull;
    if (before == null || !drop.at.isBefore(before.until)) {
      merged.add(drop);
      continue;
    }
    final until =
        drop.until.isAfter(before.until) ? drop.until : before.until;
    final known = before.length != null && drop.length != null;
    merged.last = Drop(
      at: before.at,
      until: until,
      length: known ? until.difference(before.at) : null,
      ending: before.ending == DropEnding.open ||
              drop.ending == DropEnding.open
          ? DropEnding.open
          : (until == before.until ? before.ending : drop.ending),
    );
  }
  return List.unmodifiable(merged);
}

/// A point in the log.
class _Moment {
  /// Where it is drawn; never before the moment that was logged earlier.
  final DateTime at;

  /// What the clock said, and the same kept inside the session.
  final DateTime raw;
  final DateTime clock;

  /// How often the clock had been set back by then.
  final int era;

  const _Moment(this.at, this.raw, this.clock, this.era);
}

class _Room {
  _Room(this.id, String name, this._since)
      : name = name.trim().isEmpty ? 'Camera' : name.trim();

  final String id;
  final String name;

  final _stretches = <Stretch>[];
  final _drops = <Drop>[];
  StretchKind _kind = StretchKind.off;
  DateTime _since;
  _Moment? _lost;
  DateTime? _liveFrom;
  DateTime? _addedAt;
  DateTime? _removedAt;
  bool _wasClosed = false;
  DateTime? _closedUntil;

  /// Tried and failed since it was last off.
  bool _struggling = false;

  void take(HealthEvent e, _Moment m) {
    switch (e.type) {
      case HealthEventType.streamStarted when e.detail == _addedDetail:
        _added(m);
      case HealthEventType.streamStarted || HealthEventType.reconnectSuccess:
        _live(m);
      case HealthEventType.streamError ||
            HealthEventType.zombieDetected ||
            HealthEventType.reconnectAttempt:
        if (_kind == StretchKind.live) {
          _lost = _goesOnFrom(m) ?? m;
          _turn(StretchKind.dropped, m.at);
        } else {
          _struggling = true;
        }
      case HealthEventType.driftResync:
        if (missedIn(e.detail) case final gap?) _missed(m, gap);
      case HealthEventType.monitoringStopped:
        _endDrop(m, DropEnding.removed);
        _turn(StretchKind.off, m.at);
        _removedAt = m.at;
        _struggling = false;
      case _:
        break;
    }
  }

  /// A gap that was just noted and led to a new connection is one drop, not
  /// two: where it began.
  _Moment? _goesOnFrom(_Moment m) {
    final last = _drops.lastOrNull;
    final gap = last?.length;
    if (last == null || gap == null || !_noted) return null;
    if (m.at.difference(last.until) > const Duration(seconds: 1)) return null;
    _drops.removeLast();
    return _Moment(last.at, m.raw.subtract(gap), m.clock.subtract(gap), m.era);
  }

  /// The latest drop is one of [_missed].
  bool _noted = false;

  /// The connection held, but [gap] of sound came too late to be played. Known
  /// only once it is over.
  void _missed(_Moment m, Duration gap) {
    if (_kind != StretchKind.live) return;
    var from = m.at.subtract(gap);
    if (from.isBefore(_since)) from = _since;
    _turn(StretchKind.dropped, from);
    _drops.add(Drop(
      at: from,
      until: m.at,
      length: gap,
      ending: DropEnding.back,
    ));
    _noted = true;
    _turn(StretchKind.live, m.at);
  }

  /// Written after the attempt to connect, whether or not that worked.
  void _added(_Moment m) {
    _removedAt = null;
    final first = _liveFrom;
    if (first == null ||
        m.at.difference(first) < const Duration(seconds: 5)) {
      _addedAt ??= m.at;
    }
    if (_kind == StretchKind.off && !_struggling) _live(m);
  }

  void _live(_Moment m) {
    _endDrop(m, DropEnding.back);
    if (_kind == StretchKind.unknown) _closedUntil = m.at;
    _turn(StretchKind.live, m.at);
    _liveFrom ??= m.at;
    _removedAt = null;
    _struggling = false;
  }

  /// The app started again without having stopped: from [lastWord] on nobody
  /// knows what this room did.
  void appClosed(DateTime lastWord) {
    if (_kind != StretchKind.live) return;
    _turn(StretchKind.unknown, lastWord);
    _wasClosed = true;
    _closedUntil = null;
  }

  void stop(_Moment m) {
    _endDrop(m, DropEnding.open);
    _turn(StretchKind.off, m.at);
    _struggling = false;
  }

  void _endDrop(_Moment m, DropEnding ending) {
    final lost = _lost;
    if (lost == null) return;
    _lost = null;
    _noted = false;
    _drops.add(Drop(
      at: lost.at,
      until: m.at,
      length: _length(lost, m),
      ending: ending,
    ));
  }

  Duration? _length(_Moment a, _Moment b) {
    final outside = a.raw.isAfter(a.clock) || b.raw.isBefore(b.clock);
    if (a.era != b.era || outside) return null;
    final length = b.clock.difference(a.clock);
    return length.isNegative ? Duration.zero : length;
  }

  void _turn(StretchKind kind, DateTime at) {
    if (kind == _kind) return;
    // A drop is kept even when it has no width: it did happen.
    if (at.isAfter(_since) || _kind == StretchKind.dropped) {
      _stretches.add(Stretch(_since, at, _kind));
    }
    _kind = kind;
    _since = at;
  }

  RoomSummary finish(_Moment end, {required bool recorded}) {
    _endDrop(end, DropEnding.open);
    if (end.at.isAfter(_since) || _stretches.isEmpty) {
      _stretches.add(Stretch(_since, end.at, _kind));
    }
    return RoomSummary(
      id: id,
      name: name,
      recorded: recorded,
      stretches: List.unmodifiable(_stretches),
      drops: List.unmodifiable(_drops),
      liveFrom: _liveFrom,
      addedAt: _addedAt,
      removedAt: _removedAt,
      wasClosed: _wasClosed,
      closedUntil: _closedUntil,
    );
  }
}
