import 'package:flutter/material.dart';

import '../../../core/theme/toy_plate.dart';
import '../models/channel_dress.dart';
import '../models/channel_palette.dart';

/// A piece of a channel's plastic, to know the room by in a list.
class PlasticSwatch extends StatelessWidget {
  const PlasticSwatch(this.plastic, {super.key, this.gone = false});

  final ToyPlastic plastic;
  final bool gone;

  @override
  Widget build(BuildContext context) {
    final palette =
        ChannelPalette.of(plastic, ToyMode.of(context), gone: gone);
    return CustomPaint(
      size: const Size(34, 38),
      painter: ToyPlatePainter(
          face: palette.base, edge: palette.dark, radius: 10, lip: 4),
    );
  }
}
