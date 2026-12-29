import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/look_page.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_subtitle.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/hidden_cameras_provider.dart';
import '../../cameras/widgets/hidden_cameras_sheet.dart';

/// Settings: where the cameras are, and which of them to offer.
class CameraSettingsScreen extends ConsumerWidget {
  const CameraSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider).value;
    final isUnifiMode = authState?.usesConsole ?? false;
    final manualCameras = ref.watch(manualCamerasProvider);
    final hiddenCount = ref.watch(hiddenCameraCountProvider);
    return LookPage(
      title: 'Cameras',
      children: [
        LookGroup(
          children: [
            if (isUnifiMode)
              LookLink(
                icon: Icons.lan_outlined,
                title: 'Console local address',
                subtitle: authState?.host ?? 'Not set',
                trailing: Icons.edit_outlined,
                onTap: () => _editLocalHost(context, ref, authState?.host),
              ),
            if (ref.watch(consoleCamerasProvider).isNotEmpty)
              LookLink(
                icon: Icons.visibility_outlined,
                title: 'Cameras to show',
                subtitle: hiddenCount == 0
                    ? 'All. Hide the ones you never listen to.'
                    : hiddenCamerasLabel(hiddenCount),
                onTap: () => showHiddenCamerasSheet(context),
              ),
            // Global remote address: in Unifi mode it's the console's
            // remote URL; in manual mode it rehosts every camera's stream
            // URL as a fallback candidate (NVR-style setups).
            LookLink(
              icon: Icons.vpn_lock_outlined,
              title: isUnifiMode ? 'Console remote URL' : 'Remote address',
              subtitle: authState?.remoteHost ?? 'Not set',
              trailing: Icons.edit_outlined,
              onTap: () => _editRemoteHost(
                context,
                ref,
                authState?.remoteHost,
                isUnifiMode: isUnifiMode,
              ),
            ),
            for (final camera in manualCameras)
              LookLink(
                icon: Icons.videocam_outlined,
                title: '${cameraName(camera)} remote URL',
                subtitle: _withoutLogin(camera.remoteUrl) ?? 'Not set',
                trailing: Icons.edit_outlined,
                onTap: () => _editCameraRemoteUrl(context, ref, camera),
              ),
          ],
        ),
      ],
    );
  }

  /// A camera's address without the login many cameras want in it.
  static String? _withoutLogin(String? url) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !url.contains('@')) return url;
    // A login that breaks the address cannot be cut out of it for certain.
    return uri.userInfo.isEmpty ? 'Set' : uri.replace(userInfo: '').toString();
  }

  Future<void> _editLocalHost(
      BuildContext context, WidgetRef ref, String? current) async {
    final result = await _showEditAddressDialog(
      context,
      title: 'Console local address',
      initialValue: current,
      hint: '192.168.1.1',
      helperText: 'IP or hostname of the console on your home network.',
      validator: (v) => v.trim().isEmpty ? 'Required' : null,
    );
    if (result == null || result.value == null) return;
    await ref.read(authNotifierProvider.notifier).updateLocalHost(result.value!);
  }

  Future<void> _editRemoteHost(
    BuildContext context,
    WidgetRef ref,
    String? current, {
    required bool isUnifiMode,
  }) async {
    final result = await _showEditAddressDialog(
      context,
      title: isUnifiMode ? 'Console remote URL' : 'Remote address',
      initialValue: current,
      hint: '100.64.0.9 or nvr.tailnet.ts.net',
      helperText: isUnifiMode
          ? 'VPN/Tailscale address tried when the local address is '
              'unreachable. Leave empty or Clear to remove.'
          : 'VPN/Tailscale address of the NVR/host serving your streams. '
              'Camera URLs are re-pointed at it when the local address is '
              'unreachable. Leave empty or Clear to remove.',
      allowClear: true,
    );
    if (result == null) return;
    await ref.read(authNotifierProvider.notifier).updateRemoteHost(result.value);
  }

  Future<void> _editCameraRemoteUrl(
      BuildContext context, WidgetRef ref, ProtectCamera camera) async {
    final result = await _showEditAddressDialog(
      context,
      title: '${camera.name ?? 'Camera'} remote URL',
      initialValue: camera.remoteUrl,
      hint: 'rtsp://100.64.0.9:554/stream',
      helperText: 'VPN/Tailscale stream URL tried when the primary URL is '
          'unreachable. Leave empty or Clear to remove.',
      allowClear: true,
      validator: (v) {
        final value = v.trim();
        if (value.isEmpty) return null; // empty = clear
        final uri = Uri.tryParse(value);
        if (uri == null ||
            (uri.scheme != 'rtsp' && uri.scheme != 'rtsps') ||
            uri.host.isEmpty) {
          return 'Enter a valid rtsp:// or rtsps:// URL';
        }
        return null;
      },
    );
    if (result == null) return;
    // Empty string clears remoteUrl (see updateManualCamera semantics).
    await ref
        .read(cameraNotifierProvider.notifier)
        .updateManualCamera(camera.id, remoteUrl: result.value ?? '');
  }

  /// Single-field edit dialog. Returns:
  /// - null when cancelled
  /// - (value: non-empty string) when saved
  /// - (value: null) when cleared (or saved empty with [allowClear])
  Future<({String? value})?> _showEditAddressDialog(
    BuildContext context, {
    required String title,
    String? initialValue,
    String? hint,
    String? helperText,
    bool allowClear = false,
    String? Function(String value)? validator,
  }) async {
    final controller = TextEditingController(text: initialValue ?? '');
    final formKey = GlobalKey<FormState>();
    try {
      return await showDialog<({String? value})>(
        context: context,
        builder: (ctx) {
          void save() {
            if (formKey.currentState!.validate()) {
              final text = controller.text.trim();
              Navigator.of(ctx).pop((value: text.isEmpty ? null : text));
            }
          }

          return AlertDialog(
            scrollable: true,
            title: Text(title),
            content: Form(
              key: formKey,
              child: TextFormField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: hint,
                  helperText: helperText,
                ),
                autocorrect: false,
                validator:
                    validator == null ? null : (v) => validator(v ?? ''),
                onFieldSubmitted: (_) => save(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              if (allowClear)
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop((value: null)),
                  child: const Text('Clear'),
                ),
              FilledButton(
                onPressed: save,
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    } finally {
      controller.dispose();
    }
  }
}
