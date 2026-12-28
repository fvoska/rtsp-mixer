import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/logging/app_logger.dart';
import '../helpers/uptime_format.dart';

/// Rebuilds [builder] whenever the uptime of the session reads differently:
/// every second in the first minute, then once a minute.
class SessionUptime extends StatefulWidget {
  const SessionUptime({
    super.key,
    required this.startedAt,
    required this.builder,
  });

  /// Start of the session, or null when unknown.
  final DateTime? startedAt;

  /// The uptime is null when it is not known.
  final Widget Function(BuildContext context, String? uptime) builder;

  @override
  State<SessionUptime> createState() => _SessionUptimeState();
}

class _SessionUptimeState extends State<SessionUptime> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _wind();
  }

  @override
  void didUpdateWidget(SessionUptime old) {
    super.didUpdateWidget(old);
    if (old.startedAt != widget.startedAt) _wind();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _wind() {
    _tick?.cancel();
    final started = widget.startedAt;
    if (started == null) return;
    final elapsed = DateTime.now().difference(started);
    final wait = elapsed < const Duration(minutes: 1)
        ? const Duration(seconds: 1)
        : Duration(seconds: 60 - elapsed.inSeconds % 60);
    _tick = Timer(wait, () {
      if (!mounted) return;
      try {
        setState(() {});
      } catch (e) {
        appLog('MONITOR', 'Uptime tick skipped: $e');
      }
      _wind();
    });
  }

  @override
  Widget build(BuildContext context) {
    final started = widget.startedAt;
    return widget.builder(
      context,
      started == null ? null : formatUptime(DateTime.now().difference(started)),
    );
  }
}
