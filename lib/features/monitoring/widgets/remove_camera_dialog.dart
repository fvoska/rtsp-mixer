import 'package:flutter/material.dart';

import '../../../core/widgets/look_page.dart';

/// Asks before a camera leaves the mix. Pops true when confirmed. Shared by
/// both looks, so they never promise different things.
class RemoveCameraDialog extends StatelessWidget {
  const RemoveCameraDialog({super.key, required this.cameraName});

  final String cameraName;

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('Remove $cameraName?'),
        content: const Text(
          'Stops just this camera. Other cameras keep monitoring. '
          'If this is the last camera, monitoring will stop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: lookDangerStyle(context),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      );
}
