import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/look_page.dart';
import '../../peer/providers/peer_host_provider.dart';

/// Settings: phones as cameras.
class PhoneSettingsScreen extends ConsumerWidget {
  const PhoneSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hostState = ref.watch(peerHostProvider);
    return LookPage(
      title: 'Phones',
      children: [
        LookGroup(
          children: [
            LookLink(
              icon: Icons.mic_none_rounded,
              title: 'Use this phone as a camera',
              subtitle: hostState.isRunning
                  ? 'Sharing microphone as "${hostState.name}"'
                  : 'Share this phone\'s microphone with another phone.',
              onTap: () => context.push('/host'),
            ),
            LookLink(
              icon: Icons.phone_android_rounded,
              title: 'Pair a spare phone',
              subtitle:
                  'Find a phone sharing its microphone and add it as a camera.',
              onTap: () => context.push('/pair'),
            ),
          ],
        ),
      ],
    );
  }
}
