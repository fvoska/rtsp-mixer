import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/features/monitoring/services/wifi_watch.dart';

import '../../../support/logging.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installAppLoggerTestIsolation();
  const channel = MethodChannel('test/wifi');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  void hears(Object? Function() answer) => messenger
      .setMockMethodCallHandler(channel, (_) async => answer());
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  Map<String, int> wifi(int rssi, int frequency) =>
      {'rssi': rssi, 'frequency': frequency, 'speed': 433};

  test('notes a move and a real change, not every tremble', () async {
    final watch = WifiWatch(channel: channel, isAndroid: true);
    expect(watch.words, 'WiFi unknown');
    for (final (rssi, frequency) in [
      (-60, 5180), (-63, 5180), (-57, 5180), (-69, 5180), // small steps
      (-71, 5180), // 11 dB from what was noted
      (-70, 2437), // another access point
      (-70, 2437),
    ]) {
      hears(() => wifi(rssi, frequency));
      await watch.look();
    }
    expect(AppLogger.instance.lines.where((l) => l.contains('[WIFI]')),
        hasLength(3));
    expect(watch.words, 'WiFi -70 dBm at 2437 MHz, 433 Mbit/s');
  });

  test('no WiFi, nonsense and failures are no trouble', () async {
    final watch = WifiWatch(channel: channel, isAndroid: true);
    for (final answer in <Object? Function()>[
      () => wifi(-60, 5180),
      () => null,
      () => {'rssi': 'x'},
      () => throw PlatformException(code: 'x'),
    ]) {
      hears(answer);
      await watch.look();
    }
    expect(watch.words, 'WiFi unknown');
    await WifiWatch(channel: channel, isAndroid: false).look();
  });
}
