import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/channel_geometry.dart';
import '../models/channel_palette.dart';
import 'toy_channel_key.dart';
import 'toy_channel_label.dart';

typedef ToyMenuItem = ({String label, VoidCallback onTap, bool bright});

/// What "More" opens: a tray of keys laid over part of the channel. The keys
/// share the whole tray between them, so there is no dead space to miss into.
class ToyChannelMenu extends StatelessWidget {
  const ToyChannelMenu({
    super.key,
    required this.geometry,
    required this.palette,
    required this.items,
  });

  final ChannelGeometry geometry;
  final ChannelPalette palette;
  final List<ToyMenuItem> items;

  @override
  Widget build(BuildContext context) {
    final columns = math.max(1, geometry.menuColumns);
    final rows = [
      for (var i = 0; i < items.length; i += columns)
        items.sublist(i, math.min(i + columns, items.length)),
    ];
    return GestureDetector(
      // Swallows taps between the keys: the fader is right under them.
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {},
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.dark,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: EdgeInsets.all(geometry.menuPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in row)
                        Expanded(child: _MenuKey(item)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuKey extends StatelessWidget {
  const _MenuKey(this.item);

  final ToyMenuItem item;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    final ink = item.bright ? toy.onAccent : ToyColors.black;
    return ToyChannelKey(
      label: item.label,
      onTap: item.onTap,
      color: item.bright ? toy.accent : ToyColors.cream,
      ink: ink,
      radius: 12,
      gap: const EdgeInsets.all(3),
      child: LayoutBuilder(
        builder: (context, box) {
          // Two words may stand under each other; one word is never broken.
          final style = toyText(14, color: ink, height: 1.1);
          final room = math.max(0.0, box.maxWidth - 4);
          final word = measureToyText(
            item.label,
            style,
            scaler: MediaQuery.textScalerOf(context),
            width: room,
            maxLines: 2,
          ).longestWord;
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: math.max(room, word.ceilToDouble()),
              child: Text(
                item.label,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
          );
        },
      ),
    );
  }
}
