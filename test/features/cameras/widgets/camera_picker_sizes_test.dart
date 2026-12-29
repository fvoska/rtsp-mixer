import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/cameras/models/camera_sort.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/widgets/add_camera_menu.dart';
import 'package:rtsp_mixer/features/cameras/widgets/picker_button.dart';
import 'package:rtsp_mixer/features/cameras/widgets/room_row.dart';

import 'picker_harness.dart';

const _sizes = [
  Size(320, 480),
  Size(360, 640),
  Size(390, 844),
  Size(800, 360),
  Size(600, 900),
  Size(1280, 800),
];

const _long = 'The very long name of the big kid room on the second floor, '
    'Donaudampfschifffahrtsgesellschaft';

List<ProtectCamera> _rooms(int n) => [
      for (var i = 0; i < n; i++)
        switch (i % 5) {
          0 => consoleCamera('c$i', 'Room $i'),
          1 => addressCamera('c$i', _long),
          2 => consoleCamera('c$i', 'Front door $i', rtsp: false),
          3 => phoneCamera('c$i', '寝室 😴 \uD83D $i'),
          _ => consoleCamera('c$i', '   ', state: 'DISCONNECTED'),
        },
    ];

void main() {
  final themes = <String, (AppLook, ThemeData)>{
    'Playful': (AppLook.toy, ToyTheme.night),
    'Plain': (AppLook.plain, AppTheme.light),
  };

  for (final MapEntry(key: name, value: (look, theme)) in themes.entries) {
    for (final size in _sizes) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            '$name at ${size.width.round()}x${size.height.round()}, '
            'text x$scale', (tester) async {
          for (final n in [0, 1, 2, 12]) {
            for (final sort in [CameraSort.alphabetical, CameraSort.custom]) {
              await pumpPicker(tester,
                  look: look,
                  theme: theme,
                  size: size,
                  textScale: scale,
                  sort: sort,
                  cameras: _rooms(n));
              expect(tester.takeException(), isNull, reason: '$n $sort');
              for (final e in find.byType(StartButton).evaluate()) {
                final button = tester.getRect(find.byWidget(e.widget));
                expect(button.height, greaterThanOrEqualTo(60));
                expect(button.bottom, lessThanOrEqualTo(size.height - 68));
                // At least part of the list stays in view above it.
                expect(button.top, greaterThan(100));
              }
              for (final e in find.byType(AddCameraMenu).evaluate()) {
                final key = tester.getSize(find.byWidget(e.widget));
                expect(key.shortestSide, greaterThanOrEqualTo(48));
              }
              if (n == 0) {
                await tester.scrollUntilVisible(
                    find.text('Pair a spare phone'), 80,
                    scrollable: find.byType(Scrollable).first);
              } else {
                for (var i = 0; i < 60; i++) {
                  await tester.drag(find.byType(Scrollable).first,
                      const Offset(0, -150),
                      warnIfMissed: false);
                  await tester.pump();
                }
                await tester.pumpAndSettle();
                final last = tester.getRect(find.byType(RoomRow).last);
                final button = tester.getRect(find.byType(StartButton));
                expect(last.bottom, lessThanOrEqualTo(button.top));
              }
              expect(tester.takeException(), isNull, reason: '$n $sort');
            }
          }
        });
      }
    }

    for (final size in const [Size(320, 480), Size(800, 360)]) {
      testWidgets('$name dialogs and sheets at ${size.width}, big text',
          (tester) async {
        await pumpPicker(tester,
            look: look,
            theme: theme,
            size: size,
            textScale: 2,
            cameras: [
              consoleCamera('d', 'Front door', rtsp: false),
              addressCamera('w', _long),
            ]);
        Future<void> close() async {
          tester.state<NavigatorState>(find.byType(Navigator).last).pop();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        Future<void> open(Finder what) async {
          await tester.scrollUntilVisible(what, 60,
              scrollable: find.byType(Scrollable).first);
          await Scrollable.ensureVisible(tester.element(what), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(what);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await open(find.byTooltip('Sort cameras'));
        await tester.tap(find.text('A to Z').last);
        await tester.pumpAndSettle();
        await close();
        await open(find.byTooltip('Add camera'));
        await tester.tap(find.text('Add a camera'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 200);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await close();
        await open(find.text('Fix this'));
        await close();
        await open(find.byTooltip('Remove camera'));
        await close();
      });
    }
  }
}
