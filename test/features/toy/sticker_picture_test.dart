import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/toy/helpers/placement.dart';
import 'package:rtsp_mixer/features/toy/helpers/sticker_picture.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/sticker_place_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/dress_option.dart';

/// Red on the left, blue on the right.
Uint8List _photo(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    p.x < width / 2 ? p.setRgb(220, 20, 20) : p.setRgb(20, 20, 220);
  }
  return img.encodeJpg(image);
}

void main() {
  testWidgets('a photo is opened no larger than needed', (tester) async {
    await tester.runAsync(() async {
      expect((await openPicture(_photo(4000, 1000)))!.width, 1600);
    });
  });

  testWidgets('the first stickers, square ones, can still be worn',
      (tester) async {
    final old = base64.encode(img.encodeJpg(img.Image(width: 112, height: 112)));
    expect(stickerPictureIn(old), old);
    expect(isCutSticker(old), isFalse);
    await tester.runAsync(() async {
      expect((await openSticker(old))!.width, 112);
    });
  });

  testWidgets('what is no picture is refused', (tester) async {
    await tester.runAsync(() async {
      expect(await openPicture(Uint8List.fromList([1, 2, 3])), isNull);
      expect(await openPicture(Uint8List(0)), isNull);
      expect(await openSticker('nonsense'), isNull);
      final huge = base64.encode(img.encodeJpg(img.Image(width: 900, height: 9)));
      expect(await openSticker(huge), isNull);
    });
    for (final raw in [null, 7, '', '%%%', base64.encode([1, 2, 3, 4])]) {
      expect(stickerPictureIn(raw), isNull);
    }
    expect(stickerPictureIn('A' * 30000), isNull);
  });

  test('takes the one place for a sticker', () {
    final data = base64.encode(img.encodeJpg(img.Image(width: 4, height: 4)));
    final dress = const ChannelDress(emoji: '🦊').copyWith(picture: data);
    expect((dress.emoji, dress.picture), (null, data));
    expect(ChannelDress.fromJson(jsonDecode(jsonEncode(dress.toJson()))), dress);
    expect(dress.copyWith(plastic: ToyPlastic.pink).picture, data);
    expect(dress.copyWith(emoji: '🐻').picture, isNull);
    expect(dress.copyWith(noSticker: true).picture, isNull);
  });

  test('the last picture is kept until another one takes its place', () {
    final one = base64.encode(img.encodeJpg(img.Image(width: 9, height: 9)));
    final two = base64.encode(img.encodeJpg(img.Image(width: 8, height: 8)));
    (String?, String?) pictures(ChannelDress d) => (d.picture, d.lastPicture);

    final dress = const ChannelDress().copyWith(picture: one);
    expect(pictures(dress), (one, null));
    final fox = dress.copyWith(emoji: '🦊');
    expect(pictures(fox), (null, one));
    expect(pictures(fox.copyWith(emoji: '🐻')), (null, one));
    expect(pictures(fox.copyWith(noSticker: true)), (null, one));
    expect(pictures(dress.copyWith(noSticker: true)), (null, one));
    expect(pictures(fox.copyWith(knob: ToyKnob.sun)), (null, one));

    expect(pictures(fox.copyWith(picture: one)), (one, null));
    expect(pictures(fox.copyWith(picture: two)), (two, one));
    final both = dress.copyWith(picture: two);
    expect(pictures(both), (two, one));
    expect(pictures(both.copyWith(picture: one)), (one, two));
    expect(pictures(both.copyWith(emoji: '🦊')), (null, two));

    for (final d in [dress, fox, both]) {
      expect(ChannelDress.fromJson(jsonDecode(jsonEncode(d.toJson()))), d);
    }
    expect(fox, isNot(const ChannelDress(emoji: '🦊')));
    expect(dress.toJson(), isNot(contains('lastPicture')));
    expect(ChannelDress.fromJson({'lastPicture': 'x y'}).lastPicture, isNull);
    expect(pictures(ChannelDress.fromJson({'picture': one, 'lastPicture': one})),
        (one, null));
  });

  group('place', () {
    test('is kept, and what is no place is the usual one', () {
      const spot = StickerSpot(x: -0.5, y: 0.25, scale: 2, turn: 1.5);
      const dress = ChannelDress(emoji: '🦊', spot: spot);
      expect(ChannelDress.fromJson(jsonDecode(jsonEncode(dress.toJson()))),
          dress);
      expect(dress.copyWith(emoji: '🐻').spot, spot, reason: 'the place stays');
      expect(const ChannelDress(emoji: '🦊').toJson(), isNot(contains('spot')));
      for (final raw in [
        null, 7, 'x', [], [1, 2, 3], [1, 2, 'a', 4], [null, 1, 1, 1], //
      ]) {
        expect(StickerSpot.fromJson(raw), StickerSpot.usual);
      }
      final far = StickerSpot.fromJson([99, -99, 1000, 700]);
      expect((far.x, far.y), (StickerSpot.reach, -StickerSpot.reach));
      expect(far.scale, StickerSpot.maxScale);
      expect(far.turn.abs(), lessThan(6.3));
    });

    test('zooming and turning keep what is under the fingers', () {
      const lies = Placement(at: Offset(0.4, -0.2), scale: 1.5, turn: 0.3);
      const finger = Offset(0.9, 0.1);
      final before = lies.inside(finger);
      final after = lies.changed(
          around: finger, scale: 2.2, turn: 1.1, least: 0.1, most: 9,
          reach: (_) => 99);
      expect((after.inside(finger) - before).distance, lessThan(1e-9));
      final odd = lies.changed(
          by: const Offset(double.nan, 0), least: 0.1, most: 9,
          reach: (_) => 1);
      expect(odd.at, lies.at);
    });

    testWidgets('by finger and sliders, back to the usual one, or not at all',
        (tester) async {
      final container = ProviderContainer(overrides: [
        storageProvider.overrideWithValue(StorageService.inMemory()),
      ]);
      addTearDown(container.dispose);
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ToyTheme.night,
          home: const DressUpScreen(cameraId: 'a', index: 0),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      final tile = find.byWidgetPredicate((w) =>
          w is DressOption && w.label == 'Move, size and turn the sticker');
      expect(tile, findsNothing, reason: 'there is no sticker yet');
      container.read(channelDressProvider.notifier)
          .setDress('a', const ChannelDress(emoji: '🦊'));
      await tester.pump();
      StickerSpot spot() => container.read(channelDressProvider)['a']!.spot;

      Future<void> open() async {
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      Future<void> done(String button) async {
        await tester.ensureVisible(find.text(button));
        await tester.tap(find.text(button));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      await open();
      final stage = find.bySemanticsLabel('The sticker on the speaker');
      final unit = tester.getSize(stage).width / 3;
      await tester.dragFrom(
          tester.getCenter(stage), Offset(-0.74 * unit, -0.74 * unit));
      await tester.pump();
      final one = await tester
          .startGesture(tester.getCenter(stage) - const Offset(30, 0));
      final two = await tester
          .startGesture(tester.getCenter(stage) + const Offset(30, 0));
      for (var i = 0; i < 6; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await done('Stick it here');
      expect(spot().x, closeTo(0, 0.05));
      expect(spot().y, closeTo(0, 0.05));
      expect(spot().scale, greaterThan(1.3));
      expect(spot().turn, closeTo(StickerSpot.usual.turn, 1e-6));

      final moved = spot();
      await open();
      await tester.drag(find.byType(Slider).last, const Offset(80, 0));
      await tester.pump();
      Navigator.of(tester.element(stage)).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(spot(), moved, reason: 'left without sticking it on');

      await open();
      await tester.tap(find.text('Back to the usual place'));
      await done('Stick it here');
      expect(spot(), StickerSpot.usual);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('its page fits every screen', (tester) async {
      addTearDown(tester.view.reset);
      for (final size in const [
        Size(320, 480), Size(390, 844), Size(568, 320), Size(1280, 800), //
      ]) {
        for (final scale in [1.0, 2.0]) {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          await tester.pumpWidget(MaterialApp(
            theme: ToyTheme.day,
            home: MediaQuery(
              data: MediaQueryData(
                  size: size, textScaler: TextScaler.linear(scale)),
              child: const StickerPlaceScreen(dress: ChannelDress(emoji: '🦊')),
            ),
          ));
          expect(tester.takeException(), isNull, reason: '$size x$scale');
          await tester.ensureVisible(find.text('Stick it here'));
          expect(find.text('Stick it here').hitTestable(), findsOneWidget);
        }
      }
    });
  });
}
