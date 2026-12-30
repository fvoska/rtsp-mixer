# What is new after an update, and update checks while the app runs

## Why

People update and never hear what changed: the changelog sits in About and
nothing points to it. And the app only looks for a new version as it starts, so
a phone that stays open for days, or was offline at that moment, hears of none
until somebody closes the app and opens it again.

## Approaches

Whose words the page uses:

- A. **Chosen:** the changelog that is already in the app. No work per release;
  titles of pull requests have to stay readable.
- B. A short text written for every release. Friendlier, but one more thing to do
  each time, with several releases a day.

## Decisions

### The page

- Shown once, on the first normal start after an update. Continue, Skip and the
  back button all open the app at once, and it does not return for that version.
- Everything since the version that ran before, newest first: breaking changes,
  features, fixes, speed-ups. No chores, docs or refactors, and no links to pull
  requests or commits. The full list stays in About.
- Not on a new install, and not when the update brought nothing worth showing.
- Never in front of a session or microphone sharing that goes on by itself: it
  waits for the next normal start.
- An install from before this existed does not know its last version. It shows
  the changes of the version it runs now.
- Whoever is asked for the look (updating from 1.x) is asked that first.

### The checks

- At the start, every 6 hours while the app is on screen, and on coming back to
  it when the last check is over an hour old. A failed check is tried again
  sooner. With the screen off nothing is checked.
- A new version shows as the strip of today: no notification, no sound.
  Dismissing it hides that version only, and a newer one shows without a restart.
- A failed check never takes a strip away that is already there.
- "Check for updates" in About checks at once and says how it went, also when
  the version was dismissed before.

## Not part of this

Installing updates from inside the app, release notes before the download,
notifications about updates.

## Left to the builder

Where the last version is kept, the wait after a failed check, the exact words.
