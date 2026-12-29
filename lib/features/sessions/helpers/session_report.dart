import '../../../core/logging/without_secrets.dart';
import '../../monitoring/models/session.dart';

/// A session as text, for whoever is going to look into it: what is known
/// about it, what happened, and everything that was logged. [about] is this
/// app and phone, [log] null when none was kept.
String sessionReport(Session session, {String? log, String about = ''}) {
  final end = session.endedAt;
  String two(int n) => n.toString().padLeft(2, '0');
  String clock(DateTime t) =>
      '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  // Events of older versions were stored as they came.
  return withoutSecrets([
    'Roomtone session ${session.id}',
    'From ${clock(session.startedAt)} to '
        '${end == null ? 'an unknown end' : clock(end)}',
    for (final c in session.cameras) 'Room: ${c.name} (${c.id})',
    if (about.isNotEmpty) 'Saved with $about',
    '',
    '--- What happened ---',
    if (session.events.isEmpty) 'Nothing was written down',
    for (final e in session.events)
      [clock(e.timestamp), e.type.name, ?e.cameraName, ?e.detail].join('  '),
    '',
    '--- Log ---',
    log?.trimRight() ?? 'No log was kept',
    '',
  ].join('\n'));
}

/// `roomtone-2026-12-27-2248.txt`
String sessionReportName(Session session) {
  final t = session.startedAt;
  String two(int n) => n.toString().padLeft(2, '0');
  return 'roomtone-${t.year}-${two(t.month)}-${two(t.day)}-'
      '${two(t.hour)}${two(t.minute)}.txt';
}
