import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';

class LogScreen extends StatefulWidget {
  const LogScreen({super.key});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  final _scrollController = ScrollController();
  bool _autoScroll = true;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    AppLogger.instance.addListener(_onLogUpdate);
  }

  @override
  void dispose() {
    AppLogger.instance.removeListener(_onLogUpdate);
    _scrollController.dispose();
    super.dispose();
  }

  void _onLogUpdate() {
    if (!mounted) return;
    setState(() {});
    if (_autoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
  }

  List<String> get _filteredLines {
    final lines = AppLogger.instance.lines;
    if (_filter.isEmpty) return lines;
    final upper = _filter.toUpperCase();
    return lines.where((l) => l.toUpperCase().contains(upper)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final lines = _filteredLines;
    final toy = context.isToy;
    final inks = _LogInks.of(context);

    return LookPage.filled(
      title: 'Logs',
      actions: [
        PopupMenuButton<_LogAction>(
          style: lookIconKeyStyle(context),
          onSelected: _onMenuAction,
          itemBuilder: (_) => [
            CheckedPopupMenuItem(
              value: _LogAction.toggleAutoScroll,
              checked: _autoScroll,
              child: const Text('Auto-scroll'),
            ),
            const PopupMenuItem(
              value: _LogAction.copyAll,
              child: ListTile(
                leading: Icon(Icons.copy_rounded),
                title: Text('Copy all to clipboard'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
      ],
      body: Column(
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
                      child: Text(
                        _filter.isEmpty
                            ? 'Nothing logged yet'
                            : 'No line contains "$_filter"',
                        style: lookSoft(context)
                            ?.copyWith(color: LookDisplay.soft(context)),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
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
      ),
    );
  }

  void _onMenuAction(_LogAction action) {
    switch (action) {
      case _LogAction.toggleAutoScroll:
        setState(() => _autoScroll = !_autoScroll);
      case _LogAction.copyAll:
        Clipboard.setData(ClipboardData(text: AppLogger.instance.exportFromDisk));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Logs copied to clipboard')),
        );
    }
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
    if (line.contains('[LIFECYCLE]')) return status.reconnecting;
    if (line.contains('[UI]')) return status.connecting;
    return plain;
  }
}

enum _LogAction { toggleAutoScroll, copyAll }
