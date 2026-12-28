import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/toy/helpers/sticker_picture.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/sticker_crop_screen.dart';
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
  group('crop', () {
    test('is always a square inside the picture', () {
      var crop = StickerCrop.start;
      expect(crop.of(400, 200), const Rect.fromLTWH(100, 0, 200, 200));
      for (final (to, dx, dy) in [
        (3.0, 0.0, 0.0), (null, 9.0, 9.0), (1.0, 0.0, 0.0), //
        (99.0, -50.0, 0.3), (double.nan, double.infinity, 0.0), (0.1, 0.0, 5.0),
      ]) {
        crop = crop.changed(400, 200, to: to, dx: dx, dy: dy);
        final r = crop.of(400, 200);
        expect(r.width, closeTo(r.height, 1e-6));
        expect(r.left >= -1e-6 && r.top >= -1e-6, isTrue);
        expect(r.right <= 400.000001 && r.bottom <= 200.000001, isTrue);
        expect(crop.zoom, inInclusiveRange(1, StickerCrop.maxZoom));
      }
    });

    test('the picture follows the finger', () {
      final moved = StickerCrop.start.changed(400, 200, dx: 0.25);
      expect(moved.of(400, 200).left, 50);
    });
  });

  testWidgets('a cut sticker is small and shows the chosen part',
      (tester) async {
    await tester.runAsync(() async {
      final picture = (await openPicture(_photo(4000, 1000)))!;
      expect(picture.width, 1600, reason: 'no larger than needed');
      final right = await cutSticker(
          picture, Rect.fromLTWH(picture.width - 400, 0, 400, 400));
      expect(right!.length, lessThan(8000));
      final cut = img.decodeJpg(base64.decode(right))!;
      expect((cut.width, cut.height), (kStickerPixels, kStickerPixels));
      expect(cut.getPixel(56, 56).b, greaterThan(180));
      expect(await openSticker(right), isNotNull);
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
    expect(dress.copyWith(sticker: ToySticker.moon).picture, isNull);
  });

  testWidgets('from the gallery through the round frame onto the room',
      (tester) async {
    Uint8List? chosen = _photo(400, 200);
    final container = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(StorageService.inMemory()),
      stickerSourceProvider.overrideWithValue(() async => chosen),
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
    final option = find.byWidgetPredicate(
        (w) => w is DressOption && w.label == 'Picture sticker');
    // Reading and writing pictures takes real time.
    Future<void> wait() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.ensureVisible(option);
    await tester.tap(option);
    await wait();
    expect(find.byType(StickerCropScreen), findsOneWidget);
    // All the way to its right end.
    await tester.drag(
        find.bySemanticsLabel('Your picture under a round frame'),
        const Offset(-300, 0));
    await tester.pump();
    await tester.tap(find.text('Use as sticker'));
    await wait();
    expect(find.byType(StickerCropScreen), findsNothing);
    final worn = container.read(channelDressProvider)['a']!.picture!;
    final cut = img.decodeJpg(base64.decode(worn))!;
    expect(cut.getPixel(20, 56).b, greaterThan(180));

    chosen = Uint8List.fromList([0, 1, 2]);
    await tester.ensureVisible(option);
    await tester.tap(option);
    await wait();
    expect(find.text('That picture could not be opened.'), findsOneWidget);
    expect(container.read(channelDressProvider)['a']!.picture, worn);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the crop page fits every screen', (tester) async {
    late ui.Image picture;
    await tester.runAsync(() async {
      picture = (await openPicture(_photo(300, 400)))!;
    });
    for (final size in const [
      Size(320, 480), Size(390, 844), Size(844, 390), Size(1280, 800), //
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
            child: StickerCropScreen(picture: picture),
          ),
        ));
        expect(tester.takeException(), isNull, reason: '$size x$scale');
      }
    }
    addTearDown(tester.view.reset);
  });
}
