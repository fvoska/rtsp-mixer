import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/look_page.dart';
import '../../peer/screens/qr_scan_screen.dart';
import '../services/settings_link.dart';

/// Scans the code of another phone and fetches its settings from there. Pops
/// with the `SettingsBundle`.
class ScanSettingsScreen extends ConsumerStatefulWidget {
  const ScanSettingsScreen({super.key, this.scanner = QrScanner.new});

  /// Tests have no camera.
  final Widget Function({
    required String hint,
    required String otherwise,
    required bool Function(String raw) onCode,
  }) scanner;

  @override
  ConsumerState<ScanSettingsScreen> createState() => _ScanSettingsScreenState();
}

class _ScanSettingsScreenState extends ConsumerState<ScanSettingsScreen> {
  bool _fetching = false;
  LinkTrouble? _trouble;

  bool _onCode(String raw) {
    if (!SettingsTicket.isOne(raw)) return false;
    final ticket = SettingsTicket.tryParse(raw);
    if (ticket == null) {
      setState(() => _trouble = LinkTrouble.unreadable);
    } else {
      _fetch(ticket);
    }
    return true;
  }

  Future<void> _fetch(SettingsTicket ticket) async {
    setState(() => _fetching = true);
    try {
      final bundle = await ref.read(settingsLinkProvider).fetch(ticket);
      if (mounted) context.pop(bundle);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _trouble = e is SettingsLinkException
            ? e.trouble
            : LinkTrouble.unreachable;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final trouble = _trouble;
    if (_fetching) {
      return const LookPage(
        title: 'Copy settings',
        children: [
          LookGroup(children: [
            LookLine.busy('Getting the settings from the other phone…'),
          ]),
        ],
      );
    }
    if (trouble != null) {
      return LookPage(
        title: 'Copy settings',
        children: [
          LookNotice(trouble == LinkTrouble.unreadable
              ? 'These settings cannot be read. Update Roomtone on both '
                  'phones and try again.'
              : 'The other phone did not answer. Both have to be on the same '
                  'WiFi, with the code still on its screen. Guest networks '
                  'often keep phones apart; a file works everywhere.'),
          LookInset(
            child: FilledButton.icon(
              onPressed: () => setState(() => _trouble = null),
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan again'),
            ),
          ),
        ],
      );
    }
    return widget.scanner(
      hint: 'On the other phone, open Settings, then Copy settings, and show '
          'the QR code. Both phones have to be on the same WiFi.',
      otherwise: 'Back',
      onCode: _onCode,
    );
  }
}
