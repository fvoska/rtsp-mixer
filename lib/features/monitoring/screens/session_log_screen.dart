import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/look_page.dart';
import '../../sessions/helpers/session_report.dart';
import '../helpers/save_log.dart';
import '../models/session.dart';
import '../services/session_log.dart';
import '../widgets/log_lines.dart';

/// Everything that was logged during one session, to read or to hand on.
class SessionLogScreen extends ConsumerStatefulWidget {
  const SessionLogScreen({super.key, required this.session, this.running = false});

  final Session session;
  final bool running;

  @override
  ConsumerState<SessionLogScreen> createState() => _SessionLogScreenState();
}

class _SessionLogScreenState extends ConsumerState<SessionLogScreen> {
  bool _loading = true;
  String? _log;
  List<String> _lines = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final log = await ref.read(sessionLogProvider).read(widget.session.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _log = log;
      // The day is the same all along; the clock has room for the words.
      _lines = [
        for (final line in (log ?? '').trimRight().split('\n'))
          if (line.isNotEmpty) line.replaceFirst(_stamp, ''),
      ];
    });
  }

  static final _stamp = RegExp(r'^\d{4}-\d\d-\d\d (?=\d\d:\d\d:\d\d)');

  Future<String> _report() async => sessionReport(
        widget.session,
        log: _log,
        about: await ref.read(sessionLogProvider).about(),
      );

  Future<void> _hand({required bool save}) async {
    if (widget.running) await _load();
    final report = await _report();
    if (!mounted) return;
    save
        ? await saveLog(
            context, ref, sessionReportName(widget.session), report)
        : await copyLog(context, report);
  }

  @override
  Widget build(BuildContext context) => LookPage.filled(
        title: 'Session log',
        actions: [
          PopupMenuButton<VoidCallback>(
            style: lookIconKeyStyle(context),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              if (widget.running)
                PopupMenuItem(
                    value: _load,
                    child: const _Entry(Icons.refresh_rounded, 'Refresh')),
              PopupMenuItem(
                  value: () => _hand(save: false),
                  child: const _Entry(Icons.copy_rounded, 'Copy to clipboard')),
            ],
          ),
        ],
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LookInset(
              bottom: 12,
              child: FilledButton.icon(
                onPressed: _loading ? null : () => _hand(save: true),
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Save to a file'),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : LogLines(
                      lines: _lines,
                      empty: 'No log was kept for this session. Roomtone keeps '
                          'those of the last 30, from version 2 on. The file '
                          'still has what happened.',
                    ),
            ),
          ],
        ),
      );
}

class _Entry extends StatelessWidget {
  const _Entry(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(text),
        contentPadding: EdgeInsets.zero,
      );
}
