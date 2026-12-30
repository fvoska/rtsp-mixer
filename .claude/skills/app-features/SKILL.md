---
name: app-features
description: Use when the list of what Roomtone can do is needed or may be out of date - after a release or a merged feature, before store or website texts, screenshots or videos, when asked which features exist on Android, Linux, macOS or Windows, or when docs/features is mentioned.
---

# App features

`docs/features/features.json` is the one list of what Roomtone does and on which platform. Store pages, the website and the screenshot skill of each platform take their facts and their words from it, so the same feature is called the same everywhere.

**The stored words win.** People have read them and pictures were made for them. A run finds out whether they are still *true*, never whether they could be nicer. If they are true, they stay as they are, letter for letter.

## Which run

| Asked for | Run |
| :-- | :-- |
| An update, "what is new", before screenshots | `start` |
| "Full run", "check everything", or the last full run is more than a few releases ago (`runs` in `state.json`) | `start --full` |

Both keep the stored words. A full run checks more, it does not write more.

## Steps

All with `python3 .claude/skills/app-features/scripts/features.py`:

1. **`start`** lists the features whose code changed since the last run, changed files that no feature names, and what the changelog says is new.
2. **Decide each listed feature.** `diff ID` shows its code then and now. Ask: is the stored `text` still true, and is the answer still right for every platform?
   - **Still true:** `keep ID`. This is the usual answer; most changes to code do not change what a feature is.
   - **No longer true:** change only the words that are wrong, and add to its `history` what changed *in the app*: `{"version": "2.7.0", "change": "Up to six pictures instead of four."}`
   - **Gone from the app:** set `"retired": "2.7.0"` and add to its `history`. Never delete one or use its id again.
3. **Look for new features** in the changelog and in the files that no feature names. First look for a stored feature it belongs to, and add the file to its `sources`. Only what a person would call a thing of its own becomes a new entry, in the format below.
4. **`finish`** stores the run and writes `docs/features/README.md`. It refuses what was not decided and what was reworded without a reason. If it does, put the old words back rather than invent a reason.
5. **Tell the user** what was added, changed and retired, with old and new words. Say how many stayed the same. Commit `docs/features/` with the work it belongs to.

`check` says whether the list is in order and changes nothing.

## An entry

```json
{
  "id": "low-volume-warning",
  "area": "Through the night",
  "name": "Warns when the phone is turned down",
  "text": "Says so when the media volume is below 20%, and brings up the slider with a tap.",
  "platforms": {"android": "yes", "linux": "no", "macos": "no", "windows": "no"},
  "sources": ["lib/features/monitoring/services/volume_alert.dart"],
  "history": [{"version": "2.6.0", "change": "First written down."}]
}
```

- **`text`**: one or two short sentences on what a person gets, not how it is built. In simple words, without praise.
- **`platforms`**: `yes`, `partly` or `no`. `partly` needs a note under `"notes": {"linux": "..."}`.
- **`sources`**: the files that decide whether the text is true. `*` and `**` work. Leave out files that every feature uses, such as `app_router.dart`, or everything is listed every time.

## Is it true on this platform?

Take it from the code. The README and the changelog say what was meant; they have been wrong.

- `Platform.isAndroid`, `isLinux` and so on, `defaultTargetPlatform` and `onAndroid` in the feature and in what it calls
- permissions: `AndroidManifest.xml`, and `macos/Runner/Release.entitlements` with `Info.plist` for macOS, where a missing entry means the released app may not do it
- whether the plugin has that platform at all: `platforms:` in its `pubspec.yaml` in the pub cache
- options that are off, such as `autoRunOnBoot: false`

If the README says something the code does not do, tell the user. Do not repeat it in the list.

## A new platform

Add it to `platforms` and `about` at the top and answer it for every feature, then `start --full`. Its screenshot skill is a copy of `android-screenshots` for that platform; `scripts/pictures.py` works for any platform and has a place for the rules of its store (`PROBLEMS`).
