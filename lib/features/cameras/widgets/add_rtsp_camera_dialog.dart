import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/spacing.dart';
import '../providers/camera_provider.dart';

/// Validate a manually-entered RTSP/RTSPS URL. Returns an error string for an
/// invalid form field, or null when acceptable.
String? validateRtspUrl(String? v) {
  final value = v?.trim() ?? '';
  if (value.isEmpty) return 'Required';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'rtsp' && uri.scheme != 'rtsps') ||
      uri.host.isEmpty) {
    return 'Enter a valid rtsp:// or rtsps:// URL';
  }
  return null;
}

/// Validate an OPTIONAL RTSP/RTSPS URL field: empty is fine, but a non-empty
/// value must be a valid rtsp:// or rtsps:// URL.
String? validateOptionalRtspUrl(String? v) {
  final value = v?.trim() ?? '';
  if (value.isEmpty) return null;
  return validateRtspUrl(value);
}

/// Prompt for a manual RTSP camera (name + URL + optional remote URL) and add
/// it on confirm.
Future<void> showAddRtspCameraDialog(
    BuildContext context, WidgetRef ref) async {
  final nameController = TextEditingController();
  final urlController = TextEditingController();
  final remoteUrlController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add RTSP camera'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name (optional)',
                    hintText: 'Nursery',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Spacing.md),
                TextFormField(
                  controller: urlController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'RTSP URL',
                    hintText: 'rtsp://192.168.1.50:554/stream',
                    border: OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  validator: validateRtspUrl,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Spacing.md),
                TextFormField(
                  controller: remoteUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Remote URL (optional)',
                    hintText: 'rtsp://100.64.0.9:554/stream',
                    helperText: 'VPN/Tailscale fallback tried when the '
                        'primary URL is unreachable.',
                    helperMaxLines: 2,
                    border: OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  validator: validateOptionalRtspUrl,
                  onFieldSubmitted: (_) {
                    if (formKey.currentState!.validate()) {
                      Navigator.of(ctx).pop(true);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(cameraNotifierProvider.notifier).addManualCamera(
            url: urlController.text,
            name: nameController.text,
            remoteUrl: remoteUrlController.text,
          );
    }
  } finally {
    nameController.dispose();
    urlController.dispose();
    remoteUrlController.dispose();
  }
}

/// What the picker's "+" menu can add.
