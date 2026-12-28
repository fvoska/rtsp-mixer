import 'package:flutter/foundation.dart';

import '../../monitoring/models/session.dart';
import '../models/session_summary.dart';

/// What happened, in one line. [trouble] is for the colour; the words say it
/// as well.
@immutable
class SessionNote {
  final String text;
  final bool trouble;

  const SessionNote(this.text, {this.trouble = false});

  @override
  bool operator ==(Object other) =>
      other is SessionNote && other.text == text && other.trouble == trouble;

  @override
  int get hashCode => Object.hash(text, trouble);

  @override
  String toString() => trouble ? '$text (trouble)' : text;
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// Rooms connect one after the other; only a wait longer than this is worth
/// a word.
const _lateAfter = Duration(minutes: 1);

String _two(int n) => n.toString().padLeft(2, '0');

String clockLabel(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// `Sun 27 Dec`, with the year when it is not this one.
String dayLabel(DateTime day, {required DateTime now}) {
  final month = _months[day.month - 1].substring(0, 3);
  final year = day.year == now.year ? '' : ' ${day.year}';
  return '${_days[day.weekday - 1]} ${day.day} $month$year';
}

/// `22:48 to 06:31`, and the day when that is not obvious.
String rangeLabel(SessionSummary s, {required DateTime now}) {
  final from = clockLabel(s.from);
  if (s.running) return 'Since $from';
  final length = s.length;
  if (length == null) {
    return s.endKnown
        ? 'From $from, the clock changed'
        : 'From $from, end not recorded';
  }
  final to = '$from to ${clockLabel(s.to)}';
  return length < const Duration(days: 1)
      ? to
      : '$to on ${dayLabel(s.to, now: now)}';
}

/// `7h 43m`, `43m`, `40s`.
String lengthLabel(Duration d) {
  if (d.isNegative) return '0s';
  if (d.inMinutes < 1) return '${d.inSeconds}s';
  if (d.inHours < 1) return '${d.inMinutes}m';
  return '${d.inHours}h ${_two(d.inMinutes % 60)}m';
}

/// How long a drop took: `40s`, `2m 10s`, `1h 05m`. Never `0s`.
String gapLabel(Duration d) {
  if (d.inSeconds < 1) return '1s';
  if (d.inMinutes < 1 || d.inHours >= 1) return lengthLabel(d);
  final seconds = d.inSeconds % 60;
  return seconds == 0
      ? '${d.inMinutes}m'
      : '${d.inMinutes}m ${_two(seconds)}s';
}

/// `19 in December`: sessions in the month of the newest, which comes first.
String? monthLabel(Iterable<Session> sessions, {required DateTime now}) {
  final newest = sessions.firstOrNull?.startedAt;
  if (newest == null) return null;
  final count = sessions
      .where((s) =>
          s.startedAt.year == newest.year && s.startedAt.month == newest.month)
      .length;
  final year = newest.year == now.year ? '' : ' ${newest.year}';
  return '$count in ${_months[newest.month - 1]}$year';
}

SessionNote roomNote(RoomSummary room, {required bool running}) {
  final from = room.liveFrom;
  if (from == null) {
    return !room.recorded
        ? const SessionNote('Nothing recorded')
        : SessionNote(running ? 'Not connected yet' : 'Never connected',
            trouble: true);
  }
  if (room.wasClosed) {
    return _closed(room.closedUntil, room.drops.length, running: running);
  }
  if (room.drops.isNotEmpty) return _dropped(room.drops, running: running);

  final added = room.addedAt, removed = room.removedAt;
  if (added != null) {
    return SessionNote('Added at ${clockLabel(added)}, no drops');
  }
  if (removed != null) {
    return SessionNote('No drops, removed at ${clockLabel(removed)}');
  }
  if (_isLate(room)) {
    return SessionNote('Connected at ${clockLabel(from)}, no drops',
        trouble: true);
  }
  return const SessionNote('No drops');
}

/// The same for all rooms together; the worst comes first.
SessionNote sessionNote(SessionSummary s) {
  if (!s.recorded || s.rooms.isEmpty) {
    return const SessionNote('Nothing recorded');
  }
  if (s.rooms.length == 1) return roomNote(s.rooms.single, running: s.running);

  final unheard = [for (final r in s.rooms) if (!r.heard) r];
  if (unheard.length == s.rooms.length) {
    return SessionNote(s.running ? 'Not connected yet' : 'Never connected',
        trouble: true);
  }
  if (unheard.isNotEmpty) {
    final one = unheard.length == 1;
    final who = one ? unheard.single.name : '${unheard.length} rooms';
    return SessionNote(
      s.running
          ? '$who ${one ? 'is' : 'are'} not connected yet'
          : '$who never connected',
      trouble: true,
    );
  }
  final reopened = s.reopenedAt;
  if (reopened != null && s.rooms.any((r) => r.wasClosed)) {
    return _closed(reopened, s.outages.length, running: s.running);
  }
  if (s.outages.isNotEmpty) return _dropped(s.outages, running: s.running);

  final late = [for (final r in s.rooms) if (_isLate(r)) r];
  if (late.length == 1) {
    return SessionNote(
      '${late.single.name} connected at ${clockLabel(late.single.liveFrom!)}',
      trouble: true,
    );
  }
  if (late.isNotEmpty) {
    return SessionNote('${late.length} rooms connected late', trouble: true);
  }
  return const SessionNote('No drops');
}

/// What may be said of a session that is still running. Null when the log has
/// nothing to say that the rooms' state does not contradict: "No drops" next
/// to "Connecting…" would be a promise.
SessionNote? runningNote(SessionSummary s, {required bool healthy}) {
  final note = sessionNote(s);
  if (note.trouble) return note;
  if (!healthy || !s.recorded) return null;
  return note.text == 'No drops' ? const SessionNote('No drops so far') : note;
}

/// Explains the striped stretch of a timeline.
const closedLegend =
    'Striped: the app was closed, so nothing was recorded.';

/// Everything at once, for a screen reader.
String spokenSession(SessionSummary s, {required DateTime now}) {
  final length = s.running ? null : s.length;
  final head = [
    dayLabel(s.from, now: now),
    rangeLabel(s, now: now),
    if (length != null) lengthLabel(length),
  ].join(', ');
  return [
    '$head.',
    if (s.recorded)
      for (final r in s.rooms) '${r.name}: ${roomNote(r, running: s.running).text}.'
    else
      'Nothing recorded.',
  ].join(' ');
}

bool _isLate(RoomSummary room) {
  final from = room.liveFrom;
  if (from == null || room.addedAt != null) return false;
  return from.difference(room.stretches.first.from) > _lateAfter;
}

SessionNote _closed(DateTime? back, int drops, {required bool running}) {
  if (drops > 0) {
    return SessionNote(
      'App was closed, and $drops ${drops == 1 ? 'drop' : 'drops'}',
      trouble: true,
    );
  }
  final then = back != null
      ? 'back at ${clockLabel(back)}'
      : (running ? 'not back yet' : 'never came back');
  return SessionNote('App was closed, $then', trouble: true);
}

SessionNote _dropped(List<Drop> drops, {required bool running}) {
  final last = drops.last;
  final open = last.ending == DropEnding.open;
  if (drops.length == 1) {
    final length = last.length;
    final then = switch (last.ending) {
      DropEnding.open => running ? 'not back yet' : 'never came back',
      DropEnding.removed => 'then removed',
      DropEnding.back => length == null
          ? 'then came back'
          : 'back in ${gapLabel(length)}',
    };
    return SessionNote('Dropped at ${clockLabel(last.at)}, $then',
        trouble: true);
  }
  final count = '${drops.length} drops';
  if (open) {
    return SessionNote('$count, gone since ${clockLabel(last.at)}',
        trouble: true);
  }
  var total = Duration.zero;
  var unknown = 0;
  for (final drop in drops) {
    final length = drop.length;
    length == null ? unknown++ : total += length;
  }
  if (unknown == drops.length) return SessionNote(count, trouble: true);
  final least = unknown == 0 ? '' : 'at least ';
  return SessionNote('$count, $least${gapLabel(total)} in all', trouble: true);
}

/// One label under the chart; [position] runs from 0 to 1.
@immutable
class AxisTick {
  final double position;
  final String label;

  const AxisTick(this.position, this.label);
}

const _steps = [5, 10, 15, 30, 60, 120, 180, 240, 360, 720, 1440, 2880];

/// Round times between [from] and [to], at most [max] of them; none when no
/// round step fits.
List<AxisTick> axisTicks(DateTime from, DateTime to, {required int max}) {
  final span = to.difference(from).inMilliseconds;
  if (span <= 0 || max < 1) return const [];
  for (final step in _steps) {
    // One more can fit than the span divides into.
    if (span / Duration(minutes: step).inMilliseconds > max) continue;
    final ticks = <AxisTick>[];
    // Counted in calendar minutes from midnight, so that the hours stay round
    // when the clock changes in the night.
    for (var i = 0;; i++) {
      final t = DateTime(from.year, from.month, from.day, 0, i * step);
      if (t.isAfter(to)) break;
      if (t.isBefore(from)) continue;
      ticks.add(AxisTick(
        t.difference(from).inMilliseconds / span,
        step >= 1440
            ? _days[t.weekday - 1]
            : (step >= 60 ? _two(t.hour) : clockLabel(t)),
      ));
    }
    if (ticks.length <= max) return ticks;
  }
  return const [];
}
