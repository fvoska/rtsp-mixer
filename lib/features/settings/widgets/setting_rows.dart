import 'package:flutter/material.dart';

/// A setting with a few answers side by side, and what the chosen one means.
class SettingChoice<T extends Object> extends StatelessWidget {
  const SettingChoice({
    super.key,
    required this.title,
    required this.explanation,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String explanation;
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SettingBlock(
        title: title,
        explanation: explanation,
        control: SegmentedButton<T>(
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          segments: [
            for (final MapEntry(:key, :value) in options.entries)
              ButtonSegment(value: key, label: Text(value)),
          ],
          selected: {value},
          onSelectionChanged: (s) {
            if (s.isNotEmpty) onChanged(s.first);
          },
        ),
      );
}

/// A setting on a slider, with its [reading] beside the title.
class SettingAmount extends StatelessWidget {
  const SettingAmount({
    super.key,
    required this.title,
    required this.reading,
    this.explanation,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.onChangeEnd,
  });

  final String title;
  final String reading;
  final String? explanation;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) => SettingBlock(
        title: title,
        reading: reading,
        explanation: explanation,
        control: Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: reading,
          semanticFormatterCallback: (_) => reading,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      );
}

/// Title, what it means, and below them the [control].
class SettingBlock extends StatelessWidget {
  const SettingBlock({
    super.key,
    required this.title,
    required this.control,
    this.explanation,
    this.reading,
  });

  final String title;
  final String? reading;
  final String? explanation;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final tile = ListTileTheme.of(context);
    return Padding(
      padding: (tile.contentPadding ?? EdgeInsets.zero)
          .add(const EdgeInsets.symmetric(vertical: 12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Flexible(child: Text(title, style: tile.titleTextStyle)),
              if (reading case final reading?)
                Flexible(
                  child: Text(reading,
                      textAlign: TextAlign.end, style: tile.titleTextStyle),
                ),
            ],
          ),
          if (explanation case final explanation?)
            Text(explanation, style: tile.subtitleTextStyle),
          const SizedBox(height: 10),
          control,
        ],
      ),
    );
  }
}
