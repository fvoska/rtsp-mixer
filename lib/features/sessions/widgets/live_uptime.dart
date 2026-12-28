import 'dart:async';

import 'package:flutter/material.dart';

import '../../monitoring/helpers/uptime_format.dart';

/// How long the running session has been going, counting along. Rests while
/// its tab is not showing.
class LiveUptime extends StatefulWidget {
  const LiveUptime({super.key, required this.startedAt, required this.style});

  final DateTime startedAt;
  final TextStyle? style;

  @override
  State<LiveUptime> createState() => _LiveUptimeState();
}

class _LiveUptimeState extends State<LiveUptime> {
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tick?.cancel();
    _tick = TickerMode.valuesOf(context).enabled
        ? Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
        formatUptime(DateTime.now().difference(widget.startedAt)),
        maxLines: 1,
        style: widget.style?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
}
