import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/spacing.dart';
import '../../onboarding/helpers/rtsp_address.dart';
import '../providers/camera_provider.dart';

typedef _Entry = ({String name, String url, String remoteUrl});

/// Prompt for a manual RTSP camera (name + URL + optional remote URL) and add
/// it on confirm.
Future<void> showAddRtspCameraDialog(
    BuildContext context, WidgetRef ref) async {
  // The screen behind the dialog may be gone by the time it closes.
  final cameras = ref.read(cameraNotifierProvider.notifier);
  final entry = await showDialog<_Entry>(
    context: context,
    builder: (_) => const _AddRtspCameraDialog(),
  );
  if (entry == null) return;
  try {
    await cameras.addManualCamera(
      url: entry.url,
      name: entry.name,
      remoteUrl: entry.remoteUrl,
    );
  } catch (e) {
    appLog('CAM', 'Could not add the camera: $e');
  }
}

class _AddRtspCameraDialog extends StatefulWidget {
  const _AddRtspCameraDialog();

  @override
  State<_AddRtspCameraDialog> createState() => _AddRtspCameraDialogState();
}

class _AddRtspCameraDialogState extends State<_AddRtspCameraDialog> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _remoteUrl = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _remoteUrl.dispose();
    super.dispose();
  }

  void _add() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop((
      name: _name.text,
      url: _url.text,
      remoteUrl: _remoteUrl.text,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        // Title and fields scroll together, so a short screen with a keyboard
        // on it still reaches every field.
        scrollable: true,
        title: const Text('Add a camera'),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: Spacing.md,
            children: [
              // Room for the label, which would lose its top half to the
              // scroll view.
              const SizedBox(height: 0),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Room (optional)',
                  hintText: 'Kitchen',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _url,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'RTSP address',
                  hintText: 'rtsp://192.168.1.50:554/stream',
                  errorMaxLines: 3,
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                validator: validateRtspAddress,
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _remoteUrl,
                decoration: const InputDecoration(
                  labelText: 'Away from home (optional)',
                  hintText: 'rtsp://100.64.0.9:554/stream',
                  helperText: 'A VPN or Tailscale address, tried when the '
                      'first one does not answer.',
                  helperMaxLines: 4,
                  errorMaxLines: 3,
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                validator: validateOptionalRtspAddress,
                onFieldSubmitted: (_) => _add(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _add, child: const Text('Add')),
        ],
      );
}
