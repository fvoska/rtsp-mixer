import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/widgets/look_page.dart';
import '../models/pairing_payload.dart';

/// Scans the pairing code of a host. Pops with a [PairingPayload] on the first
/// valid one; foreign codes are ignored silently.
class QrScanScreen extends StatelessWidget {
  const QrScanScreen({super.key});

  @override
  Widget build(BuildContext context) => QrScanner(
        hint: 'Point at the QR code on the other phone.',
        otherwise: 'Type the code instead',
        onCode: (raw) {
          final payload = PairingPayload.tryParse(raw);
          if (payload == null) return false;
          appLog('PAIR', 'Scanned pairing QR for "${payload.hostName}"');
          context.pop(payload);
          return true;
        },
      );
}

/// Full-screen QR scanner. Camera failures (no permission, no camera on a
/// tablet/desktop) render an inline message with a way back — never a crash.
class QrScanner extends StatefulWidget {
  const QrScanner({
    super.key,
    required this.hint,
    required this.otherwise,
    required this.onCode,
  });

  final String hint;

  /// What the person can do without a camera, on the way back.
  final String otherwise;

  /// Gets every code that is seen. True when that was the one.
  final bool Function(String raw) onCode;

  @override
  State<QrScanner> createState() => _QrScannerState();
}

class _QrScannerState extends State<QrScanner> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;
  bool _torch = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    try {
      for (final barcode in capture.barcodes) {
        final raw = barcode.rawValue;
        if (raw == null || !mounted) continue;
        if (widget.onCode(raw)) {
          _done = true;
          return;
        }
      }
    } catch (e) {
      appLog('PAIR', 'QR detect handler failed (ignored): $e');
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _torch = !_torch);
    } catch (e) {
      appLog('PAIR', 'torch toggle failed (ignored): $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _ScanError(
              message: switch (error.errorCode) {
                MobileScannerErrorCode.permissionDenied =>
                  'Camera permission was denied. Allow it in system settings.',
                MobileScannerErrorCode.unsupported =>
                  'No camera available on this device.',
                _ => 'The camera could not be started.',
              },
              otherwise: widget.otherwise,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _KeyOnPicture(
                        icon: Icons.arrow_back_rounded,
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      _KeyOnPicture(
                        icon: _torch
                            ? Icons.flashlight_off_rounded
                            : Icons.flashlight_on_rounded,
                        tooltip: _torch ? 'Torch off' : 'Torch on',
                        onPressed: _toggleTorch,
                      ),
                    ],
                  ),
                  const Spacer(),
                  _Hint(widget.hint),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Readable over whatever the camera sees.
class _KeyOnPicture extends StatelessWidget {
  const _KeyOnPicture({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(icon),
        tooltip: tooltip,
        onPressed: onPressed,
        style: lookIconKeyStyle(context) ??
            IconButton.styleFrom(
              backgroundColor: Colors.black.withValues(alpha: 0.7),
              foregroundColor: Colors.white,
              minimumSize: const Size(48, 48),
            ),
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(context.isToy ? 18 : 10),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontSize: 16, color: Colors.white),
        ),
      );
}

class _ScanError extends StatelessWidget {
  const _ScanError({required this.message, required this.otherwise});

  final String message;
  final String otherwise;

  @override
  Widget build(BuildContext context) => Container(
        color: context.pageGround,
        alignment: Alignment.center,
        padding: const EdgeInsets.fromLTRB(24, 84, 24, 84),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, size: 56),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.pop(),
                child: Text(otherwise),
              ),
            ],
          ),
        ),
      );
}
