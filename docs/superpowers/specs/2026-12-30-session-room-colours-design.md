# Colours of all rooms on the session cards

## Why

A cassette was moulded in the colour of one of its rooms, another one every
day. The list should tell which cameras were part of each session. Cameras can
have any colour, from navy to pale cream, so light and dark ones meet.

## Approaches

Rendered in day, night and OLED and chosen from the pictures:

- A. The shell in one section per room. Costs no space, but one has to know
  whose colour it is.
- B. Stripes on the label. Calm, but thin with five rooms.
- C. The speaker of every room. Recognisable, but takes space from the words.
- D. **Chosen:** the name of every room on its own colour. Nothing to remember;
  rows are about 40 % taller.

## Decisions

- Playful look only, as cameras have no colours in the plain one.
- Tags on the running session, on earlier sessions, and in place of the names
  above the tapes of the latest one. The page of a session shows the same. The
  card on the landing page already lists the rooms and stays as it is.
- Rooms are in the user's own order, like on the monitor.
- The cassette itself is dark brown, never the colour of a room. The band on
  the label of the latest one has a section per room.
- Light and dark: colours never blend, they meet at a hard edge with a dark
  seam. Words use the ink `ChannelPalette` works out for the colour. A tag that
  is nearly the colour of what it lies on gets a darker outline.
- OLED: tags are almost black like all plastic there, with the colour as an
  outline. For that and for the band dark colours are lifted and pale ones
  dimmed without losing their hue, as grey means a lost room.
- A screen reader already hears the rooms of a finished session; for the
  running one their names are added.
