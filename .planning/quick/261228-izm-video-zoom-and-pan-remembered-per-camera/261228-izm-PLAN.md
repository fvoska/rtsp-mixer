---
phase: quick-261228-izm
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - lib/features/monitoring/models/video_view.dart
  - lib/features/monitoring/providers/video_views_provider.dart
  - lib/features/monitoring/widgets/zoomable_picture.dart
  - lib/features/monitoring/widgets/camera_audio_card.dart
  - README.md
  - CLAUDE.md
autonomous: true
must_haves:
  truths:
    - "Two fingers on the picture always zoom, whatever the page around it is doing"
    - "One finger moves a zoomed picture and scrolls the page otherwise"
    - "The picture always fills its frame, and zoom buttons keep the middle in the middle"
    - "No control covers the picture"
    - "Each camera opens on the zoom and position it was left at, across sessions and restarts"
---

<objective>
Make the video preview's zoom and pan easy to use and remember them per camera.

Measured on the old InteractiveViewer inside the scrolling live view:
1. A pinch is lost when the first finger drifts about 24 px vertically or
   diagonally before the second one lands: the page has claimed the gesture,
   and a moving Scrollable ignores new pointers on its content.
2. A one-finger vertical drag on a zoomed picture scrolls the page; the picture
   does not move.
3. The zoom buttons scale from the top-left corner: the middle point of a
   290 px picture moves from 145 to 218 px. The arrow buttons are unclamped.
4. Nine 48 dp buttons cover about 150 x 150 dp of a 290 x 163 dp picture.
</objective>

<tasks>
1. `VideoView`: scale + centre in fractions, clamped, tolerant JSON.
2. `VideoViewsNotifier`: per camera id, stored under `video_views`.
3. `ZoomablePicture`: gestures, double-tap, hold-to-zoom buttons below, map.
4. Use it in `CameraAudioCard`, drop the old overlay.
</tasks>
