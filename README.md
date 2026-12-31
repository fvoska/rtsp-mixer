# Roomtone

[![Release](https://github.com/fvoska/rtsp-mixer/actions/workflows/release.yml/badge.svg)](https://github.com/fvoska/rtsp-mixer/actions/workflows/release.yml) [![Latest release](https://img.shields.io/github/v/release/fvoska/rtsp-mixer)](https://github.com/fvoska/rtsp-mixer/releases/latest)

**A baby monitor that streams live audio from two (or more) RTSP cameras at once and keeps listening all night.** It runs reliably overnight on Android with the screen off, per-camera volume mixing in your ear — something the UniFi app and VLC simply can't do.

| Playful | Plain | When a room drops | When the phone is turned down |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/playful-monitor.png" width="200" alt="The live monitor as a toy mixing desk: a red channel for the Nursery reads Loud, a yellow one for the Big kid room reads Quiet, and the Guest room is taped over as Muted"> | <img src="docs/screenshots/plain-monitor.png" width="200" alt="The same three rooms in the Plain look: a 60-second chart and a fader each, the muted room hatched"> | <img src="docs/screenshots/playful-trouble.png" width="200" alt="The display is yellow and reads Reconnecting, and the lost room has turned grey with its cable pulled out"> | <img src="docs/screenshots/playful-volume.png" width="200" alt="The display is yellow and reads Volume is low, phone is at 13%, turn it up"> |

Built for nurseries, and just as happy listening to a dog's corner, a workshop or a relative's room.

## Camera sources

Point it at whatever cameras you already have.

- **UniFi Protect** via the official integration API (`X-API-Key`) — automatic camera discovery and per-camera RTSPS stream URLs, no manual copy-paste.
- **Manual RTSP/RTSPS cameras** for everyone else — Reolink, Tapo, or any generic RTSP source. A skip-UniFi setup path lets non-UniFi users go straight to adding their own stream URLs.
- **A spare phone as a camera** — run Roomtone on the phone in the nursery, tap "Use this phone as the microphone" on the landing page, and it shares its microphone over Wi‑Fi, or from anywhere with Tailscale. See *Phone-to-phone* below.

## The landing page

The Home tab. One tap to tonight's setup: the **home cameras**, the **paired phones** (they remember their own rooms each), or **this phone as the microphone**. It tells you whether the phone in the other room answers and how its battery is doing, how last night went, and what could spoil this one: a phone that is turned down or not charging, missing permissions, mobile data.

*Settings > When Roomtone opens* decides where the app starts: with the home cameras (the default), the paired phones, the microphone or the landing page. It opens ready and waits for your tap. If it was listening or sharing when it closed, it goes on with that at once.

<img src="docs/screenshots/playful-landing.png" width="250" alt="The landing page: a red tile for the home cameras Nursery and Big kid room, a blue one for the paired phone Old Pixel with its battery at 84%, a green one to use this phone as the microphone, below them a note that this phone is not charging, and the last session">

## Phone-to-phone

No camera at all? Two phones are enough.

- **Host mode** turns any phone running Roomtone into a camera: it captures its microphone and serves it on the local network, and keeps doing so overnight with the screen off (foreground service, wake + Wi‑Fi lock, automatic microphone recovery).
- **Auto-discovery** — the monitoring phone finds hosts on the same Wi‑Fi by itself; no IP addresses to type.
- **Pairing by code or QR** — the host shows a one-time 6-digit code and a QR code; type the code or scan it once, and the pairing is remembered on both ends. Wrong-code guessing is throttled, each code is spent after use, and the host lists paired monitors and can unpair them any time.
- **Works away from home** — on holiday, with both phones on mobile data, put them in the same [Tailscale](https://tailscale.com) network (or any other VPN). The QR code holds every address of the phone, so the same code works at home and on the road, and phones that were paired at home find each other through the VPN. When either phone is on mobile data the sound is sent once and in half the size: about 100 MB an hour. Step by step in the app under *Help & setup guides > Two phones away from home*.
- **Same pipeline as every other camera** — a paired phone is just another camera in the mix: per-camera volume, reconnect-forever, zombie detection, alerts, and session history all apply. If the host's Wi‑Fi address changes, the monitor finds it again by id.
- **Host battery on the monitor** — the phone in the nursery reports its battery level and whether it is plugged in; the monitoring phone shows it with that room and warns before you fall asleep if the host is running down unplugged.
- Everything stays on your LAN; nothing is relayed through the cloud.

## Setting up

From the first start to hearing every room in a few minutes.

- **Six steps on Android** — pick a look, say where the sound comes from, connect, choose rooms, allow what Android needs, and end with a **sound check**, so you hear every room before you rely on it. You can run it again from Settings.
- **Someone at home already uses Roomtone?** Copy their settings instead: scan one QR code on their phone and yours fetches everything straight from it over your WiFi, or open a file. The look, the order and dress of the rooms come along, and the cameras too if they choose. You see what is in it before anything changes. The transfer is encrypted with a key that is only in the code. A file is not encrypted: with the cameras in it, it holds the API key and camera passwords, so whoever has it can listen in.
- **Updating keeps everything** — cameras, sign-in and settings stay. Coming from a version without looks, you are asked once which one you want, and never while a session is picking up again.

| Pick a look | Choose your rooms | Copy settings |
| :---: | :---: | :---: |
| <img src="docs/screenshots/setup-look.png" width="250" alt="The first page of the setup: a card for the Playful look above a card for the Plain look"> | <img src="docs/screenshots/playful-rooms.png" width="250" alt="The list of rooms: Nursery and Big kid room are on, the Guest room is off and pale, and the Front door says that RTSP is off for this camera"> | <img src="docs/screenshots/playful-copy.png" width="250" alt="Copy settings: one QR code for the other phone to scan"> |

## Listening & mixing

Your ears, your mix.

- Listen to multiple cameras **simultaneously** — the OS mixes the streams so you hear every room at once.
- **Per-camera volume and mute** — turn one room down, silence another, all live.
- More than two cameras allowed (with a gentle performance warning when you go higher).
- **Quick-add** a camera to a session that's already running, without interrupting the streams you're already listening to.
- **Your order on the monitor** — hold a room and drag it to another place, or use **Reorder** in its menu. It is the same order as "Your order" in the camera list.

## Two looks

One app, two faces, switchable during setup and in Settings. Six themes, or your own background, main and second colour, in light, dark and OLED black, under *Settings > Appearance*. Text stays readable whatever you pick, and the colours that warn you never change.

- **Playful** — the live monitor is a toy mixing desk with a plastic channel for every room. A muted room has something stuffed into its speaker and tape across it, a lost room turns grey with its cable hanging loose.
- **Dress up each room** — any colour, eight speakers, eight faders, and a sticker: any emoji or your own picture, wherever you want it on the speaker, in any size and turned any way. The last picture you wore stays at hand when you try something else. Only grey is not on offer: it always means that a room is lost.
- **Stuff something into a muted speaker** — a sock, a teddy, a rubber duck, or your own picture.
- **An editor for your own pictures**, for stickers and muted speakers alike — as they are, see-through parts included, round, or cut out of their background, with a brush to rub out and paint back. Pictures never leave the phone; Android fetches Google's model for finding the background the first time.
- **Plain** — the same controls and layouts as charts and faders, and nothing that moves by itself.
- **Any number of rooms** — one room fills the screen, more share it. Speaker, sticker, sound of the last minute and all keys are there in every size; the volume slider is the first to give way.
- **Phone, tablet and desktop** — the desk uses the space it gets.
- **App icon and splash follow the look** (Android, can be turned off).

| Settings | In your colours |
| :---: | :---: |
| <img src="docs/screenshots/playful-settings.png" width="250" alt="Settings: a card each for the appearance, listening, cameras, phones and what the app opens with, saying how they are set"> | <img src="docs/screenshots/playful-appearance.png" width="250" alt="Appearance in the theme Plum: the two looks, light and dark mode, a preview in all three modes and six themes to pick from"> |

| Dress up a room | In any colour | Your own picture when muted |
| :---: | :---: | :---: |
| <img src="docs/screenshots/playful-dress-up.png" width="250" alt="Dressing up the Nursery: plastic, speaker, fader, sticker, and what goes into the speaker when it is muted"> | <img src="docs/screenshots/playful-colour.png" width="250" alt="The colour picker over the Big kid room, which is now mint with a honeycomb speaker and a fox sticker"> | <img src="docs/screenshots/playful-cover.png" width="250" alt="The editor: a toy fox without its background lies on the muted speaker, with tools to move it, rub out and bring back"> |

<img src="docs/screenshots/playful-tablet.png" width="780" alt="The Playful monitor on a tablet with four rooms side by side, each in its own colours; the Guest room is muted, with a teddy in its speaker">

## Audio-first by design

- **Headphones or the car switch off? Your choice** — the rooms go on playing from the phone, or go quiet. Monitoring itself never stops because a Bluetooth device left (Android).
- **Audio-only by default** — video decoding is turned off (`vid=no`) to save CPU and battery, which is what matters for an all-night monitor.
- Optional **video preview per room**, one tap on the room's camera key, for when you want to peek. It stays off unless you ask for it, and pauses once the app has been in the background for 30 seconds.
- **Several pictures at once** — up to four are always on screen together, and only the channels below them scroll. In Playful a cable leads from a room to its picture.
- **Zoom and position are remembered per camera** — pinch or double-tap a picture on the monitor or in full screen, and drag to move. The next session opens on the same spot.
- **Full screen keeps an eye on the rest** — the other rooms stay at the edge of the picture and say how they are, also after the zoom keys have faded. Tap one to go to its picture.

<img src="docs/screenshots/playful-pictures.png" width="780" alt="A phone held sideways: the pictures of three rooms side by side, each above its own controls">

<img src="docs/screenshots/playful-picture.png" width="250" alt="One picture above three rooms, with a cable from the Nursery to it">

The scenes in these pictures are drawn.

## Overnight reliability — never silently dies

The whole point: you fall asleep trusting it's still listening.

- **Made for weak WiFi** — at night only the sound is fetched, about 0.03 Mbit/s a room instead of several with the picture. After a stall the app jumps back to live on the same connection, and when a connection is stuck it changes over to a new one as soon as that has sound. A picture has a connection of its own and never holds up the sound.
- **Auto-reconnect** with exponential backoff and retry-forever — a dropped stream comes back on its own.
- **Zombie-stream detection** catches connections that are TCP-open but silently dead and forces a real reconnect.
- **Live-edge catch-up** — every stall leaves a little backlog; the player quietly speeds up (pitch-corrected) until it's back at the live edge, and only rebuilds the connection if the backlog is too big to trim.
- **Realtime or Buffered** — lowest delay that plays straight through jitter, or a buffer of up to 10 s: gaps shorter than that are not heard at all, you just hear everything that much later.
- **WiFi-drop detection** and **stream liveness verification** so a flaky network doesn't leave you listening to nothing.

## Android background operation

- **Foreground service** with a persistent notification so Android won't kill the app while you sleep.
- **Lock-screen media controls** and a **wakelock** to keep the CPU alive through the night.
- Guided **battery-optimization** and **notification permission** prompts to get past OEM power management.
- **Auto-resume** monitoring after an app or device restart.
- **Warns when the phone is turned down** — below 20% media volume the display and the notification say so, a tap brings up the phone's slider, and you get one alert if you are not looking.
- **Tells you when Android ended the app** — a loud alert instead of a notification that still says "Listening".

## Health & observability

Know it's working — and know why if it isn't.

- **Every session at a glance** — as a cassette or a chart, with a timeline per room that shows when it dropped and how long it was gone.
- **What happened, in plain words** — open a session for everything that happened: connection lost, trying again, back again. Up to 100 sessions are kept.
- **A full log per session** — for the last 30, with the state of every room every 5 minutes, to read, filter or save to a file when a night went wrong. Passwords and stream keys are taken out.
- **Never a false all-clear** — a room that is connected but silent, muted or turned down to 0 is named as such in the app and in the notification.
- **Active-session mini-bar** that keeps the current session in reach as you move between tabs.
- **Live log viewer** in the settings, with filtering and color-coded severity.
- **Local notifications** when a stream runs into trouble.

| Sessions, Playful | Sessions, Plain |
| :---: | :---: |
| <img src="docs/screenshots/playful-sessions.png" width="250" alt="Sessions as cassettes; under the latest one the tape of each room, spliced where the Nursery dropped for 40 seconds"> | <img src="docs/screenshots/plain-sessions.png" width="250" alt="The same sessions as a list, the latest as a timeline per room"> |

## Audio activity at a glance

See sound without turning the volume up.

- A **real level meter** per camera, measured from the decoded audio itself: a second, silent decoder taps each stream and reads its true loudness. It learns how quiet the nursery normally is and shows how far above that the sound is right now — no per-camera calibration, no false glow from a noisy microphone.
- **Speakers that light up with the sound** in Playful, a live level bar in Plain, and the words next to it: quiet, some noise, loud. A cry reads from across the room, and a steady hum stays dark.
- The **last 60 seconds** of that same level, with everything above your trigger lit, so you can see what happened while you dozed.
- One **sensitivity slider** in Settings that sets how far above the room's quiet level a room lights up.

## Connectivity flexibility

- Local console address **plus an optional remote-URL fallback** (VPN / Tailscale) — configurable per console and per camera. It tries local first, then remote, so you keep working on the road.
- **RTSPS by default**, with a plain-RTSP option when you need it.
- **Picture quality per camera** — Auto by default: as sharp as the network allows, smaller as soon as a picture falls behind or a room loses sound, and low on battery saver or mobile data. Or choose one; it is remembered. The sound always uses the smallest stream, since it is identical in all of them, so changing the quality never interrupts it.

## Persistence & UX

- **Sort the camera list your way** — drag it into your own order, or sort A to Z, by recently used, or by most used in the last 7 days (3 to 90).
- **Volume and mute persisted** across restarts.
- **Hide cameras you never listen to** — the driveway and the garage stay in UniFi Protect, but not in your list of rooms. One sheet, a switch per camera.
- **Cached cameras** for instant startup, refreshed in the background.
- Credentials stored in **platform secure storage** (with an in-memory fallback).
- **Light, dark and OLED black** in both looks.
- Works with **large text, screen readers and reduced motion**.
- In-app **Help & Setup** guides — UniFi API key, Reolink, Tapo, VPN/Tailscale, and general RTSP tips.
- An **About** page with the app version, changelog, and open-source licenses.
- An **update check on launch** — when a newer release is published on GitHub, a dismissible strip offers the download in one tap.

## Platforms

- **Android** — the primary, fully-supported target. Streaming, background operation, and overnight reliability are all built and tested here.
- **Linux** — built and tested on Omarchy (Arch + Hyprland). Each release ships a tarball; see [Install on Linux](#install-on-linux).
- **macOS / Windows** — desktop builds exist and are useful for development, but Android is where the app is meant to run.
- **Web** — **not supported for streaming**. Browsers cannot play RTSP directly, so there is no web monitor.

Built with **Flutter / Dart** and **media_kit** (libmpv/FFmpeg) for the RTSP audio pipeline.

## Install on Linux

Built and tested on [Omarchy](https://omarchy.org) (Arch + Hyprland); any x86-64 desktop with systemd and a Secret Service keyring (GNOME Keyring, or KWallet with Secret Service enabled) should work.

**1. Install mpv.** Roomtone plays streams through the system's libmpv instead of bundling its own:

```bash
sudo pacman -S mpv            # Arch / Omarchy
sudo apt install libmpv2      # Debian / Ubuntu
```

**2. Download and install** `rtsp-mixer-<version>-linux-x64.tar.gz` from the [latest release](https://github.com/fvoska/rtsp-mixer/releases/latest):

```bash
tar -xzf rtsp-mixer-*-linux-x64.tar.gz
cd rtsp-mixer-*-linux-x64
./install.sh
```

Roomtone is installed for your user only (no sudo) to `~/.local/share/roomtone`, and shows up in the app launcher (on Omarchy: <kbd>Super</kbd> + <kbd>Space</kbd>, type "Roomtone").

**On Omarchy**, `install.sh` also adds a **Roomtone widget to the bar**: a baby-face icon that is dimmed when Roomtone isn't monitoring, normal while every camera is live, and turns the bar's urgent colour when one is reconnecting or failed. Click it for a card listing each monitored camera with its status, a volume slider (right-click or the speaker button mutes) and a live level meter, plus an "Open Roomtone" button. The widget talks to the running app over a private socket (`$XDG_RUNTIME_DIR/roomtone/control.sock`, readable only by your user); its source is in [`linux/omarchy-plugin/`](linux/omarchy-plugin/fvoska.roomtone). Developing it: symlink that folder to `~/.config/omarchy/plugins/fvoska.roomtone` and saving a file reloads it on the bar (`install.sh` leaves such a symlink alone).

**Updating:** when the in-app banner offers a new version, download the new tarball and run its `./install.sh` again. It replaces the app and keeps your login and settings.

**Build from source** instead (needs Flutter 3.47.5, plus `clang`, `ninja`, `cmake`, `gtk3` and `mpv`):

```bash
flutter build linux --release
linux/packaging/package.sh dev    # writes rtsp-mixer-dev-linux-x64.tar.gz
tar -xzf rtsp-mixer-dev-linux-x64.tar.gz && rtsp-mixer-dev-linux-x64/install.sh
```

**What it does on Linux**

- While monitoring, Roomtone holds a systemd-logind lock so the machine doesn't sleep or idle-suspend (`systemd-inhibit --list` shows it). The lock goes away when you stop, or if the app exits for any reason.
- The UniFi API key, and any camera URLs that can contain passwords or tokens, are kept in your desktop keyring (`secret-tool search application roomtone`). Everything else (console address, settings, camera selection, session history) is in `~/.config/roomtone/`.
- UniFi streams play over plain RTSP (port 7447): the system FFmpeg can't complete the TLS handshake with the console's RTSPS endpoint. On a home LAN that costs nothing.
- On tiling compositors (Hyprland, sway, niri, river) the window has no title bar, like other apps there.

**Uninstall**

```bash
rm -rf ~/.local/share/roomtone \
       ~/.local/share/applications/roomtone.desktop \
       ~/.local/share/icons/hicolor/512x512/apps/roomtone.png
rm -rf ~/.config/roomtone                 # settings and session history
secret-tool clear application roomtone    # saved API key and camera secrets
rm -rf ~/.config/omarchy/plugins/fvoska.roomtone   # the Omarchy bar widget
```

**Troubleshooting**

- *"warning: libmpv not found"* during install, or the app doesn't start: install mpv (step 1).
- *You have to log in again after every start:* your keyring isn't reachable. Check that `secret-tool` is installed and a keyring is running and unlocked. Roomtone keeps working, but keeps the API key in memory only for that session.
- The app log is at `/tmp/rtsp_mixer.log`, and in the app under Settings > Logs.
