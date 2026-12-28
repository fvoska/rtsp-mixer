import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../peer/screens/qr_scan_screen.dart';
import '../models/settings_bundle.dart';

/// Scans the settings of another phone, code after code. Pops with the
/// [SettingsBundle] once it has all of them.
class ScanSettingsScreen extends StatefulWidget {
  const ScanSettingsScreen({super.key});

  @override
  State<ScanSettingsScreen> createState() => _ScanSettingsScreenState();
}

class _ScanSettingsScreenState extends State<ScanSettingsScreen> {
  final _codes = BundleCollector();

  bool _onCode(String raw) {
    final bundle = _codes.add(raw);
    if (bundle != null) {
      context.pop(bundle);
      return true;
    }
    setState(() {});
    return false;
  }

  @override
  Widget build(BuildContext context) => QrScanner(
        hint: _codes.failed
            ? 'These settings cannot be read. Update Roomtone on both phones '
                'and try again.'
            : _codes.seen > 0
                ? '${_codes.seen} of ${_codes.count} codes read. Keep pointing '
                    'at the other phone.'
                : 'On the other phone, open Settings, then Copy settings, and '
                    'show the QR code.',
        otherwise: 'Back',
        onCode: _onCode,
      );
}
