import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/oklch.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/sessions/widgets/name_tag.dart';
import 'package:rtsp_mixer/features/sessions/widgets/tape_colors.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_palette.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// The seven, and own colours of every hue from the darkest to the palest.
final _plastics = [
  ...ToyPlastic.values,
  for (var hue = 0.0; hue < 360; hue += 30)
    for (final (saturation, value) in const [
      (1.0, 0.42),
      (0.6, 0.6),
      (1.0, 1.0),
      (0.18, 1.0),
    ])
      ToyPlastic.own(HSVColor.fromAHSV(1, hue, saturation, value).toColor()),
];

final _themes = {
  ToyMode.day: ToyTheme.day,
  ToyMode.night: ToyTheme.night,
  ToyMode.oled: ToyTheme.nightOled,
};

void main() {
  test('on OLED no colour goes dark, glares or turns into the grey of a lost '
      'room', () {
    const label = Color(0xFF1F1A17);
    final lost = ChannelPalette.of(ToyPlastic.tomato, ToyMode.oled, gone: true);
    for (final plastic in _plastics) {
      final fill = tapeFill(plastic, ToyMode.oled);
      expect(_contrast(fill, label), greaterThan(1.5), reason: '$plastic');
      expect(fill.computeLuminance(), lessThan(0.5), reason: '$plastic');
      expect(Oklch.of(fill).c, greaterThan(Oklch.of(lost.light).c + 0.015),
          reason: '$plastic');
    }
  });

  testWidgets('every tag can be read and seen, on every card', (tester) async {
    for (final MapEntry(key: mode, value: theme) in _themes.entries) {
      for (final plastic in _plastics) {
        late List<Color> grounds;
        await tester.pumpWidget(Theme(
          data: theme,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: Builder(builder: (context) {
              grounds = [
                TapeColors.of(context, const []).label,
                context.toy.display,
                ToyColors.yellow,
              ];
              return Column(children: [
                for (final on in grounds)
                  NameTag('Nursery', plastic: plastic, on: on),
              ]);
            })),
          ),
        ));
        for (final (i, on) in grounds.indexed) {
          final tag = find.byType(NameTag).at(i);
          final face = tester
              .widgetList<DecoratedBox>(
                  find.descendant(of: tag, matching: find.byType(DecoratedBox)))
              .last
              .decoration as BoxDecoration;
          final ink = tester
              .widget<Text>(find.descendant(of: tag, matching: find.byType(Text)))
              .style!
              .color!;
          final why = '$plastic, $mode, on $on';
          expect(_contrast(ink, face.color!), greaterThanOrEqualTo(4.5),
              reason: why);
          final rim = (face.border! as Border).top.color;
          expect(
            colorDistance(face.color!, on) >= 0.08 ||
                colorDistance(rim, on) >= 0.08,
            isTrue,
            reason: why,
          );
        }
      }
    }
  });
}
