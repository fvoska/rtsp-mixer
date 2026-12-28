import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import '../models/channel_contract.dart';
import '../models/channel_geometry.dart';
import '../models/channel_mood.dart';
import '../models/channel_palette.dart';

/// A style that owes nothing to its surroundings, so what is measured is what
/// is drawn.
TextStyle toyText(
  double size, {
  required Color color,
  double height = 1.2,
  FontWeight weight = FontWeight.w800,
}) =>
    TextStyle(
      inherit: false,
      fontFamily: ToyTheme.family,
      fontWeight: weight,
      fontSize: size,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
      textBaseline: TextBaseline.alphabetic,
      color: color,
    );

typedef ToyTextBox = ({double height, double longestWord, bool cut});

/// How much room [text] takes at [width].
ToyTextBox measureToyText(
  String text,
  TextStyle style, {
  required TextScaler scaler,
  required double width,
  required int maxLines,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: maxLines,
  );
  try {
    // Without a limit first: a word that is broken no longer counts as one.
    painter.layout();
    final longestWord = painter.minIntrinsicWidth;
    painter.layout(maxWidth: width.isFinite && width > 0 ? width : 0);
    return (
      height: painter.height,
      longestWord: longestWord,
      cut: painter.didExceedMaxLines,
    );
  } finally {
    painter.dispose();
  }
}

/// A camera's name as it can be drawn and read out: never empty, on one line,
/// and without the broken half of an emoji, which text layout refuses.
String toyRoomName(String raw) {
  final runes = [
    for (final r in raw.runes) r >= 0xD800 && r <= 0xDFFF ? 0xFFFD : r,
  ];
  final name =
      String.fromCharCodes(runes).replaceAll(RegExp(r'\s+'), ' ').trim();
  return name.isEmpty ? 'Room' : name;
}

/// Name and words of a channel, fitted to the room there is.
@immutable
class ChannelLabelPlan {
  const ChannelLabelPlan._({
    required this.nameSize,
    required this.nameLines,
    required this.words,
    required this.wordsSize,
    required this.wordsLines,
    required this.namePadding,
    required this.wordsPadding,
    required this.beside,
    required this.gap,
    required this.height,
  });

  final double nameSize;
  final int nameLines;
  final String words;
  final double wordsSize;
  final int wordsLines;
  final EdgeInsets namePadding;

  /// Of the yellow label the words stand on when something is wrong.
  final EdgeInsets wordsPadding;

  /// The words stand next to the name instead of under it.
  final bool beside;
  final double gap;

  /// What name, gap and words need together.
  final double height;

  /// [nameLines] is the most the name may take.
  factory ChannelLabelPlan.fit(
    ChannelGeometry geometry, {
    required String name,
    required ChannelMood mood,
    required TextScaler scaler,
    int? nameLines,
  }) {
    final tight = geometry.tight, width = geometry.text.width;
    final alarm = mood.isAlarm, slim = geometry.form == ChannelForm.slim;
    final beside = slim && _fitsBeside(width, scaler), low = slim && !beside;
    final (nameSize, calmSize, gap, wordsLines) = switch (geometry.form) {
      ChannelForm.strip when tight => (14.0, 14.0, 6.0, 3),
      ChannelForm.strip => (name.length > 13 ? 16.0 : 18.0, 16.0, 6.0, 3),
      ChannelForm.radio => (24.0, 19.0, 8.0, 2),
      ChannelForm.row => (17.0, 15.0, 5.0, 2),
      ChannelForm.slim when beside => (15.0, 14.0, 9.0, 1),
      ChannelForm.slim => (14.0, 13.0, 1.0, 1),
    };
    final alarmSize = low ? 12.0 : 14.0;
    final namePadding = low
        ? const EdgeInsets.fromLTRB(7, 2, 7, 3)
        : const EdgeInsets.fromLTRB(9, 5, 9, 6);
    final padding = !alarm
        ? EdgeInsets.zero
        : low
            ? const EdgeInsets.fromLTRB(7, 1, 7, 2)
            : tight
                ? const EdgeInsets.fromLTRB(6, 4, 6, 5)
                : const EdgeInsets.fromLTRB(9, 4, 9, 5);
    final lines = nameLines ?? (geometry.standing ? 2 : 1);
    final wordsRoom = width - padding.horizontal;

    /// Measures at [size], or smaller when a single word needs that.
    (double, ToyTextBox) measure(
      String text,
      double size, {
      required double height,
      required double room,
      required int maxLines,
    }) {
      ToyTextBox at(double size) => measureToyText(
            text,
            toyText(size, color: ToyColors.black, height: height),
            scaler: scaler,
            width: room,
            maxLines: maxLines,
          );
      final first = at(size);
      if (beside || first.longestWord <= room || room <= 0) return (size, first);
      // Below three quarters a long word is broken instead.
      final smaller =
          size * (room / (first.longestWord + 1)).clamp(0.75, 1.0);
      return (smaller, at(smaller));
    }

    (double, ToyTextBox) say(String words) => measure(
          words,
          alarm ? alarmSize : calmSize,
          height: alarm ? 1.25 : 1.2,
          room: wordsRoom,
          maxLines: wordsLines,
        );
    var words = slim ? mood.shortWords : mood.words;
    var (wordsSize, box) = say(words);
    if (box.cut || wordsSize < (alarm ? alarmSize : calmSize)) {
      words = mood.shortWords;
      (wordsSize, box) = say(words);
    }
    final (fittedName, nameBox) = measure(
      name,
      nameSize,
      height: 1.12,
      room: width - namePadding.horizontal,
      maxLines: lines,
    );
    return ChannelLabelPlan._(
      nameSize: fittedName,
      nameLines: lines,
      words: words,
      wordsSize: wordsSize,
      wordsLines: wordsLines,
      namePadding: namePadding,
      wordsPadding: padding,
      beside: beside,
      gap: gap,
      height: nameBox.height +
          namePadding.vertical +
          gap +
          box.height +
          padding.vertical,
    );
  }

