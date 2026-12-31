---
name: android-screenshots
description: Use when screenshots, videos, a feature graphic or other pictures of the Android app are needed for Google Play or the marketing website, when they may be out of date after a release or a change of design, or when a store picture was refused.
---

# Android screenshots

Draws every picture and video of the Android app from the app itself, in a made-up home, without a phone or a camera. The same code gives the same pixels, so a run can say exactly which files are different from the last one.

**REQUIRED FIRST:** use the `app-features` skill, so that the features are up to date. Every scene names the features it shows by their id there.

## Steps

1. **Draw:** `bash tool/screenshots/android.sh`. It takes one to two minutes, so run it in the background. `android.sh pictures` (or `store_video`, `loops`) draws only one part again; the last run before you store must be of everything.
2. **Compare:** `python3 .claude/skills/app-features/scripts/pictures.py android report`. Go through what it lists:
   - **The feature changed:** is the headline still true, and does the scene show the change? If so, leave both alone.
   - **In no picture:** add a scene, or write into `no_picture` in `docs/features/pictures/android.json` why there is none. Reasons that are there were decided; leave them.
   - **Wrong:** fix the scene or the shape. Never stretch or crop a finished file.
3. **Look at every new and changed picture**, and at frames of every new and changed video. The script cannot see this: words cut off, a screen half empty, a finger beside the key, boxes instead of letters, a warning nobody wants on a store page.
   ```bash
   ffmpeg -i build/pictures/android/play/video.mp4 -vf "fps=1.3,scale=200:-1,tile=8x6" -frames:v 1 sheet.png
   ```
4. **Store:** `pictures.py android store`. Commit `docs/features/pictures/android.json` and the scenes. The pictures stay out of git (`build/` is ignored).
5. **Hand over** a zip. After an update only the new and changed files, and say which ones they replace; after a full run all of them. Say that the video goes to YouTube first: Google Play takes a link, not a file.

## What there is

| Folder in `build/pictures/android` | What |
| :-- | :-- |
| `play/phone`, `tablet-7`, `tablet-10`, `foldable` | Pictures with a headline, in the order of the page |
| `play/feature-graphic.png` | The banner, 1024 by 500 |
| `play/video.mp4` | About 30 seconds, upright, no sound, dark from the first scene to the end card: the app in dark mode, on a dark backdrop of another colour |
| `website/phone-*`, `tablet-*` | Only the app, in both looks, light and dark, as PNG and WebP |
| `website/loop-*.mp4` | Short loops without words, with the first frame as WebP |

## Headlines

They are stored like the words of the features: **a headline that is still true is not touched.** `store` refuses a new one without a reason:

```bash
pictures.py android store --because "picture=Pictures can be opened from the lock screen now"
```

Show the user the old and the new headline, and wait for their yes before you store. A new headline says what a person gets, in at most two short lines, and claims nothing that `features.json` does not say. No prices, no rankings, no "best", no "never".

## Changing what is shown

| To change | Edit |
| :-- | :-- |
| Scenes, their order and headlines | `tool/screenshots/android/scenes.dart` |
| Shapes and sizes | `_shapes` in `android/pictures_test.dart` |
| Videos: what is tapped, when, and where the camera goes | `takes` in `android/videos.dart` |
| Rooms, nights and drawn camera pictures | `tool/screenshots/stage.dart`, shared with the README pictures: afterwards run `flutter test tool/screenshots/screenshots.dart` and look at `git status` |
| Rules of Google Play | `PLAY` in `scripts/pictures.py` of `app-features` |

- A scene with a `headline` is on the store page; one without is only on the website. `wide` puts it on tablets and foldables too.
- A film moves by cues: `Tap`, `Drag`, or `Change` for what happens by itself. Let the finger use the real keys; set the state only for what no finger does, such as a room that drops.
- In the store video the camera moves by `looks`: `Look` glides to a spot and goes on creeping closer, `Look.away` shows the whole app again. Begin and end every take with the whole app, keep a tap in the picture while it happens, and check that no words are cut off where the camera holds. Keep it calm: zoom 1.25 to 1.5, more than a second a move, and one or two moves a take. The user found 2.4 with three quick moves too dramatic. The website loops have no camera.
- Nothing from a real home: no names, addresses, recordings or pictures of children. Camera pictures are drawn (`NightView`).
- Fix the date (`madeUpToday`) and seed what is random. Otherwise every run says that everything changed.

## What this cannot show

The lock screen, the notification, the media controls and the app icon belong to Android, not to the app. Do not draw imitations. When the user wants them, ask for a real phone, set up like the made-up home, with `adb exec-out screencap -p` for pictures and `adb shell screenrecord` for video.

## When Google Play refuses a file

Its rules change. Read https://support.google.com/googleplay/android-developer/answer/9866151, then change `PLAY` and `_shapes`. In December 2026 it was said to ask for 3 foldable pictures from April 2027 on.
