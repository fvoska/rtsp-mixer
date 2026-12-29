---
phase: quick-261229-cuq
plan: 01
subsystem: toy
tags: [dress-up, preview, sample-sound, plug]
status: complete
completed: 2026-12-29
---

# Quick Task 261229-cuq: dress-up preview with mock sound and a plug to pull

## What the user will see

- The preview always moves as if there were sound: speaker, words and bars go
  from quiet to loud and back in 14 seconds, whatever the real room does.
- A tap on the plug or its cable pulls it out: the preview turns grey, hangs
  askew and says "Camera unreachable", as a lost room does. Another tap puts it
  back, with the ring that runs over the speaker when sound returns.
- The line under it says "Sample sound", or "Just a preview" while unplugged.

## Decisions

- The preview no longer follows the live room, only its volume and mute to
  begin with. A sleeping room showed nothing of what was being picked.
- Picking any part plugs the preview in: grey plastic would hide it.
- The button lies over the channel on the dress-up screen, not in `ToyChannel`,
  so on the monitor a cable can never be taken for a switch. It reaches over
  the edge, to the bow of the cable, and is at least 48 dp however small the
  preview is drawn.
- The mock rests with reduced motion, battery saver, a hidden app and a covered
  screen, like all idle motion.
- "Sample sound" now sits right under a preview that is limited by its width;
  on narrow, tall phones there was a gap.

## Not verified

- On a phone. Seen in rendered frames and widget tests only.
