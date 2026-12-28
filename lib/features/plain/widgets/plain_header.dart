import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_typography.dart';
import '../../toy/models/channel_contract.dart';
import '../models/plain_geometry.dart';
import '../models/plain_palette.dart';
import '../models/plain_words.dart';
import 'plain_text.dart';

/// Name and words of a channel, fitted to the room there is.
@immutable
class PlainHeaderPlan {
  const PlainHeaderPlan._({
    required this.nameSize,
    required this.words,
    required this.wordsSize,
    required this.wordsLines,
    required this.wordsWidth,
    required this.stress,
    required this.height,
    required this.reserve,
  });

  static const _gap = 3.0, _margin = 10.0, _between = 12.0, _pill = 10.0;

  /// Words may be drawn this much smaller before shorter ones are preferred.
  static const _leastWords = 0.85;

  /// A name may shrink this far before a word in it is broken.
  static const _leastName = 0.7;

  final double nameSize;
  final String words;
  final double wordsSize;
  final int wordsLines;
  final double wordsWidth;
  final PlainStress stress;

  /// What a standing header needs, and the most it needs in any state.
  final double height;
  final double reserve;

  static TextStyle nameStyle(double size, Color color) => plainText(size,
      color: color, height: 1.2, family: AppTypography.display);
  static TextStyle wordsStyle(double size, Color color) =>
      plainText(size, color: color);

  /// [words] holds the best wording first, then shorter ones.
  factory PlainHeaderPlan.fit(
    ChannelForm form,
    Size size, {
    required String name,
    required List<String> words,
    required PlainStress stress,
    required PlainMeasure measure,
  }) {
    const black = Color(0xFF000000);
    final standing = form == ChannelForm.strip || form == ChannelForm.radio;
    final w = size.width.isFinite ? size.width : 0.0;
    var title = nameStyle(
        !standing
            ? 19
            : form == ChannelForm.radio || w > 260
                ? 24
                : w < 150
                    ? 17
                    : 19,
        black);
    // Two lines of words are fine where they do not cost the fader anything.
    final lines = standing && size.height >= 420 ? 2 : 1;

    final all = math.max(
        0.0, standing ? w - 2 * (w < 150 ? 12 : 18) : w - 20 - 56);
    final beside = _between + (stress == PlainStress.none ? 0 : 2 * _pill);
    final room = standing
        ? all
        : math.max(0.0,
            all - beside - math.min(measure(name, title).size.width, all / 2));

    final full = wordsStyle(16, black);
    var chosen = words.last, style = full;
    for (final candidate in words) {
      final needs = lines == 1
          ? measure(candidate, full).size.width
          : measure.longestWord(candidate, full);
      final shrink = needs <= room ? 1.0 : room / needs * 0.99;
      style = full.copyWith(fontSize: math.max(1, 16 * shrink));
      chosen = candidate;
      if (shrink >= _leastWords &&
          !measure(candidate, style, width: room, maxLines: lines).cut) {
        break;
      }
    }
    final fitted = measure(chosen, style, width: room, maxLines: lines);
    final wordsWidth = math.min(room, fitted.size.width.ceilToDouble());

    var nameHeight = 0.0;
    if (standing) {
      title = measure.fitWords(name, title, all, least: _leastName);
      nameHeight = measure(name, title, width: all, maxLines: 2).size.height;
    } else {
      final left = all - beside - wordsWidth;
      final needs = measure(name, title).size.width;
      if (needs > left) {
        title = title.copyWith(
            fontSize: 19 * (left / needs * 0.99).clamp(_leastName, 1.0));
      }
    }
    final around = 2 * _margin + nameHeight + _gap;
    return PlainHeaderPlan._(
      nameSize: title.fontSize!,
      words: chosen,
      wordsSize: style.fontSize!,
      wordsLines: lines,
      wordsWidth: wordsWidth,
      stress: stress,
      height:
          standing ? around + fitted.size.height : PlainGeometry.lyingHeader,
      reserve: around + lines * measure('Loud', full).size.height,
    );
  }
}

/// The band at the start of a channel. Trouble and muting colour it.
class PlainHeader extends StatelessWidget {
  const PlainHeader({
    super.key,
    required this.name,
    required this.plan,
    required this.geometry,
    required this.palette,
  });

  final String name;
  final PlainHeaderPlan plan;
  final PlainGeometry geometry;
  final PlainPalette palette;

  @override
  Widget build(BuildContext context) {
    final c = palette;
    final title = Text(
      name,
      maxLines: geometry.standing ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: PlainHeaderPlan.nameStyle(plan.nameSize, c.headerInk),
    );
    Text words(Color color) => Text(
          plan.words,
          maxLines: plan.wordsLines,
          style: PlainHeaderPlan.wordsStyle(plan.wordsSize, color),
        );

    if (geometry.standing) {
      final color = c.header != c.paper
          ? c.headerInk
          : switch (plan.stress) {
              PlainStress.battery => c.warning,
              PlainStress.loud => c.accent,
              PlainStress.none => c.muted,
            };
      return _band(
        padding: EdgeInsets.symmetric(horizontal: geometry.pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            const SizedBox(height: PlainHeaderPlan._gap),
            words(color),
          ],
        ),
      );
    }

    final battery = plan.stress == PlainStress.battery;
    return _band(
      padding: const EdgeInsets.only(left: 20, right: 56),
      child: Row(
        children: [
          Expanded(child: title),
          const SizedBox(width: PlainHeaderPlan._between),
          // A plate under words that want a look.
          if (plan.stress != PlainStress.none)
            Container(
              constraints: BoxConstraints(
                  maxWidth: plan.wordsWidth + 2 * PlainHeaderPlan._pill),
              padding: const EdgeInsets.symmetric(
                  horizontal: PlainHeaderPlan._pill, vertical: 4),
              decoration: BoxDecoration(
                color: battery ? c.warning : c.accent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: words(battery ? c.paper : c.onAccent),
            )
          else
            SizedBox(
              width: plan.wordsWidth,
              child: words(c.headerInk),
            ),
        ],
      ),
    );
  }

  /// Centred, and clipped rather than overflowing in a box that is too small.
  Widget _band({required EdgeInsets padding, required Widget child}) {
    final width = math.max(geometry.header.width, padding.horizontal + 60);
    return ClipRect(
      child: ColoredBox(
        color: palette.header == palette.paper
            ? const Color(0x00000000)
            : palette.header,
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: width,
          maxWidth: width,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
