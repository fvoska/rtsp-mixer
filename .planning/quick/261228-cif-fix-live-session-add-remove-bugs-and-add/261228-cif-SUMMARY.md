---
phase: quick-261228-cif
plan: 01
subsystem: monitoring, cameras
tags: [live-session, level-meter, notifications, camera-picker]
status: complete
completed: 2026-12-28
commits: 3
tests: 708 -> 744
---

# Quick Task 261228-cif: live add/remove fixes and camera picker ordering

## What the user will see

- Adding a camera to a running session shows its card in the same frame, as
  "Connecting…". Several can be added at once. Stop no longer waits for a
  camera that is still connecting.
- The waveform starts about 1.6 s after a camera goes live, not 10-13 s.
- The notification and the lock screen list the cameras actually in the
  session, after every add and remove.
- The selection screen can be sorted: your order (drag), A to Z, recently used,
  most used in the last 3/7/14/30/90 days (default 7).

## Root causes

| Symptom | Cause |
|---|---|
| Late card | `addCameraToSession` appended the camera after open + liveness check, inside a serial queue |
| Late waveform | mpv `ao_pcm` fills a fixed 65536-sample buffer before its first write: 8.2 s at 8 kHz. Plus 2-5 s stream probe, plus 2 s tracker warm-up |
| Stale label | `setCameraNames` was called once, at start; refreshes only updated the title |

First PCM reading, real `PcmLevelTap` against a local RTSP server (H.264 with
5 s GOP + 16 kHz AAC) and a WAV-over-HTTP stand-in for a paired phone:

| Stream | 8 kHz, full probe | 48 kHz, fast probe |
|---|---|---|
| RTSP | 10.3 s | 1.5-1.8 s |
| Paired phone | 14.1 s | 4.3 s |

## Decisions

- Tap rate 48 kHz, not higher: one 250 ms poll must fit a 64 KB pipe.
- A tap that never delivers with the fast probe retries with the full one.
- The retry cooldown now applies only after a failure.
- The level poll merges its readings onto the latest state
  (`mergePolledLevels`) instead of writing back its starting snapshot.
- Sorting applies to choosing cameras only; the live mix keeps its order.

## Not verified

- On a phone. The meter timing was measured on Linux with mpv 0.37; Android
  ships its own libmpv build. The 65536-sample buffer is in mpv's source, so
  the gain should carry over, but it needs one look on a device.
