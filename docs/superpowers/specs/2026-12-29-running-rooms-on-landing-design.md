# Rooms on the card of the running session

## Why

While listening, the card on the landing page told the state, the start, the
uptime and the drops, but nothing about the rooms. Whether they are quiet could
only be seen on the live monitor.

## Approaches

Rendered in both looks and chosen from the pictures:

- A. One line per room with words only. Smallest, but misses a cry that has
  just ended.
- B. **Chosen, for both looks:** words and the bars of the last minute.
- C. Words and when each room was last loud. Covers the whole night, but loud
  moments would have to be recorded first.
- D. A little channel per room. Recognisable by its colour, but takes more room.

## Decisions

- One line per room in the user's own order: name, bars, words. The states,
  words and bars are those of the live monitor (`ChannelMood`, `levelBars`).
- Muted looks as on the monitor: masking tape in the toy look, stripes and the
  inverted label in the plain one. The mark takes the place of the oldest bars,
  so a second is as wide in every room and all bars end together.
- A room that is not live, or whose meter rests, has no bars; its words get the
  room instead.
- Large text: the words go below the name and the bars below those.
- The card stays one button to the monitor, without controls. A screen reader
  hears the rooms after the session.
- Only on the landing page; the card in the sessions stays as it was.
