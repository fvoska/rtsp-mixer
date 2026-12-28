import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/toy_theme.dart';

/// Two cards, each drawn in the look it stands for. Used in Settings and, in
/// a later step, as the first page of the onboarding.
class LookPicker extends StatelessWidget {
  const LookPicker({super.key, required this.look, required this.onPick});

  final AppLook look;
  final ValueChanged<AppLook> onPick;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final option in AppLook.values) ...[
            if (option != AppLook.values.first)
              const SizedBox(width: Spacing.sm + Spacing.xs),
            Expanded(
              child: _LookCard(
                look: option,
                selected: option == look,
                onTap: () => onPick(option),
              ),
            ),
          ],
        ],
      );
}

class _LookCard extends StatelessWidget {
  const _LookCard({
    required this.look,
    required this.selected,
    required this.onTap,
  });

  final AppLook look;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final toy = look == AppLook.toy;
    final radius = BorderRadius.circular(toy ? 22 : 12);
    final background = toy ? ToyColors.cream : const Color(0xFF1C3436);
    final ink = toy ? ToyColors.black : const Color(0xFFE8F0EF);
    return Semantics(
      button: true,
      selected: selected,
      label: '${appLookLabel(look)} look',
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(toy ? 25 : 15),
          border: Border.all(
            width: 3,
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
          ),
        ),
        child: Material(
          color: background,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 92,
                  child: CustomPaint(
                    painter: toy
                        ? const _ToyPreview()
                        : const _PlainPreview(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          appLookLabel(look),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: toy ? ToyTheme.family : 'Nunito Sans',
                            fontWeight:
                                toy ? FontWeight.w900 : FontWeight.w600,
                            fontSize: 17,
                            color: ink,
                          ),
                        ),
                      ),
                      if (selected) Icon(Icons.check, size: 20, color: ink),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two faders on two plastics: also the shape of the playful app icon.
class _ToyPreview extends CustomPainter {
  const _ToyPreview();

  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width / 2;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, half, size.height),
      Paint()..color = const Color(0xFFCF3F2C),
    );
    canvas.drawRect(
      Rect.fromLTWH(half, 0, half, size.height),
      Paint()..color = const Color(0xFFF3B533),
    );
    void fader(double x, double at) {
      final slot = Rect.fromLTRB(x - 5, 12, x + 5, size.height - 12);
      canvas.drawRRect(
        RRect.fromRectAndRadius(slot, const Radius.circular(5)),
        Paint()..color = ToyColors.black,
      );
      final cap = Rect.fromCenter(
        center: Offset(x, slot.top + slot.height * at),
        width: 34,
        height: 22,
      );
      const corner = Radius.circular(7);
      canvas.drawRRect(
        RRect.fromRectAndRadius(cap.shift(const Offset(0, 4)), corner),
        Paint()..color = const Color(0xFFB9A584),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(cap, corner),
        Paint()..color = ToyColors.cream,
      );
    }

    fader(half * 0.62, 0.26);
    fader(half * 1.38, 0.66);
  }

  @override
  bool shouldRepaint(_ToyPreview oldDelegate) => false;
}

/// A minute of sound with the trigger line.
class _PlainPreview extends CustomPainter {
  const _PlainPreview();

  static const _bars = [
    .10, .14, .08, .16, .12, .34, .38, .14, .10, .12, .08, .16, .13, .10, //
    .52, .74, .90, .66, .80, .96, .70, .42, .16, .11, .14,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0B1618),
    );
    const pad = 14.0;
    final step = (size.width - pad * 2) / _bars.length;
    final floor = size.height - 14, room = size.height - 30;
    for (final (i, v) in _bars.indexed) {
      canvas.drawRect(
        Rect.fromLTWH(pad + i * step, floor - v * room, step - 1.5, v * room),
        Paint()
          ..color = v > 0.25
              ? const Color(0xFF3FBFAD)
              : const Color(0xFF4B6668),
      );
    }
    final line = Paint()
      ..color = const Color(0xFF9DB1B1)
      ..strokeWidth = 1;
    for (var x = pad; x < size.width - pad; x += 7) {
      final y = floor - 0.25 * room;
      canvas.drawLine(Offset(x, y), Offset(x + 3, y), line);
    }
  }

  @override
  bool shouldRepaint(_PlainPreview oldDelegate) => false;
}
