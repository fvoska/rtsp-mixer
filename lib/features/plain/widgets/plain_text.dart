import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';

/// A style that owes nothing to its surroundings, so what is measured is what
/// is drawn.
TextStyle plainText(
  double size, {
  required Color color,
  FontWeight weight = FontWeight.w600,
  double height = 1.25,
  String family = AppTypography.ui,
}) =>
    TextStyle(
      inherit: false,
      fontFamily: family,
      fontWeight: weight,
      fontSize: size,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
      textBaseline: TextBaseline.alphabetic,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color,
    );

/// Measures text the way [Text] will draw it here.
@immutable
class PlainMeasure {
  const PlainMeasure({required this.scaler, required this.bold});

  PlainMeasure.of(BuildContext context)
      : scaler = MediaQuery.textScalerOf(context),
        bold = MediaQuery.boldTextOf(context);

  final TextScaler scaler;
  final bool bold;

  ({Size size, bool cut}) call(
    String text,
    TextStyle style, {
    double width = double.infinity,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: bold ? style.copyWith(fontWeight: FontWeight.bold) : style,
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: maxLines,
    )..layout(maxWidth: math.max(0, width));
    try {
      return (
        size: painter.size,
        cut: painter.didExceedMaxLines,
      );
    } finally {
      painter.dispose();
    }
  }

  /// Width of the longest piece between spaces, which is what must fit for no
  /// word to break. The text engine's own minimum also breaks before "…".
  double longestWord(String text, TextStyle style) => text
      .split(' ')
      .fold(0, (most, word) => math.max(most, call(word, style).size.width));

  /// [style], smaller if a word would not fit [width], but not below [least]
  /// of its size.
  TextStyle fitWords(String text, TextStyle style, double width,
      {double least = 0.05}) {
    final word = longestWord(text, style);
    if (word <= width || word <= 0) return style;
    // A little less than fits, so rounding cannot push a letter out.
    return style.copyWith(
        fontSize: style.fontSize! * math.max(least, width / word * 0.99));
  }

  @override
  bool operator ==(Object other) =>
      other is PlainMeasure && scaler == other.scaler && bold == other.bold;

  @override
  int get hashCode => Object.hash(scaler, bold);
}
