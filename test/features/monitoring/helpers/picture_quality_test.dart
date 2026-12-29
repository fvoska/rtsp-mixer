import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/monitoring/helpers/picture_quality.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';

CameraAudioState _room(String? heardFrom) => CameraAudioState(
      cameraId: 'a',
      cameraName: 'Nursery',
      activeQuality: 'low',
      activeStreamUrl: heardFrom,
      availableQualities: const {'low': 'home/low', 'high': 'home/high'},
      remoteQualities: const {'low': 'vpn/low', 'high': 'vpn/high'},
      overrideQualities: const {'low': 'own/any', 'high': 'own/any'},
    );

void main() {
  test('the ladder goes from best to smallest, whatever order it came in', () {
    expect(qualityLadder(['low', 'high', 'medium']), ['high', 'medium', 'low']);
    expect(qualityLadder(['low', 'package']), ['package', 'low']);
    expect(qualityLadder(const []), isEmpty);
  });

  test('the picture comes from where the sound is heard', () {
    expect(pictureUrl(_room('home/low'), 'high'), 'home/high');
    expect(pictureUrl(_room('vpn/low'), 'high'), 'vpn/high');
    expect(pictureUrl(_room('own/any'), 'high'), 'own/any');
    expect(pictureUrl(_room(null), 'high'), isNull);
  });

  test('without a stream of that quality it is the one that is heard', () {
    expect(pictureUrl(_room('home/low'), 'medium'), 'home/low');
    expect(pictureUrl(_room('somewhere/else'), 'high'), 'somewhere/else');
  });

  test('knows when a room is heard from outside', () {
    expect(isHeardFromOutside(_room('home/low')), isFalse);
    expect(isHeardFromOutside(_room('vpn/low')), isTrue);
    expect(isHeardFromOutside(_room(null)), isFalse);
  });

  test('says qualities the way people do', () {
    expect(qualityWord('high'), 'High');
    expect(qualityWord(' '), 'Standard');
  });
}
