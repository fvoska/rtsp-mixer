import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/toy_theme.dart';
import 'add_rtsp_camera_dialog.dart';
import '../../../core/theme/toy_plate.dart';

enum _Kind { address, phone }

/// The "+" next to the list: another camera, or a phone.
class AddCameraMenu extends ConsumerWidget {
  const AddCameraMenu({super.key, required this.look});

  final AppLook look;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toy = context.toy;
    return PopupMenuButton<_Kind>(
      tooltip: 'Add camera',
      icon: Icon(Icons.add, size: look == AppLook.toy ? 28 : 24),
      style: look == AppLook.toy
          ? toyKeyStyle(
              face: toy.key,
              edge: toy.keyEdge,
              ink: toy.keyInk,
              radius: 16,
              minimumSize: const Size(52, 56),
              padding: EdgeInsets.zero,
            )
          : null,
      color: look == AppLook.toy ? toy.panel : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onSelected: (kind) => switch (kind) {
        _Kind.address => showAddRtspCameraDialog(context, ref),
        _Kind.phone => context.push('/pair'),
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: _Kind.address,
          child: _Item(
            icon: Icons.videocam_outlined,
            title: 'Add a camera',
            line: 'With its RTSP address',
          ),
        ),
        PopupMenuItem(
          value: _Kind.phone,
          child: _Item(
            icon: Icons.phone_android,
            title: 'Pair a spare phone',
            line: 'And use its microphone',
          ),
        ),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.title, required this.line});

  final IconData icon;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(line),
        contentPadding: EdgeInsets.zero,
      );
}
