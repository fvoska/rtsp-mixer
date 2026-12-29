# Themes, and settings on two levels

## Why

People want the app in their own colours: the background in light, dark and OLED
mode, and the main colours. The settings had also become one long list.

## Approaches to the colours

- A. **Chosen:** people pick a theme, or a hue, a strength, a main and a second
  colour. The app makes the colours of every mode from that and keeps the
  lightness it was designed with. Nothing that can be picked is unreadable.
- B. An exact colour for every mode. More freedom, but a baby monitor must not
  be able to hide its own warnings.
- C. Themes only. Safe, but not what was asked for.

## Decisions on the colours

- Six themes: Roomtone (the default, exactly as before), Blueberry, Plum, Moss,
  Cocoa, Ember. One choice for both looks; each theme has colours for each.
- OLED stays pure black. The colour shows on its cards.
- Colours with a meaning stay: grey for a lost room, the yellow display, the
  tape, the colours of trouble. The main colour is therefore no longer the same
  value as the yellow of the warning display.
- The theme changes when the finger lets go of a slider. Until then only the
  small preview on the page moves.
- Kept in `AppSettings`, so it travels with copied settings.

## Approaches to the settings

- A. **Chosen:** a first level of cards that say how things are set, each with a
  page behind it. Short, and most visits end on the first level.
- B. Cards that unfold in place. An unfolded one is the old long list again.
  Used only for the fine-tuning of the colours.

## Not in here

- Fonts: every one has to be bundled with the app.
- App icon and splash in the colours of a theme. Android shows only what ships
  with the app: a launcher entry per icon and a launch style per splash.
