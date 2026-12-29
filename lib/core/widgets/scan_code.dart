import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../theme/spacing.dart';

/// A QR code for another phone to scan. Always black on white inside a padded
/// card regardless of theme: phone cameras decode a high-contrast code far
/// more reliably than a teal-on-petrol one, and the nursery is dark.
class ScanCode extends StatelessWidget {
  const ScanCode(
    this.data, {
    super.key,
    required this.label,
    required this.failure,
    this.size = 200,
  });

  final String data;

  /// Read out in place of the picture.
  final String label;

  /// Shown when [data] does not fit a code.
  final String failure;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: Container(
          padding: const EdgeInsets.all(Spacing.md),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(Radii.inner),
          ),
          child: QrImageView(
            data: data,
            version: QrVersions.auto,
            size: size,
            padding: EdgeInsets.zero,
            backgroundColor: Colors.white,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: Colors.black,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: Colors.black,
            ),
            errorStateBuilder: (_, _) => SizedBox(
              width: size,
              height: size,
              child: Center(
                child: Text(
                  failure,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black),
                ),
              ),
            ),
          ),
        ),
      );
}
