import 'package:flutter/material.dart';

import '../../../core/theme/status_colors.dart';
import '../../toy/models/channel_mood.dart';

/// The colours of one plain channel in its present mood, all taken from the
/// app's theme.
typedef PlainPalette = ({
  Color paper,

  /// Stripes over [paper] while the room is muted.
  Color? hatch,
  Color ink,
  Color muted,

  /// Hairlines, tick marks, empty tracks.
  Color line,

  /// Sound below the trigger.
  Color quiet,
  Color accent,
  Color onAccent,
  Color warning,

  /// The menu.
  Color sheet,
  Color header,
  Color headerInk,

  /// Volume, and the cap that sets it.
  Color fill,
  Color cap,
  Color capInk,
});

PlainPalette plainPalette(ThemeData theme, ChannelMood mood) {
  final scheme = theme.colorScheme;
  final paper = theme.brightness == Brightness.dark
      ? theme.scaffoldBackgroundColor
      : scheme.surface;
  final ink = scheme.onSurface, muted = scheme.onSurfaceVariant;
  final off = mood.muted || mood.isGone;
  final header = switch (mood.state) {
    ChannelState.connecting ||
    ChannelState.reconnecting =>
      theme.statusColors.reconnecting,
    ChannelState.silent || ChannelState.lost => theme.statusColors.offline,
    ChannelState.live => mood.muted ? ink : paper,
  };
  return (
    paper: paper,
    hatch: mood.isHushed ? scheme.surfaceContainerHighest : null,
    ink: ink,
    muted: muted,
    line: scheme.outlineVariant,
    quiet: Color.lerp(paper, muted, 0.5) ?? muted,
    accent: scheme.primary,
    onAccent: scheme.onPrimary,
    warning: theme.statusColors.warning,
    sheet: scheme.surfaceContainerHigh,
    header: header,
    headerInk: header == paper ? ink : paper,
    fill: off ? muted : scheme.primary,
    cap: off ? muted : ink,
    capInk: paper,
  );
}
