---
phase: quick-261229-cuq
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - lib/features/toy/helpers/dress_preview.dart
  - lib/features/toy/models/channel_geometry.dart
  - lib/features/toy/widgets/toy_channel_painter.dart
  - lib/features/toy/screens/dress_up_screen.dart
  - test/features/toy/dress_up_screen_test.dart
  - test/features/toy/channel_geometry_test.dart
  - CLAUDE.md
autonomous: true
must_haves:
  truths:
    - "The preview moves as if there were sound, whatever the real room does"
    - "Tapping the cable or the plug pulls it out; tapping again puts it back"
    - "Neither ever reaches a stream, and the screen says it is only a preview"
    - "Picking a part plugs the preview in, as grey plastic would hide it"
    - "The mock rests with reduced motion, battery saver and a hidden screen"
---

<objective>
Dressing up is done in a quiet room more often than not, and then the preview
stands still: speaker, bars and ripples are never seen. A lost room shows a
frozen sample. And the cable, the most toy-like part, only shows a state.

Make the preview play made-up sound all the time and let its plug be pulled.
</objective>

<tasks>
1. `sampleLevel(n)`: endless made-up sound, four samples a second. `previewRoom`
   is always made of it; only volume and mute start as they are in the room.
   A clock on the screen counts the samples, and rests when it should.
2. `ChannelGeometry.plugReach`: where plug and cable can be seen, in the socket
   or loose, out over the edge included.
3. A button over it on the dress-up screen. Unplugged is drawn as a lost room:
   grey, askew, "Camera unreachable", which is what the note on the screen
   explains. The line under the preview then says "Just a preview".
4. Tests, CLAUDE.md.
</tasks>
