import 'package:flutter/material.dart';

import '../../../core/widgets/scan_code.dart';
import '../models/pairing_payload.dart';

/// The pairing QR the host shows.
class PairingQr extends StatelessWidget {
  const PairingQr({super.key, required this.payload, this.size = 200});

  final PairingPayload payload;
  final double size;

  @override
  Widget build(BuildContext context) => ScanCode(
        payload.toString(),
        label: 'Pairing QR code for ${payload.hostName}',
        failure: 'QR unavailable — type the code instead',
        size: size,
      );
}
