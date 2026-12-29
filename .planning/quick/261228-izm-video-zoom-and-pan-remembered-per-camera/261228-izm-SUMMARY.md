---
phase: quick-261228-izm
plan: 01
subsystem: monitoring
tags: [video-preview, gestures, persistence]
status: complete
completed: 2026-12-28
tests: 744 -> 780
---

# Quick Task 261228-izm: video zoom and pan, remembered per camera

## What the user will see

- Pinching works even if the page had started to scroll, or one finger lands
  just beside the picture.
- Dragging a zoomed picture moves it. At an edge, or when it is whole, the same
  drag scrolls the page.
- Double-tap zooms to that spot (2.5x), and back.
- One row under the picture replaces nine buttons on top of it: Show all, -,
  the zoom, +. Holding - or + zooms smoothly.
- A small map in the corner marks which part is shown while zoomed.
- Every camera keeps its zoom and position across sessions and restarts.

## Decisions

- The centre is stored as a fraction of the picture, so a view survives
  rotation and another screen size.
- The arrow buttons are gone: dragging now works, also with a mouse.
- Mouse wheel still zooms, but no longer traps the page when there is nothing
  left to zoom.
- A camera that is removed keeps its view, so adding it again restores it.

## Not verified

- On a phone. Gestures were tested with simulated touches in widget tests.
