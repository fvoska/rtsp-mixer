import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';

/// Lies unseen over the plug of a channel, which is painted with its body.
class PlugButton extends StatefulWidget {
  const PlugButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  State<PlugButton> createState() => _PlugButtonState();
}

class _PlugButtonState extends State<PlugButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        label: widget.label,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (on) => setState(() => _focused = on),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            key: const ValueKey('plug face'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: _focused
                ? IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: context.toy.ink, width: 3),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      );
}
