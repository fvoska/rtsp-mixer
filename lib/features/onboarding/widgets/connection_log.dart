import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/app_typography.dart';
import 'setup_controls.dart';
import 'setup_style.dart';

/// What the app wrote down while connecting, folded away. People send it when
/// connecting fails.
class ConnectionLog extends StatefulWidget {
  const ConnectionLog({super.key, required this.style});

  final SetupStyle style;

  @override
  State<ConnectionLog> createState() => _ConnectionLogState();
}

class _ConnectionLogState extends State<ConnectionLog> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    AppLogger.instance.addListener(_onLine);
  }

  @override
  void dispose() {
    AppLogger.instance.removeListener(_onLine);
    super.dispose();
  }

  void _onLine() {
    if (!_open || !mounted) return;
    // Anything may log, also while a frame is being built.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(
          ClipboardData(text: AppLogger.instance.exportText));
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('Details copied')));
    } catch (e) {
      appLog('SETUP', 'Could not copy the details: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            expanded: _open,
            child: SetupPressable(
              onPressed: () => setState(() => _open = !_open),
              color: Colors.transparent,
              radius: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Details', style: style.label(15, color: style.soft)),
                  Icon(_open ? Icons.expand_less : Icons.expand_more,
                      color: style.soft),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...[
          Container(
            height: 200,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: style.isToy ? style.panelEdge : style.field,
              borderRadius: BorderRadius.circular(style.keyRadius),
            ),
            child: SingleChildScrollView(
              reverse: true,
              primary: false,
              child: SelectableText(
                AppLogger.instance.exportText,
                style: TextStyle(
                  fontFamily: AppTypography.mono,
                  fontSize: 11,
                  color: style.ink,
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: SetupLink(
              label: 'Copy the details',
              flush: true,
              onPressed: _copy,
              textStyle: style.label(15, color: style.link),
            ),
          ),
        ],
      ],
    );
  }
}
