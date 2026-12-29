import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/plain_palette.dart';
import 'plain_key.dart';
import 'plain_text.dart';

typedef PlainMenuItem = ({String label, VoidCallback onTap});

/// What "More" opens: a sheet over part of the channel, shared between its
/// entries. Under each other they read like a list, side by side they are
/// centred.
class PlainMenu extends StatelessWidget {
  const PlainMenu({
    super.key,
    required this.items,
    required this.columns,
    required this.pad,
    required this.palette,
  });

  final List<PlainMenuItem> items;
  final int columns;
  final double pad;
  final PlainPalette palette;

  @override
  Widget build(BuildContext context) {
    final list = columns == 1;
    final line = BorderSide(color: palette.line);
    final measure = PlainMeasure.of(context);
    return GestureDetector(
      // Swallows what lands beside the entries: the fader is right under them.
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {},
      onVerticalDragStart: (_) {},
      onHorizontalDragStart: (_) {},
      child: ColoredBox(
        color: palette.sheet,
        child: LayoutBuilder(builder: (context, box) {
          final rows = (items.length / columns).ceil();
          final height = box.maxHeight / math.max(1, rows);
          final width = box.maxWidth / columns;
          return Stack(
            children: [
              for (final (i, item) in items.indexed)
                Positioned(
                  left: i % columns * width,
                  top: i ~/ columns * height,
                  width: width,
                  height: height,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: line,
                        left: i % columns == 0 ? BorderSide.none : line,
                      ),
                    ),
                    child: PlainKey(
                      label: item.label,
                      onTap: item.onTap,
                      ink: palette.ink,
                      radius: 6,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: list ? pad : 4),
                        child: Align(
                          alignment:
                              list ? Alignment.centerLeft : Alignment.center,
                          child: _label(
                              measure, item.label, width - 2 * (list ? pad : 4)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }

  /// Two words may stand under each other; one word is never broken.
  Widget _label(PlainMeasure measure, String label, double width) {
    final style = plainText(columns == 1 ? 16 : 15,
        color: palette.ink, height: 1.15);
    return Text(
      label,
      maxLines: 2,
      textAlign: columns == 1 ? TextAlign.start : TextAlign.center,
      style: measure.fitWords(label, style, width),
    );
  }
}
