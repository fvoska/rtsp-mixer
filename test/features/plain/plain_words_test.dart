import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/plain/models/plain_words.dart';
import 'package:rtsp_mixer/features/toy/models/channel_mood.dart';

void main() {
  const live = ChannelState.live;

  group('sentence', () {
    test('says what is wrong and what happens next', () {
      expect(
        plainSentence(
            const ChannelMood(state: ChannelState.silent, silentFor: 42)),
        'Connected, but silent for 42 seconds. The stream may be broken.',
      );
      expect(
        plainSentence(const ChannelMood(state: ChannelState.lost)),
        'The camera did not answer. Roomtone keeps trying.',
      );
      expect(
        plainSentence(const ChannelMood(state: live, lowBattery: 18)),
        'Phone battery at 18% and not charging. Plug it in.',
      );
    });

    test('is left out when the header says it all', () {
      for (final mood in const [
        ChannelMood(state: live),
        ChannelMood(state: live, muted: true),
        ChannelMood(state: live, resting: true),
        ChannelMood(state: ChannelState.connecting),
        ChannelMood(state: ChannelState.reconnecting),
      ]) {
        expect(plainSentence(mood), isNull);
      }
    });

    test('counts a long silence in minutes and hours', () {
      String silent(int seconds) => plainSentence(
          ChannelMood(state: ChannelState.silent, silentFor: seconds))!;
      expect(silent(119), contains('for 119 seconds.'));
      expect(silent(120), contains('for 2 minutes.'));
      expect(silent(7199), contains('for 119 minutes.'));
      expect(silent(7200), contains('for 2 hours.'));
    });
  });

  group('words', () {
    test('start with the shared wording', () {
      for (final state in ChannelState.values) {
        final mood = ChannelMood(state: state, silentFor: 42);
        expect(plainWords(mood).first, mood.words);
      }
      const saving = ChannelMood(state: live, resting: true);
      expect(plainWords(saving).first, 'Live, meter resting');
      const empty = ChannelMood(state: live, lowBattery: 18);
      expect(plainWords(empty).first, 'Phone at 18%. Plug it in.');
    });

    test('muted is said in words, with how the room is', () {
      expect(
        plainWords(const ChannelMood(
            state: live, muted: true, sound: SoundWord.someNoise)),
        ['Muted, some noise', 'Muted'],
      );
      // While the meter rests nobody knows how loud the room is.
      expect(
        plainWords(const ChannelMood(state: live, muted: true, resting: true)),
        ['Muted, meter resting', 'Muted'],
      );
      expect(
        plainWords(
            const ChannelMood(state: live, muted: true, lowBattery: 9)).first,
        'Muted, phone at 9%',
      );
    });

    test('a lost room is lost, muted or not', () {
      const mood = ChannelMood(state: ChannelState.lost, muted: true);
      expect(plainWords(mood).first, 'Camera unreachable');
    });

    test('get short next to the sentence', () {
      String beside(ChannelMood mood) => plainWords(mood, explained: true).first;
      expect(
          beside(const ChannelMood(state: ChannelState.silent, silentFor: 42)),
          'No sound');
      expect(beside(const ChannelMood(state: ChannelState.lost)), 'Unreachable');
      expect(
          beside(const ChannelMood(
              state: live, lowBattery: 18, sound: SoundWord.loud)),
          'Loud');
      expect(
          beside(const ChannelMood(state: live, lowBattery: 18, muted: true)),
          'Muted, quiet');
      expect(
          beside(const ChannelMood(state: live, lowBattery: 18, resting: true)),
          'Live, meter resting');
    });
  });

  test('loud rooms and low batteries stand out, unless muted or explained', () {
    const loud = SoundWord.loud;
    expect(plainStress(const ChannelMood(state: live, sound: loud)),
        PlainStress.loud);
    expect(plainStress(const ChannelMood(state: live, sound: loud, muted: true)),
        PlainStress.none);
    const empty = ChannelMood(state: live, sound: loud, lowBattery: 18);
    expect(plainStress(empty), PlainStress.battery);
    expect(plainStress(empty, explained: true), PlainStress.loud);
    expect(plainStress(const ChannelMood(state: live)), PlainStress.none);
    expect(plainStress(const ChannelMood(state: ChannelState.lost)),
        PlainStress.none);
  });

  test('a room name is one clean line, never empty', () {
    expect(plainRoomName('  Big\nkid \t room '), 'Big kid room');
    expect(plainRoomName(''), 'Room');
    expect(plainRoomName('  '), 'Room');
    // Half an emoji, as a cut-off name may end in.
    expect(plainRoomName('Den \uD83D'), 'Den \uFFFD');
    expect(plainRoomName('Den 🐻'), 'Den 🐻');
  });
}
