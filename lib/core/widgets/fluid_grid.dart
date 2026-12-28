import 'dart:math' as math;

/// Lays out [count] items in as many columns as fit at `targetMax` per item,
/// without letting any item shrink below `floor`. Returns the resulting
/// column count and the per-item width.
({int cols, double itemWidth}) fluidGrid({
  required double available,
  required double targetMax,
  required double floor,
  required double spacing,
}) {
  if (available <= 0) return (cols: 1, itemWidth: math.max(0, available));
  int cols =
      math.max(1, ((available + spacing) / (targetMax + spacing)).ceil());
  double itemWidth = (available - (cols - 1) * spacing) / cols;
  // Don't let items collapse below the minimum usable width.
  while (cols > 1 && itemWidth < floor) {
    cols--;
    itemWidth = (available - (cols - 1) * spacing) / cols;
  }
  return (cols: cols, itemWidth: itemWidth);
}