  /// Whether a slim channel has room for name and words side by side. Decided
  /// by its longest words, so that the label does not jump with every sound.
  static bool _fitsBeside(double width, TextScaler scaler) {
    const longest = ChannelMood(state: ChannelState.reconnecting);
    final words = measureToyText(
      longest.shortWords,
      toyText(14, color: ToyColors.black),
      scaler: scaler,
      width: width,
      maxLines: 1,
    ).longestWord;
    return width - words - 9 >= scaler.scale(84);
  }
}

/// The room's name on its embossed label, and what is going on under it.
class ToyChannelLabel extends StatelessWidget {
  const ToyChannelLabel({
    super.key,
    required this.geometry,
    required this.palette,
    required this.plan,
    required this.name,
    required this.alarm,
  });

  final ChannelGeometry geometry;
  final ChannelPalette palette;
  final ChannelLabelPlan plan;
  final String name;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final room = geometry.text;
    final tag = Transform.rotate(
      angle: (name.length.isOdd ? -1.3 : 1.1) * 3.1415927 / 180,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: ToyColors.black,
          borderRadius: BorderRadius.all(Radius.circular(5)),
        ),
        child: Padding(
          padding: plan.namePadding,
          child: Text(
            name,
            maxLines: plan.nameLines,
            overflow: TextOverflow.ellipsis,
            textAlign: _align,
            style: toyText(plan.nameSize, color: ToyColors.cream, height: 1.12),
          ),
        ),
      ),
    );
    Widget words = Text(
      plan.words,
      maxLines: plan.wordsLines,
      overflow: TextOverflow.ellipsis,
      textAlign: _align,
      style: toyText(
        plan.wordsSize,
        color: alarm ? ToyColors.black : palette.ink,
        height: alarm ? 1.25 : 1.2,
      ),
    );
    if (alarm) {
      words = DecoratedBox(
        decoration: const BoxDecoration(
          color: ToyColors.yellow,
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
        child: Padding(
          padding: plan.wordsPadding,
          child: words,
        ),
      );
    }

    if (plan.beside) {
      return Row(
        children: [
          Flexible(child: tag),
          SizedBox(width: plan.gap),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.width * 0.6),
            child: FittedBox(fit: BoxFit.scaleDown, child: words),
          ),
        ],
      );
    }
    final middle = geometry.form == ChannelForm.strip;
    // Shrinks as a last resort: very large text on a very short channel.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: middle
          ? Alignment.topCenter
          : geometry.form == ChannelForm.slim
              ? Alignment.centerLeft
              : Alignment.topLeft,
      child: SizedBox(
        width: room.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              middle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [tag, SizedBox(height: plan.gap), words],
        ),
      ),
    );
  }

  TextAlign get _align => geometry.form == ChannelForm.strip
      ? TextAlign.center
      : TextAlign.start;
}
