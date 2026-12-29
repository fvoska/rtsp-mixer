import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/toy/models/channel_dress.dart';
import 'package:rtsp_mixer/features/toy/models/channel_mood.dart';
import 'package:rtsp_mixer/features/toy/providers/channel_dress_provider.dart';

CameraAudioState _cam({
  CameraConnectionStatus status = CameraConnectionStatus.playing,
  double level = 0,
  bool muted = false,
  double silence = 0,
  BatteryStatus? battery,
}) =>
    CameraAudioState(
      cameraId: 'c',
      cameraName: 'Nursery',
      connectionStatus: status,
      audioLevel: level,
      isMuted: muted,
      silenceDuration: silence,
      hostBattery: battery,
    );

void main() {
  group('mood', () {
    String words(CameraAudioState c, {bool saver = false}) =>
        ChannelMood.of(c, batterySaver: saver).words;

    test('a muted room nobody measures is not called quiet', () {
      final m = ChannelMood.of(_cam(level: 0.95).copyWith(isMuted: true),
          batterySaver: true);
      expect(m.words, 'Meter resting');
      expect(m.shortWords, 'Muted');
    });

    test('volume 0 is said, because the meter goes on moving', () {
      final m = ChannelMood.of(_cam(level: 0.95).copyWith(volume: 0));
      expect((m.words, m.shortWords), ('Volume is at 0', 'Volume 0'));
      expect(m.muted, isFalse);
    });

    test('says what is going on in every state', () {
      expect(words(_cam()), 'Quiet');
      expect(words(_cam(level: 0.4)), 'Some noise');
      expect(words(_cam(level: 0.9)), 'Loud');
      expect(words(_cam(level: 0.9, muted: true)), 'Room is loud');
      expect(words(_cam(level: 0.4, muted: true)), 'Room: some noise');
      expect(words(_cam(silence: 42)), 'No sound for 42s');
      expect(words(_cam(silence: 330)), 'No sound for 5m');
      expect(words(_cam(silence: 3600)), 'No sound for 1h');
      expect(words(_cam(silence: 3725)), 'No sound for 1h 2m');
      expect(words(_cam(status: CameraConnectionStatus.connecting)),
          'Connecting…');
      expect(words(_cam(status: CameraConnectionStatus.reconnecting)),
          'Reconnecting…');
      expect(words(_cam(status: CameraConnectionStatus.error)),
          'Camera unreachable');
      expect(words(_cam(level: 0.9), saver: true), 'Live, meter resting');
      expect(
          words(_cam(battery: const BatteryStatus(percent: 18, plugged: false))),
          'Phone at 18%. Plug it in.');
    });

    test('a lost room stays grey even when muted', () {
      final m = ChannelMood.of(
          _cam(status: CameraConnectionStatus.error, muted: true));
      expect(m.isGone, isTrue);
      expect(m.isHushed, isFalse);
      expect(m.muted, isTrue);
    });

    test('broken numbers read as quiet', () {
      for (final bad in [double.nan, double.infinity, -3.0]) {
        final m = ChannelMood.of(_cam(level: bad));
        expect(m.level.isFinite, isTrue);
        expect(m.sound, SoundWord.quiet);
      }
      expect(soundWord(0.9, double.nan), SoundWord.loud);
      expect(soundWord(1, 1), SoundWord.loud);
    });

    test('the trigger decides what counts as noise', () {
      expect(soundWord(0.3, 0.5), SoundWord.quiet);
      expect(soundWord(0.3, 0.1), SoundWord.someNoise);
    });
  });

  group('dress', () {
    test('the first seven rooms all differ', () {
      final plastics = {
        for (var i = 0; i < 7; i++) ChannelDress.defaultFor(i).plastic
      };
      expect(plastics, hasLength(7));
      expect(ChannelDress.defaultFor(7).plastic,
          ChannelDress.defaultFor(0).plastic);
    });

    test('a colour of one\'s own is kept, but never a grey one', () {
      for (final code in ['#3a7bd5', '#ffe000', '#e9dcbe', '#7a1030']) {
        final own = ToyPlastic.parse(code);
        expect(own.name, code);
        expect(ToyPlastic.parse(own.name), own);
      }
      for (final code in [
        '#000000', '#ffffff', '#808080', '#545b5c', '#c5c9c6', '#101418', //
      ]) {
        final own = ToyPlastic.parse(code);
        final c = own.color!;
        final parts = [c.r, c.g, c.b]..sort();
        expect(parts.last - parts.first, greaterThan(0.16), reason: code);
        expect(parts.last, greaterThan(0.4), reason: code);
        expect(ToyPlastic.parse(own.name), own, reason: 'stays as it is');
      }
      for (final odd in [null, 7, '', '#12', '#gggggg', 'neon']) {
        expect(ToyPlastic.parse(odd), ToyPlastic.tomato);
      }
      expect(ToyPlastic.parse('cream').name, '#e9dcbe',
          reason: 'rooms that wore it keep it');
      final dress = ChannelDress(plastic: ToyPlastic.parse('#3a7bd5'));
      expect(ChannelDress.fromJson(jsonDecode(jsonEncode(dress.toJson()))),
          dress);
    });

    test('round-trips, and a part from the future keeps the rest', () {
      const d = ChannelDress(
        plastic: ToyPlastic.pink,
        speaker: ToySpeaker.sun,
        knob: ToyKnob.car,
        emoji: '🌙',
        muffler: ToyMuffler.mitten,
      );
      expect(ChannelDress.fromJson(d.toJson()), d);
      final odd = ChannelDress.fromJson({...d.toJson(), 'knob': 'rocket'});
      expect(odd, d.copyWith(knob: ToyKnob.block));
      expect(ChannelDress.fromJson('x'), const ChannelDress());
    });

    test('is remembered per camera, and an early choice keeps the others',
        () async {
      final storage = StorageService.inMemory();
      await storage.write(
        ChannelDressNotifier.storageKey,
        jsonEncode({
          'a': const ChannelDress(plastic: ToyPlastic.leaf).toJson(),
          'b': const ChannelDress(plastic: ToyPlastic.sky).toJson(),
        }),
      );
      ProviderContainer open() {
        final c = ProviderContainer(
          overrides: [storageProvider.overrideWithValue(storage)],
        );
        addTearDown(c.dispose);
        return c;
      }

      open()
          .read(channelDressProvider.notifier)
          .setDress('a', const ChannelDress(plastic: ToyPlastic.pink));
      await pumpEventQueue();
      final next = open()..read(channelDressProvider);
      await pumpEventQueue();
      final dresses = next.read(channelDressProvider);
      expect(dresses['a']!.plastic, ToyPlastic.pink);
      expect(dresses['b']!.plastic, ToyPlastic.sky);
    });
  });

  group('emoji sticker', () {
    test('takes the last whole emoji and nothing else', () {
      for (final (text, emoji) in [
        ('🦊', '🦊'), ('a🦊', '🦊'), ('🦊🐻', '🐻'), ('👩🏽‍🚀', '👩🏽‍🚀'), //
        ('👨‍👩‍👧‍👦 ', '👨‍👩‍👧‍👦'), ('🇭🇷', '🇭🇷'), ('1️⃣', '1️⃣'), ('☀️', '☀️'),
        ('fox', null), ('7', null), ('', null), ('  ', null), ('\uD83E', null),
      ]) {
        expect(emojiIn(text), emoji, reason: text);
      }
      expect(emojiIn(null), isNull);
      expect(emojiIn(42), isNull);
      expect(emojiIn('🦊' * 500), isNull);
    });

    test('there is one place for a sticker', () {
      const fox = ChannelDress(emoji: '🦊');
      expect(fox.copyWith(plastic: ToyPlastic.pink).emoji, '🦊');
      expect(fox.copyWith(emoji: '🐻').emoji, '🐻');
      expect(fox.copyWith(noSticker: true), const ChannelDress());
    });

    test('a drawn sticker from before becomes the emoji of the same thing', () {
      for (final (name, emoji) in [
        ('moon', '🌙'), ('heart', '❤️'), ('wrench', '🔧'), //
        ('none', null), ('unicorn', null), (7, null),
      ]) {
        expect(ChannelDress.fromJson({'sticker': name}).emoji, emoji);
      }
      expect(ChannelDress.fromJson({'sticker': 'moon', 'emoji': '🦊'}).emoji,
          '🦊');
    });

    test('is stored, and rubbish in its place is no emoji', () {
      const fox = ChannelDress(emoji: '🦊');
      expect(ChannelDress.fromJson(fox.toJson()), fox);
      expect(fox, isNot(const ChannelDress()));
      expect(ChannelDress.fromJson({'emoji': 'x'}).emoji, isNull);
      expect(const ChannelDress().toJson(), isNot(contains('emoji')));
    });
  });
}
