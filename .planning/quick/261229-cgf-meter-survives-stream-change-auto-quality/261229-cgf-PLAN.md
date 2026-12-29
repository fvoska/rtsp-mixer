---
phase: quick-261229-cgf
plan: 01
type: execute
autonomous: true
---

# Quick Task 261229-cgf: meter survives a stream change; quality is remembered, Auto by default

## Reported

- Changing the quality from low to high while listening stops the waveform.
- Every session starts on low, whatever was chosen last time.
- Wanted: an automatic quality that follows the network and is low while
  battery saver is on, as the default.

## Cause of the dead meter

A new level tap starts while the old one is still shutting down. Both used the
same pipe path, and the old one deletes it at the end. mpv then writes into a
plain file, nothing arrives, and after 25 s the same happens to the next tap.
Not only a quality change does this but every reconnect.

## Tasks

1. `PcmLevelTap`: a pipe of its own for every tap. Test with the real mpv.
2. The quality is that of the picture only. The sound stays on the smallest
   stream, as all of them carry the same sound, so no change of quality can
   interrupt it any more.
3. `AppSettings.qualities`: camera id to quality; missing means Auto.
4. `AutoQuality`: begins with the best, gives way when the picture falls behind
   or the sound skips, tries again after a while, and waits longer each time
   that fails. Low with battery saver or mobile data.
5. Sheet, details, help, README, spec, CLAUDE.md.
