---
phase: quick-261228-cif
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - lib/features/monitoring/providers/audio_player_provider.dart
  - lib/features/monitoring/providers/session_history_provider.dart
  - lib/features/monitoring/models/session.dart
  - lib/features/monitoring/services/audio_handler.dart
  - lib/features/monitoring/services/pcm_level_tap.dart
  - lib/features/monitoring/helpers/pcm_level.dart
  - lib/features/monitoring/helpers/audio_level_meter.dart
  - lib/core/services/foreground_service.dart
  - lib/core/providers/settings_provider.dart
  - lib/features/cameras/helpers/camera_sort.dart
  - lib/features/cameras/widgets/camera_sort_sheet.dart
  - lib/features/monitoring/screens/monitoring_screen.dart
  - CLAUDE.md
autonomous: true
must_haves:
  truths:
    - "Adding a camera to a live session shows its card at once, in the connecting state, even while another add is still connecting"
    - "Removing or stopping while a camera is still connecting leaves no orphan player, alert or reconnect loop behind"
    - "A level poll that overlaps an add, a removal or a status change never overwrites it"
    - "The meter delivers its first real reading about 1.6 s after its stream opens, not 12 s"
    - "Both notifications list exactly the cameras in the session after every add and remove"
    - "The camera picker can be ordered custom / A to Z / recently used / most used in the last X days (default 7), and remembers the choice"
---

<objective>
Fix three live-session bugs reported by the user and add ordering to the
camera selection screen.

Root causes (measured or traced, not guessed):
1. Late card: addCameraToSession appended the camera only after open,
   liveness confirmation and mix restore had finished, inside a serialized queue.
2. Late waveform: mpv's ao_pcm fills a fixed 65536-sample device buffer before
   its first write. At the tap's 8 kHz that is 8.19 s. Stream probing adds
   2-5 s and the tracker discards another 2 s as warm-up. Measured locally
   against an H.264+AAC RTSP source: 11.9-13.4 s, versus 1.6 s at 48 kHz with
   the low-latency probe options. The 20 s retry cooldown also blinded the
   meter after a remove + re-add or a short buffering blip.
3. Stale label: the media item received its camera names once, at start;
   _refreshNotification only ever updated the title.
</objective>

<tasks>
1. Live add/remove: immediate connecting card, orphan-safe teardown, poll merge.
2. Meter start-up: 48 kHz tap, fast probe with a conservative retry, no PCM
   warm-up, cooldown only after a failure.
3. Notification names follow the session on every surface.
4. Picker ordering: pure sort + usage helpers, settings, sheet, drag to reorder.
</tasks>
