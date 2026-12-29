---
phase: quick-261229-cgf
plan: 01
subsystem: monitoring
tags: [level-meter, picture-quality, settings]
status: complete
completed: 2026-12-29
---

# Quick Task 261229-cgf: the meter survives a stream change; quality is remembered, Auto by default

## What the user will see

- The waveform goes on after a reconnect or any other change of the stream.
- Changing the quality no longer interrupts the sound or the waveform.
- The quality of every camera is remembered. Until one is chosen it is on Auto.
- Auto starts with the best quality. It goes down when the picture falls behind
  or any room loses sound, and tries again after a minute, then 2, 4, up to 16.
- Auto is low with the battery saver of the app and on mobile data. A quality
  chosen by hand stays as it is.

## Cause of the dead meter

A tap that shut down deleted the pipe of the one that replaced it, as both used
the same path. Reproduced with the real mpv (`pcm_level_tap_test.dart`: fails
without the fix) and visible in the log of the user ("no PCM within 25s of
start" after every change).

## Decisions

- Quality belongs to the picture. The sound stays on the smallest stream, as it
  is the same in all of them, so nothing automatic ever touches it.
- Lost sound in one room lowers the pictures of all rooms on Auto: they share
  the WiFi of the phone.
- The sound check of the setup no longer offers a quality; it has no pictures.

## Not verified

- On a phone with a real console: how the picture looks while it changes, and
  how often Auto steps down on a weak WiFi. Look for `[PICTURE]` in the log.
