---
phase: quick-261229-fsp
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - lib/features/toy/widgets/room_tag.dart
  - lib/features/plain/widgets/plain_room_tags.dart
  - lib/features/monitoring/widgets/picture_look.dart
  - lib/features/plain/widgets/plain_picture_look.dart
  - lib/features/toy/models/picture_layout.dart
  - lib/features/toy/screens/toy_picture_screen.dart
  - lib/features/monitoring/widgets/live_desk_actions.dart
  - lib/features/toy/widgets/toy_monitor.dart
  - lib/features/plain/widgets/plain_monitor.dart
  - README.md
  - CLAUDE.md
autonomous: true
must_haves:
  truths:
    - "The tags of all other rooms stay on the full-screen picture after the zoom keys faded, in both looks"
    - "Tapping a tag shows that room's picture and channel over the whole screen, also when its picture was off"
    - "Looking around leaves the monitor with the pictures it had before"
    - "A paired phone has no picture, so its tag cannot be tapped"
    - "A double-tap on a tag does not end up back at the first room"
---

<objective>
The full-screen picture names the other rooms, but the tags fade with the zoom
keys after four seconds, so nobody sees a quiet room getting noisy until it is
loud. They should stay, and lead to the picture of their room.
</objective>

<tasks>
1. Tags never fade: drop `shown` from the tags of both looks.
2. A tag is a key: 44 px to hit, focus, semantics; not for a paired phone.
3. `ToyPictureScreen` goes to the room in place. A new route would turn the
   phone upright and back, and pile up screens to close.
4. `LiveDeskActions.openPicture` lends a picture to a room that has none, for
   as long as it is looked at.
5. Say that the picture is on its way until its first frame.
</tasks>
