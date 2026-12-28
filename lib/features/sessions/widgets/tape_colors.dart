import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../../monitoring/models/session.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';

/// What one cassette is made of right now.
@immutable
class TapeColors {
  final Color body;
  final Color edge;

  /// Drawn around the body where that is too dark to see.
  final Color? outline;
  final Color stripe;
  final Color label;
  final Color ink;

  /// Words about a drop.
  final Color trouble;

  const TapeColors._({
    required this.body,
    required this.edge,
    required this.outline,
    required this.stripe,
    required this.label,
    required this.ink,
    required this.trouble,
  });

  factory TapeColors.of(BuildContext context, TapePlastics plastics) {
    final mode = ToyMode.of(context);
    final body = ChannelPalette.of(plastics.body, mode);
    final oled = mode == ToyMode.oled;
    return TapeColors._(
      body: body.base,
      edge: body.dark,
      outline: oled ? body.light : null,
      stripe: ChannelPalette.of(plastics.stripe, mode).light,
      label: switch (mode) {
        ToyMode.day => ToyColors.cream,
        ToyMode.night => const Color(0xFFE9DCBE),
        ToyMode.oled => const Color(0xFF1F1A17),
      },
      ink: oled ? ToyColors.cream : ToyColors.black,
      trouble: oled ? ToyColors.yellow : const Color(0xFF8F2618),
    );
  }
}

/// The plastic a session's cassette is moulded from, and the stripe on it.
@immutable
class TapePlastics {
  final ToyPlastic body;
  final ToyPlastic stripe;

  const TapePlastics(this.body, this.stripe);

  /// The rooms take turns, by calendar day: a tape keeps its colour when newer
  /// ones arrive.
  factory TapePlastics.of(Session session, Map<String, ChannelDress> dresses) {
    final rooms = [
      for (final (i, c) in session.cameras.indexed)
        (dresses[c.id] ?? ChannelDress.defaultFor(i)).plastic,
    ];
    final day = session.startedAt;
    final turn =
        DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay;
    final body = rooms.isEmpty
        ? ChannelDress.defaultFor(0).plastic
        : rooms[turn % rooms.length];
    final others = [
      ...rooms,
      ToyPlastic.sky,
      ToyPlastic.sunflower,
    ]
        // A pale stripe is lost on the label.
        .where((p) =>
            p != body && (p.color?.computeLuminance() ?? 0) < 0.55);
    return TapePlastics(body, others.first);
  }

  @override
  bool operator ==(Object other) =>
      other is TapePlastics && other.body == body && other.stripe == stripe;

  @override
  int get hashCode => Object.hash(body, stripe);
}
