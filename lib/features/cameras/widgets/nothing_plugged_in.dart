import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/toy_theme.dart';
import 'loose_cable.dart';
import 'picker_button.dart';
import 'picker_header.dart';

/// The Monitor tab before the first camera.
class NothingPluggedIn extends StatelessWidget {
  const NothingPluggedIn({
    super.key,
    required this.look,
    required this.onAddCamera,
    required this.onPairPhone,
    required this.onRefresh,
  });

  final AppLook look;
  final VoidCallback onAddCamera;
  final VoidCallback onPairPhone;

  /// Null without a console to ask.
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final words = _Words(this);
    if (look == AppLook.plain) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: words,
          ),
        ),
      );
    }
    final display = Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: const IdleDisplay(line: 'No rooms added'),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        // On its side the cable hangs next to the words instead of above.
        final beside = box.maxWidth >= 640 && box.maxHeight < 620;
        final width = math.min(box.maxWidth, beside ? 860.0 : 440.0);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: display),
            // Narrowed here: a box inside the sliver would hide its width from
            // the measuring that decides whether everything fits.
            SliverPadding(
              padding: EdgeInsets.symmetric(
                  horizontal: (box.maxWidth - width) / 2),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: beside
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: SizedBox(
                                height: math.max(0, box.maxHeight - 72),
                                child: const LooseCable(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Center(child: words),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: math.min(150, box.maxHeight * 0.3),
                              ),
                              child: const LooseCable(),
                            ),
                          ),
                          Padding(
                            padding:
                                const EdgeInsets.fromLTRB(24, 12, 24, 20),
                            child: words,
                          ),
                        ],
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Words extends StatelessWidget {
  const _Words(this.of);

  final NothingPluggedIn of;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = of.look == AppLook.toy;
    final onRefresh = of.onRefresh;
    final ink = toy ? context.toy.ink : theme.colorScheme.onSurface;
    final soft = toy ? context.toy.soft : theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Nothing plugged in yet',
            style: theme.textTheme.headlineMedium
                ?.copyWith(height: 1.12, color: ink),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Add a camera, or put a spare phone in the room and use its '
            'microphone.',
            style: theme.textTheme.bodyLarge?.copyWith(
              height: 1.45,
              color: toy ? ink : soft,
            ),
          ),
        ),
        PickerButton(
          look: of.look,
          label: 'Add a camera',
          onPressed: of.onAddCamera,
        ),
        PickerButton(
          look: of.look,
          label: 'Pair a spare phone',
          primary: false,
          onPressed: of.onPairPhone,
        ),
        if (onRefresh != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Cameras on your console show up here once RTSP is on for them '
              'in UniFi Protect.',
              style:
                  theme.textTheme.bodyMedium?.copyWith(height: 1.4, color: soft),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: toy ? ink : null,
                minimumSize: const Size(48, 48),
              ),
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ),
        ],
      ],
    );
  }
}
