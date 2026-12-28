import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_channel.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_key.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_menu.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';

import '../../support/logging.dart';
import 'plain_harness.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// What was really painted, read back pixel by pixel.
class _Screen {
  _Screen(this.width, this.height, this.bytes);

  final int width, height;
  final ByteData bytes;

  static Future<_Screen> of(WidgetTester tester) async {
    late _Screen screen;
    await tester.runAsync(() async {
      final view = tester.binding.renderViews.single;
      // ignore: invalid_use_of_protected_member
      final layer = view.debugLayer! as OffsetLayer;
      final image = await layer.toImage(view.paintBounds);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      screen = _Screen(image.width, image.height, bytes!);
      image.dispose();
    });
    return screen;
  }

  Color at(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(255, bytes.getUint8(i), bytes.getUint8(i + 1),
        bytes.getUint8(i + 2));
  }

  /// Every colour right around [box], within [area].
  Set<Color> around(Rect box, Size area) {
    final l = math.max(0, box.left.floor() - 2);
    final t = math.max(0, box.top.floor() - 2);
    final r = math.min(area.width.floor() - 1, box.right.ceil() + 1);
    final b = math.min(area.height.floor() - 1, box.bottom.ceil() + 1);
    return {
      for (var x = l; x <= r; x++) ...[at(x, t), at(x, b)],
      for (var y = t; y <= b; y++) ...[at(l, y), at(r, y)],
    };
  }
}

Rect _place(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

void main() {
  installAppLoggerTestIsolation();
  setUpAll(loadPlainFonts);

  const shapes = [
    (form: ChannelForm.strip, size: Size(195, 600)),
    (form: ChannelForm.strip, size: Size(100, 340)),
    (form: ChannelForm.row, size: Size(390, 260)),
    (form: ChannelForm.slim, size: Size(390, 104)),
  ];

  for (final MapEntry(key: themeName, value: theme) in plainThemes.entries) {
    testWidgets('$themeName: every state reads on what is behind it',
        (tester) async {
      useLargeSurface(tester);
      var checked = 0;
      for (final shape in shapes) {
        for (final MapEntry(key: name, value: state) in roomStates.entries) {
          for (final open in [false, true]) {
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(framed(
              camera: state.camera,
              saver: state.saver,
              form: shape.form,
              size: shape.size,
              theme: theme,
            ));
            if (open) {
              await tester
                  .tap(find.bySemanticsLabel('More options for Nursery'));
              await tester.pumpAndSettle();
            }
            final screen = await _Screen.of(tester);
            final menu = find.byType(PlainMenu);
            void check(String what, Color ink, Finder part, double least) {
              final place = _place(tester.renderObject<RenderBox>(part));
              final onMenu =
                  find.ancestor(of: part, matching: menu).evaluate();
              if (open &&
                  onMenu.isEmpty &&
                  _place(tester.renderObject(menu)).overlaps(place)) {
                return;
              }
              checked++;
              final worst = screen
                  .around(place, shape.size)
                  .map((behind) => _contrast(ink, behind))
                  .reduce(math.min);
              expect(worst, greaterThanOrEqualTo(least),
                  reason: '$themeName ${shape.form.name} ${shape.size} $name '
                      'menu=$open: "$what"');
            }

            Finder inside(Type type) => find.descendant(
                of: find.byType(PlainChannel), matching: find.byType(type));
            for (final e in inside(RichText).evaluate().toList()) {
              final text = (e.widget as RichText).text;
              check(text.toPlainText(), text.style!.color!,
                  find.byWidget(e.widget), 4.5);
            }
            for (final e in inside(PlainGlyphView).evaluate().toList()) {
              final glyph = e.widget as PlainGlyphView;
              final drawing = find.descendant(
                  of: find.byWidget(glyph), matching: find.byType(CustomPaint));
              check(glyph.glyph.name, glyph.color, drawing, 4.5);
            }
          }
        }
      }
      // Name, words, volume and both keys, in every state of every shape.
      expect(checked, greaterThan(shapes.length * roomStates.length * 5));
    });
  }

  testWidgets('muted, trouble and calm differ without any colour',
      (tester) async {
    useLargeSurface(tester);
    final seen = <String, String>{};
    for (final MapEntry(key: name, value: state) in roomStates.entries) {
      if (name == 'idle') continue;
      await tester.pumpWidget(framed(
          camera: state.camera,
          saver: state.saver,
          form: ChannelForm.slim,
          size: const Size(390, 104)));
      final says = tester
          .widgetList<Text>(find.descendant(
              of: find.byType(PlainChannel), matching: find.byType(Text)))
          .map((t) => t.data)
          .join('|');
      expect(seen.containsKey(says), isFalse,
          reason: '"$name" and "${seen[says]}" both say "$says"');
      seen[says] = name;
    }
  });
}
