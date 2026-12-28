import 'package:flutter/material.dart';

import '../helpers/camera_subtitle.dart';
import '../models/protect_camera.dart';

/// Asks before a camera added on this phone is forgotten: getting it back means
/// typing its address or pairing again.
Future<bool> confirmDeleteCamera(
    BuildContext context, ProtectCamera camera) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialog) {
      final scheme = Theme.of(dialog).colorScheme;
      return AlertDialog(
        scrollable: true,
        title: Text('Remove ${cameraName(camera)}?'),
        content: Text(camera.isPeer
            ? 'Roomtone forgets this phone. To hear it again you have to pair '
                'it once more.'
            : 'Roomtone forgets its address. To hear it again you have to '
                'type it in once more.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Remove'),
          ),
        ],
      );
    },
  );
  return sure ?? false;
}
