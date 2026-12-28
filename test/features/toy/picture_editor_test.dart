import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/toy/helpers/background_remover.dart';
import 'package:rtsp_mixer/features/toy/helpers/cover_picture.dart';
import 'package:rtsp_mixer/features/toy/helpers/dress_preview.dart';
import 'package:rtsp_mixer/features/toy/helpers/sticker_picture.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';
import 'package:rtsp_mixer/features/toy/screens/picture_editor_screen.dart';
import 'package:rtsp_mixer/features/toy/screens/dress_up_screen.dart';
import 'package:rtsp_mixer/features/toy/widgets/dress_option.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';

/// A red ball on white, or on nothing.
Uint8List _ball({bool onNothing = false, bool noisy = false}) {
  final random = math.Random(3);
  final image = img.Image(width: 200, height: 160, numChannels: 4);
  for (final p in image) {
    final inside = math.sqrt(math.pow(p.x - 100, 2) + math.pow(p.y - 80, 2)) < 50;
    if (inside) {
      p.setRgba(210, 40, 30, 255);
    } else if (onNothing) {
      p.setRgba(0, 0, 0, 0);
    } else if (noisy) {
      p.setRgba(random.nextInt(256), random.nextInt(256), random.nextInt(256),
          255);
    } else {
      final shade = 236 + random.nextInt(12);
      p.setRgba(shade, shade, shade, 255);
    }
  }
  return img.encodePng(image);
}

const _noPhone = BackgroundRemover(isAndroid: false);

