# Toy mixer redesign

Visual source of truth: the "Toy mixer" page of the design canvas
(https://claude.ai/artifact/MvGCN7wdbzvZBiGXDA9nh2, private to the owner).
This file records what the canvas does not say.

## Intent

Roomtone should be playful and recognisable, use the phone's space for what
matters, and still suit people who are not monitoring a baby. So there are two
looks over one app: **Playful** (a toy mixing desk that moves) and **Plain**
(the same controls, no cartoon, nothing that moves by itself).

Goals
- One room is a radio, two or three a desk, four or more lying rows.
- Every trouble state looks like something broken on a toy, readable from the
  door, and always carries words.
- Muted is unmistakable: dimmed plastic, a muffler in the speaker, tape.
- Each camera can be dressed up; the choice is remembered.
- Pictures get the largest size at which the sound controls still fit.

Anti-goals
- Nothing in the look may touch a stream. The look reads state and calls the
  same actions as today.
- No constant 60 fps work overnight. Idle motion is a few frames a second and
  stops with reduced motion, battery saver and a hidden screen.
- Colour alone never carries a state.

## Fixed meanings

- Grey plastic = the room is lost. It is not offered as a colour.
- Masking tape = muted. Nothing else uses tape.
- Yellow display = something needs attention.
- White picture frame = that room is loud.

## Approaches considered

1. **Two looks as `ThemeData` only.** Cheapest, but the desk is a different
   layout, not a different colour.
2. **A look setting that picks the monitor's widgets, over shared state and
   actions (chosen).** Theme covers every ordinary screen; only the monitor
   (and later onboarding, sessions, icon) has look-specific widgets.
3. **A second app flavour.** Clean separation, but no switching on the phone.

## Decisions left open by the canvas

- New installs and existing ones start on Playful; Settings switches. Until the
  Plain widgets exist, Plain shows today's monitor.
- Faders move by dragging, relative to where they are. Tapping the slot does
  nothing: a sleepy thumb must not jump the volume.
- Channels adapt to height by shrinking the speaker, then dropping the sound
  bars, then the speaker, so the fader always has room.
- A camera key on the channel turns the picture on and off; it is cream while on.
- Keys on a picture grow out of its frame, in the frame's own colour. No gap.
- Up to four pictures are always on screen together and only the channels
  scroll. From five on a picture never gets lower than 80 dp and scrolls too.
- The sticker can be any emoji of the system, or a picture in its own shape with
  a white rim. It goes anywhere on and around the speaker, in any size and
  turned any way, below words and keys. There are
  no drawn stickers.
- Someone who updates from before the looks is asked for one once, and nothing
  else. A session that picks up again goes first; the question waits.
- One's own picture can cover a muted speaker, as it is or without its
  background, touched up by hand. The tape stays, so muted stays unmistakable.
- A phone turned down below 20 % turns the display yellow, like anything else
  that keeps the rooms from being heard.
- Every part of a channel is there in every shape; the fader gives way first.
- Seven plastics and any colour of one's own. The picker leaves out the greys,
  and a typed grey becomes the nearest colour.
- Eight speakers, eight faders and eight things to stuff into a muted speaker.
  The light in the middle of a speaker has the shape of its holes, and the
  number on a fader never lies over a detail of it.
- A cable only leads to a picture from the room that is in it, and only where
  that is plain: the picture stands above its channel or is the only one. All
  other cables go over the edge of their channel in a bow and down its back.
  No cable ends in the air, not even the loose one of a lost room.
- "•••" opens inside the channel: Dress up, Reorder, Quality, Details, Remove.
- A channel held by its plastic (not by a key or the fader) comes off the desk
  and can be put down elsewhere; "Reorder" does the same in a list.
- Quality is about the picture alone and never touches the sound. Each room is
  on Auto unless somebody chose one, which is remembered.
- Enlarging a picture turns the phone sideways; where that is not possible the
  same screen works upright.
- Paired phones have no camera, so they never offer video.

## Milestones

1. Look setting, toy theme, channels, monitor layouts, pictures, full screen,
   dress-up. (`.planning/phases/05-toy-mixer/05-01-PLAN.md`)
2. Plain channels and monitor.
3. Onboarding in six steps, camera picker, sessions, navigation icons.
4. App icon and splash per look.
