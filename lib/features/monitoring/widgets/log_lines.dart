import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';

/// Lines of a log with a field to filter them, on the ground of the look.
class LogLines extends StatefulWidget {
  const LogLines({
    super.key,
    required this.lines,
    this.controller,
    this.empty = 'Nothing logged yet',
  });

  final List<String> lines;
  final ScrollController? controller;

  /// What to say when there are none.
  final String empty;

  @override
  State<LogLines> createState() => _LogLinesState();
}

class _LogLinesState extends State<LogLines> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final upper = _filter.toUpperCase();
    final lines = _filter.isEmpty
        ? widget.lines
        : [
            for (final l in widget.lines)
              if (l.toUpperCase().contains(upper)) l,
          ];
    final toy = context.isToy;
    final inks = _LogInks.of(context);
    return Column(
      children: [
        LookInset(
          bottom: 12,
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Filter, like AUDIO or ERROR',
              prefixIcon: Icon(Icons.filter_list_rounded),
            ),
            onChanged: (v) => setState(() => _filter = v),
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            margin: toy ? const EdgeInsets.fromLTRB(12, 0, 12, 12) : null,
            clipBehavior: toy ? Clip.antiAlias : Clip.none,
            decoration: BoxDecoration(
              // Small coloured print needs the most contrast there is.
              color: toy ? LookDisplay.ground(context) : context.pageGround,
              borderRadius: BorderRadius.circular(toy ? 18 : 0),
            ),
            child: lines.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        _filter.isEmpty
                            ? widget.empty
                            : 'No line contains "$_filter"',
                        textAlign: TextAlign.center,
                        style: lookSoft(context)
                            ?.copyWith(color: LookDisplay.soft(context)),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: widget.controller,
                    padding: EdgeInsets.symmetric(
                        horizontal: toy ? 14 : 20, vertical: 12),
                    itemCount: lines.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        lines[i],
                        style: TextStyle(
                          fontFamily: AppTypography.mono,
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          height: 1.35,
                          color: inks.of(lines[i]),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Colours of the lines on the ground they lie on. The toy display is black by
/// day as well, so it always takes the night's.
class _LogInks {
  const _LogInks(this.plain, this.status);

  factory _LogInks.of(BuildContext context) => _LogInks(
        LookDisplay.soft(context),
        context.isToy ? ToyTheme.night.statusColors : context.statusColors,
      );

  final Color plain;
  final StatusColors status;

  Color of(String line) {
    if (line.contains('[ERROR]') ||
        line.contains('error') ||
        line.contains('Error')) {
      return status.offline;
    }
    if (line.contains('[FGS]')) return status.live;
    if (line.contains('[LIFECYCLE]') || line.contains('[DRIFT]')) {
      return status.reconnecting;
    }
    if (line.contains('[UI]')) return status.connecting;
    return plain;
  }
}
