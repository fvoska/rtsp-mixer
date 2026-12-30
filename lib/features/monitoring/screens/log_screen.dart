import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/widgets/look_page.dart';
import '../helpers/save_log.dart';
import '../widgets/log_lines.dart';

/// What the app has logged since it was started. The log of one session is in
/// the session itself.
class LogScreen extends ConsumerStatefulWidget {
  const LogScreen({super.key});

  @override
  ConsumerState<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends ConsumerState<LogScreen> {
  final _scrollController = ScrollController();
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    AppLogger.instance.addListener(_onLogUpdate);
    _showNewest();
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
    if (_autoScroll) _showNewest();
  }

  void _showNewest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) => LookPage.filled(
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
              const PopupMenuItem(
                value: _LogAction.save,
                child: ListTile(
                  leading: Icon(Icons.save_alt_rounded),
                  title: Text('Save to a file'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
        body: LogLines(
          lines: AppLogger.instance.lines,
          controller: _scrollController,
        ),
      );

  void _onMenuAction(_LogAction action) {
    switch (action) {
      case _LogAction.toggleAutoScroll:
        setState(() => _autoScroll = !_autoScroll);
      case _LogAction.copyAll:
        copyLog(context, AppLogger.instance.exportFromDisk);
      case _LogAction.save:
        saveLog(context, ref, 'roomtone-log.txt',
            AppLogger.instance.exportFromDisk);
    }
  }
}

enum _LogAction { toggleAutoScroll, copyAll, save }
