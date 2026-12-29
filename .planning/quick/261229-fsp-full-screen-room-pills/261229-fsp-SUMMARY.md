---
phase: quick-261229-fsp
plan: 01
subsystem: monitoring
tags: [full-screen, video-preview, tags]
status: complete
completed: 2026-12-29
---

# Quick Task 261229-fsp: the other rooms stay on the full-screen picture

## What the user will see

- The tags of the other rooms stay when the zoom keys fade, in both looks.
- Tapping a tag goes to that room: its picture, its own zoom, its channel.
- "Back to all rooms" leaves once, however many rooms were looked at, and the
  monitor shows the pictures it had before.
- "Waiting for the picture…" until the first frame of a picture is there.

## Decisions

- Always in sight instead of coming back with noise: "some noise" is worth
  seeing too, and a tag that comes and goes draws the eye at night.
- The room changes in place. A new route would turn the phone upright and back.
- A picture that was off is lent and given back when the screen moves on or
  begins to close, not after the closing animation: the monitor must not move
  under the next touch.
- A second tap within the length of a double-tap is ignored. The room just left
  has its tag where the finger is, so a double-tap would lead straight back.
- A paired phone has no picture; its tag takes no touch.
- 44 px to hit, 32 px to see. Rows of tags are 12 px apart instead of 6.

## Not verified

- On a phone with real cameras. How long a lent picture takes to its first
  frame was not measured.
