import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/widgets/look_page.dart';
import '../../monitoring/models/output_loss.dart';
import '../helpers/on_android.dart';
import '../widgets/setting_rows.dart';

/// Settings: how the rooms are played, and when one counts as loud.
class ListeningSettingsScreen extends ConsumerWidget {
  const ListeningSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return LookPage(
      title: 'Listening',
      children: [
        LookGroup(
          children: [
            SettingAmount(
              title: 'Activity trigger',
              reading: '${(settings.levelThreshold * 100).round()}%',
              explanation: _levelLabel(settings.levelThreshold),
              value: settings.levelThreshold
                  .clamp(kMinLevelThreshold, kMaxLevelThreshold),
              min: kMinLevelThreshold,
              max: kMaxLevelThreshold,
              divisions: 18,
              onChanged: notifier.setLevelThreshold,
            ),
            if (onAndroid)
              SettingChoice<OutputLoss>(
                title: 'When headphones or the car disconnect',
                explanation: switch (settings.outputLoss) {
                  OutputLoss.keepPlaying =>
                    'The rooms go on playing from the phone, at the volume '
                        'the phone itself is set to.',
                  OutputLoss.goQuiet =>
                    'Every room is muted until you press play. Roomtone keeps '
                        'listening and still tells you when a room drops.',
                },
                options: const {
                  OutputLoss.keepPlaying: 'Keep playing',
                  OutputLoss.goQuiet: 'Go quiet',
                },
                value: settings.outputLoss,
                onChanged: notifier.setOutputLoss,
              ),
            if (onAndroid)
              SwitchListTile(
                title: const Text('Warn when the phone is turned down'),
                subtitle: const Text(
                    'When its media volume is below 20% while listening.'),
                value: settings.warnLowVolume,
                onChanged: notifier.setWarnLowVolume,
              ),
            SwitchListTile(
              title: const Text('Battery saver'),
              subtitle: Text(settings.batterySaverMode
                  ? 'Meters and stream details are off, and pictures on Auto are low quality. The audio streaming and auto-reconnect keep running.'
                  : 'Turns the meters off and keeps pictures on Auto at low '
                      'quality, so the phone does less at night.'),
              value: settings.batterySaverMode,
              onChanged: notifier.setBatterySaverMode,
            ),
          ],
        ),
        LookGroup(
          title: 'Stream',
          note: 'Changing any of these reconnects the rooms that are playing.',
          children: [
            SettingChoice<StreamMode>(
              title: 'Stream mode',
              explanation: settings.streamMode == StreamMode.realtime
                  ? 'Realtime — lowest delay. Plays straight through WiFi '
                      'jitter and quietly speeds up to stay at the live edge.'
                  : 'Buffered — holds '
                      '${_delayLabel(settings.bufferedDelaySeconds)} of audio '
                      'so a flaky WiFi never interrupts; always that far '
                      'behind live.',
              options: const {
                StreamMode.realtime: 'Realtime',
                StreamMode.buffered: 'Buffered',
              },
              value: settings.streamMode,
              onChanged: notifier.setStreamMode,
            ),
            if (settings.streamMode == StreamMode.buffered)
              SettingAmount(
                title: 'Buffer delay',
                reading: _delayLabel(settings.bufferedDelaySeconds),
                explanation: settings.bufferedDelaySeconds >= 8
                    ? 'Gaps of up to '
                        '${_delayLabel(settings.bufferedDelaySeconds)} are '
                        'not heard. You hear everything that much later.'
                    : 'How far behind live the rooms play, and the longest '
                        'gap you do not hear. Weak WiFi can have gaps of '
                        '7 s.',
                value: settings.bufferedDelaySeconds,
                min: kMinBufferedDelaySeconds,
                max: kMaxBufferedDelaySeconds,
                // 0.5 s steps from 0.5 s to 10 s.
                divisions: 19,
                onChanged: (v) =>
                    notifier.setBufferedDelaySeconds((v * 2).round() / 2.0),
              ),
            SettingAmount(
              title: 'Audio buffer',
              reading: '${(settings.audioBufferSeconds * 1000).round()} ms',
              explanation: settings.audioBufferSeconds <= 0.2
                  ? 'Low latency. Choose more if the sound crackles.'
                  : settings.audioBufferSeconds <= 0.5
                      ? 'Balanced. Choose more if the sound crackles.'
                      : 'Smooth, and a little later than live.',
              value: settings.audioBufferSeconds,
              min: 0.1,
              max: 1.0,
              divisions: 9,
              onChanged: (v) =>
                  notifier.setAudioBufferSeconds((v * 100).round() / 100.0),
            ),
            SwitchListTile(
              title: const Text('Use plain RTSP'),
              subtitle: Text(settings.useRtsp
                  ? 'Not encrypted (port 7447). Less work for the phone, may '
                      'reduce crackling.'
                  : 'Encrypted RTSPS with SRTP (port 7441).'),
              value: settings.useRtsp,
              onChanged: notifier.setUseRtsp,
            ),
          ],
        ),
      ],
    );
  }

  String _delayLabel(double seconds) => '${seconds.toStringAsFixed(1)} s';

  /// The threshold is a fraction of the level meter, which measures sound
  /// relative to the room's own quiet level, so the copy talks about how far
  /// above quiet a room lights up, not about absolute loudness.
  String _levelLabel(double v) {
    if (v < 0.2) {
      return 'High sensitivity: a room lights up on small sounds above its '
          'quiet level.';
    }
    if (v < 0.4) {
      return 'Medium sensitivity: a room lights up on clear sounds like '
          'fussing or talking.';
    }
    // A cry can read as little as 0.7 where the meter has seen louder.
    if (v < 0.7) {
      return 'Low sensitivity: a room lights up only on loud sounds like '
          'crying.';
    }
    return 'Very low sensitivity: a room lights up only on its loudest sounds. '
        'Some crying may not be enough.';
  }
}