/// Colour at a place of a cover, 0..1 from its left and top.
Future<List<int>> _at(ui.Image image, double x, double y) async {
  final data = (await image.toByteData())!;
  final i = ((y * image.height).floor() * image.width +
          (x * image.width).floor()) *
      4;
  return [for (var c = 0; c < 4; c++) data.getUint8(i + c)];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> ballCover() async {
    final picture = (await openPicture(_ball(onNothing: true)))!;
    return (await packCover((canvas) {
      canvas.scale(1 / 200);
      canvas.translate(0, 20);
      paintCut(canvas, picture);
    }))!;
  }

  testWidgets('a cover is small and keeps its colours and its holes',
      (tester) async {
    await tester.runAsync(() async {
      final data = await ballCover();
      expect(data.length, lessThan(30000));
      expect(coverIn(data), data);
      final opened = (await openCover(data))!;
      expect((opened.width, opened.height), (kCoverPixels, kCoverPixels));
      final [r, g, b, a] = await _at(opened, 0.5, 0.5);
      expect((r > 180, g < 80, b < 80, a), (true, true, true, 255));
      expect((await _at(opened, 0.02, 0.02))[3], 0);
      // No dark rim: just inside the edge it is as red as in the middle.
      expect((await _at(opened, 0.5, 0.27))[0], greaterThan(170));

      final small = smallerCover(data)!;
      expect(small.length, lessThan(data.length * 0.6));
      final again = (await openCover(small))!;
      expect((await _at(again, 0.5, 0.5))[0], greaterThan(170));
      expect((await _at(again, 0.02, 0.02))[3], 0);
    });
  });

  testWidgets('what is no cover is refused', (tester) async {
    await tester.runAsync(() async {
      final data = await ballCover();
      final jpeg = data.split('.').first;
      final bomb = base64.encode(
          ZLibEncoder().convert(Uint8List(kCoverPixels * kCoverPixels * 40)));
      final odd = base64.encode(ZLibEncoder().convert(Uint8List(333)));
      for (final raw in [
        null, 7, '', '.', 'x.y', jpeg, '$jpeg.', '$jpeg.$bomb', '$jpeg.$odd', //
        'AAAA.${data.split('.').last}', 'A' * 100000,
      ]) {
        expect(coverIn(raw), isNull);
      }
      // As a cover should be, but its picture has another size.
      final other = base64.encode(img.encodeJpg(img.Image(width: 900, height: 9)));
      expect(await openCover('$other.${data.split('.').last}'), isNull);
    });
  });

  test('takes the place of the thing in the speaker, and gives it back', () {
    const dress = ChannelDress(muffler: ToyMuffler.duck);
    final own = dress.copyWith(cover: 'x');
    expect((own.cover, own.copyWith(knob: ToyKnob.sun).cover), ('x', 'x'));
    expect(own.copyWith(muffler: ToyMuffler.teddy).cover, isNull);
    expect(own, isNot(dress));
    expect(ChannelDress.fromJson({'cover': 'x'}).cover, isNull);
    expect(ChannelDress.fromJson({'muffler': 'cork'}).muffler, ToyMuffler.sock,
        reason: 'there used to be one');
  });

  test('chance leaves own pictures alone', () {
    final random = math.Random(1);
    const mine = ChannelDress(picture: 'p', cover: 'c');
    ChannelDress? before;
    for (var i = 0; i < 100; i++) {
      final next = surpriseDress(
        current: mine,
        previous: before,
        taken: i.isEven
            ? const {}
            : {
                for (final p in ToyPlastic.values)
                  if (p != mine.plastic) p,
              },
        random: random,
      );
      expect((next.picture, next.cover), ('p', 'c'));
      expect(next, isNot(mine));
      before = next;
    }
  });

  group('a plain background', () {
    Future<ui.Image?> find(Uint8List file) async =>
        _noPhone.find((await openPicture(file))!);

    testWidgets('is found around what is in front', (tester) async {
      await tester.runAsync(() async {
        final mask = (await find(_ball()))!;
        expect((await _at(mask, 0.5, 0.5))[3], 255);
        expect((await _at(mask, 0.05, 0.05))[3], 0);
        expect((await _at(mask, 0.95, 0.9))[3], 0);
      });
    });

    testWidgets('leaves alone what is only a little like it', (tester) async {
      await tester.runAsync(() async {
        // A cream ball before a pale blue wall that gets lighter downwards.
        final image = img.Image(width: 200, height: 160);
        for (final p in image) {
          final inside = math.pow(p.x - 100, 2) + math.pow(p.y - 80, 2) < 2500;
          final light = 190 + p.y ~/ 5;
          inside
              ? p.setRgb(247, 235, 221)
              : p.setRgb(light, light + 15, light + 19);
        }
        final mask = (await find(img.encodePng(image)))!;
        expect((await _at(mask, 0.5, 0.5))[3], 255);
        expect((await _at(mask, 0.5, 0.75))[3], 255);
        expect((await _at(mask, 0.05, 0.05))[3], 0);
        expect((await _at(mask, 0.5, 0.97))[3], 0);
      });
    });

    testWidgets('is not made up where there is none', (tester) async {
      await tester.runAsync(() async {
        expect(await find(_ball(noisy: true)), isNull);
        expect(
            await find(img.encodePng(img.Image(width: 40, height: 40))), isNull);
      });
    });
  });

  group('the phone', () {
    const channel = MethodChannel('test/cutout');
    const phone = BackgroundRemover(channel: channel, isAndroid: true);
    void answer(Future<Object?> Function(Map<Object?, Object?> asked) reply) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              channel, (call) => reply(call.arguments as Map<Object?, Object?>));
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
    }

    testWidgets('is asked first', (tester) async {
      await tester.runAsync(() async {
        answer((asked) async {
          final (w, h) = (asked['width']! as int, asked['height']! as int);
          expect((asked['rgba']! as Uint8List).length, w * h * 4);
          // The left half is in front.
          return Uint8List.fromList(
              [for (var i = 0; i < w * h; i++) i % w < w / 2 ? 255 : 0]);
        });
        final mask =
            (await phone.find((await openPicture(_ball(noisy: true)))!))!;
        expect((await _at(mask, 0.2, 0.5))[3], 255);
        expect((await _at(mask, 0.8, 0.5))[3], 0);
      });
    });

    testWidgets('may fail or talk nonsense', (tester) async {
      await tester.runAsync(() async {
        final picture = (await openPicture(_ball()))!;
        for (final reply in <Future<Object?> Function(Map<Object?, Object?>)>[
          (_) async => throw PlatformException(code: 'cutout'),
          (_) async => Uint8List(3),
          (_) async => null,
          (asked) async => Uint8List(
              (asked['width']! as int) * (asked['height']! as int)),
        ]) {
          answer(reply);
          expect(await phone.find(picture), isNotNull,
              reason: 'the plain background is still found');
        }
      });
    });
  });

  test('covers go smaller in codes, or stay behind when there are many', () {
    String cover(int seed, int side) {
      final random = math.Random(seed);
      final image = img.Image(width: side, height: side);
      for (final p in image) {
        p.setRgb(random.nextInt(256), random.nextInt(256), random.nextInt(256));
      }
      final alpha = base64.encode(
          ZLibEncoder().convert(Uint8List(side * side ~/ 2)..fillRange(0, 99, 255)));
      return '${base64.encode(img.encodeJpg(image, quality: 40))}.$alpha';
    }

    SettingsBundle bundle(int rooms, {bool sticker = false}) => SettingsBundle(
          settings: const AppSettings(),
          dresses: {
            for (var i = 0; i < rooms; i++)
              'c$i': ChannelDress(
                  knob: ToyKnob.star,
                  picture: sticker ? cover(i + 50, 160) : null,
                  cover: cover(i, 224)),
          },
        );
    expect(coverIn(cover(1, 224)), isNotNull);

    SettingsBundle read(List<String> codes) {
      final collector = BundleCollector();
      SettingsBundle? got;
      for (final code in codes) {
        got = collector.add(code) ?? got;
      }
      return got!;
    }

    final one = BundleCodes.forScreen(bundle(1));
    expect(one.leftOut, isFalse);
    final dress = read(one.codes).dresses['c0']!;
    expect(dress.cover!.length, lessThan(cover(0, 224).length));

    final both = BundleCodes.forScreen(bundle(1, sticker: true));
    final worn = read(both.codes).dresses['c0']!;
    expect(worn.picture!.length, lessThan(cover(50, 160).length));
    expect(both.leftOut, worn.cover == null);

    final many = BundleCodes.forScreen(bundle(12));
    expect(many.leftOut, isTrue);
    expect(many.codes.length, lessThan(6));
    final left = read(many.codes).dresses['c3']!;
    expect((left.cover, left.knob), (null, ToyKnob.star));

    expect(SettingsBundle.tryParse(bundle(12).toFile())!.dresses['c5']!.cover,
        isNotNull, reason: 'a file has them all');
  });

  group('editor', () {
    late ProviderContainer container;
    late Uint8List chosen;

    Future<void> wait(WidgetTester tester, [int times = 10]) async {
      for (var i = 0; i < times; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> open(WidgetTester tester,
        {String option = 'Your own picture when muted'}) async {
      container = ProviderContainer(overrides: [
        storageProvider.overrideWithValue(StorageService.inMemory()),
        stickerSourceProvider.overrideWithValue(() async => chosen),
        backgroundRemoverProvider.overrideWithValue(_noPhone),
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
      final tile = find
          .byWidgetPredicate((w) => w is DressOption && w.label == option);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await wait(tester);
      expect(find.byType(PictureEditorScreen), findsOneWidget);
    }

    late final stage = find.bySemanticsLabel('Your picture on the speaker');

    Future<ui.Image> use(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Use when muted'));
      await tester.tap(find.text('Use when muted'));
      await wait(tester);
      expect(find.byType(PictureEditorScreen), findsNothing);
      final worn = container.read(channelDressProvider)['a']!;
      late ui.Image cover;
      await tester
          .runAsync(() async => cover = (await openCover(worn.cover!))!);
      return cover;
    }

    Future<int> alpha(WidgetTester tester, ui.Image cover, double x, double y)
        async {
      late int a;
      await tester.runAsync(() async => a = (await _at(cover, x, y))[3]);
      return a;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    }

    testWidgets('as it is, with what was see-through', (tester) async {
      chosen = _ball(onNothing: true);
      await open(tester);
      final cover = await use(tester);
      expect(await alpha(tester, cover, 0.5, 0.5), 255);
      expect(await alpha(tester, cover, 0.1, 0.1), 0);
      // The ball itself fills the speaker, not the empty picture around it.
      expect(await alpha(tester, cover, 0.5, 0.1), 255);
      await close(tester);
    });

    testWidgets('a photo as it is stays whole; without background it does not',
        (tester) async {
      chosen = _ball();
      await open(tester);
      final whole = await use(tester);
      expect(await alpha(tester, whole, 0.1, 0.2), 255);
      await close(tester);

      await open(tester);
      await tester.tap(find.text('Cut out'));
      await wait(tester);
      final cut = await use(tester);
      expect(await alpha(tester, cut, 0.5, 0.5), 255);
      expect(await alpha(tester, cut, 0.1, 0.1), 0);
      await close(tester);
    });

    testWidgets('round, without gaps at the sides', (tester) async {
      chosen = _ball();
      await open(tester);
      await tester.tap(find.text('Round'));
      await wait(tester);
      final round = await use(tester);
      expect(await alpha(tester, round, 0.5, 0.08), 255);
      expect(await alpha(tester, round, 0.08, 0.5), 255);
      expect(await alpha(tester, round, 0.12, 0.12), 0);
      await close(tester);
    });

    testWidgets('makes a sticker with a white rim, without background',
        (tester) async {
      chosen = _ball();
      await open(tester, option: 'Picture sticker');
      await tester.tap(find.text('Cut out'));
      await wait(tester);
      await tester.ensureVisible(find.text('Use as sticker'));
      await tester.tap(find.text('Use as sticker'));
      await wait(tester);
      final worn = container.read(channelDressProvider)['a']!;
      expect((worn.cover, worn.emoji), (null, null));
      expect(isCutSticker(worn.picture!), isTrue);
      expect(worn.picture!.length, lessThan(14000));
      expect(ChannelDress.fromJson(jsonDecode(jsonEncode(worn.toJson()))), worn);
      await tester.runAsync(() async {
        final sticker = (await openSticker(worn.picture!))!;
        expect(sticker.width, kStickerPixels);
        final middle = await _at(sticker, 0.5, 0.5);
        expect((middle[0] > 170, middle[1] < 90, middle[3]), (true, true, 255));
        // The ball ends 0.98 from the middle of a stage that ends at 1.12.
        final rim = await _at(sticker, 0.5 - 1.005 / 2 / kCoverReach, 0.5);
        expect(rim[3], greaterThan(200), reason: 'the rim is there');
        expect(rim[1], greaterThan(190), reason: 'and white, not red');
        expect((await _at(sticker, 0.05, 0.05))[3], 0);
      });
      await close(tester);
    });

    testWidgets('rubbing out, undoing and bringing back', (tester) async {
      chosen = _ball();
      await open(tester);
      final middle = tester.getCenter(stage);
      await tester.tap(find.byTooltip('Rub out'));
      await tester.pump();
      await tester.dragFrom(middle - const Offset(60, 0), const Offset(120, 0));
      await tester.pump();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.dragFrom(
          middle + const Offset(-60, 60), const Offset(120, 0));
      await tester.pump();
      await tester.tap(find.byTooltip('Bring back'));
      await tester.pump();
      await tester.tapAt(middle + const Offset(0, 60));
      await tester.pump(const Duration(milliseconds: 400));
      final side = tester.getSize(stage).width;
      final cover = await use(tester);
      expect(await alpha(tester, cover, 0.5, 0.5), 0, reason: 'a tap is a dot');
      expect(await alpha(tester, cover, 0.5 - 50 / side, 0.5), 255,
          reason: 'undone');
      expect(await alpha(tester, cover, 0.5 - 50 / side, 0.5 + 60 / side), 0);
      expect(await alpha(tester, cover, 0.5, 0.5 + 60 / side), 255,
          reason: 'brought back');
      await close(tester);
    });

    testWidgets('one finger moves, two zoom, also while rubbing out',
        (tester) async {
      chosen = _ball();
      await open(tester);
      final middle = tester.getCenter(stage);
      await tester.dragFrom(middle, const Offset(0, 312));
      await tester.pump();
      await tester.tap(find.text('Use when muted'));
      await wait(tester);
      expect(find.text('Nothing is left of the picture.'), findsOneWidget,
          reason: 'moved out of sight');
      await tester.dragFrom(middle, const Offset(0, -312));
      await tester.pump();

      await tester.tap(find.byTooltip('Rub out'));
      await tester.pump();
      final one = await tester.startGesture(middle - const Offset(30, 0));
      final two = await tester.startGesture(middle + const Offset(30, 0));
      for (var i = 0; i < 6; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await tester.pump();
      expect(
          tester
              .widget<IconButton>(find.ancestor(
                  of: find.byIcon(Icons.undo_rounded),
                  matching: find.byType(IconButton)))
              .onPressed,
          isNull,
          reason: 'zooming left no stroke');
      final cover = await use(tester);
      expect(await alpha(tester, cover, 0.5, 0.02), 255, reason: 'larger');
      await close(tester);
    });

    testWidgets('says when no background is found', (tester) async {
      chosen = _ball(noisy: true);
      await open(tester);
      await tester.tap(find.text('Cut out'));
      await wait(tester);
      expect(find.textContaining('No clear background found'), findsOneWidget);
      expect(find.text('Rub out what should not be there.'), findsOneWidget);
      await close(tester);
    });

    testWidgets('fits every screen', (tester) async {
      late ui.Image picture;
      await tester
          .runAsync(() async => picture = (await openPicture(_ball()))!);
      addTearDown(tester.view.reset);
      for (final size in const [
        Size(320, 480), Size(390, 844), Size(568, 320), Size(844, 390), //
        Size(1280, 800),
      ]) {
        for (final scale in [1.0, 2.0]) {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          await tester.pumpWidget(ProviderScope(
            child: MaterialApp(
              theme: ToyTheme.day,
              home: MediaQuery(
                data: MediaQueryData(
                    size: size, textScaler: TextScaler.linear(scale)),
                child: PictureEditorScreen(
                    picture: picture,
                    dress: const ChannelDress(),
                    use: PictureUse.values[scale.round() - 1]),
              ),
            ),
          ));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$size x$scale');
          final use = find.byType(FilledButton);
          await tester.ensureVisible(use);
          expect(use.hitTestable(), findsOneWidget,
              reason: '$size x$scale');
        }
      }
    });
  });
}
