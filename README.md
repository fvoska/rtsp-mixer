# Roomtone

[![Release](https://github.com/fvoska/rtsp-mixer/actions/workflows/release.yml/badge.svg)](https://github.com/fvoska/rtsp-mixer/actions/workflows/release.yml) [![Latest release](https://img.shields.io/github/v/release/fvoska/rtsp-mixer)](https://github.com/fvoska/rtsp-mixer/releases/latest)

**A baby monitor that streams live audio from two (or more) RTSP cameras at once and keeps listening all night.** It runs reliably overnight on Android with the screen off, per-camera volume mixing in your ear — something the UniFi app and VLC simply can't do.

| Playful | Plain | When a room drops |
| :---: | :---: | :---: |
| <img src="docs/screenshots/playful-monitor.png" width="250" alt="The live monitor as a toy mixing desk: a red channel for the Nursery reads Loud, a yellow one for the Big kid room reads Quiet, and the Guest room is taped over as Muted"> | <img src="docs/screenshots/plain-monitor.png" width="250" alt="The same three rooms in the Plain look: a 60-second chart and a fader each, the muted room hatched"> | <img src="docs/screenshots/playful-trouble.png" width="250" alt="The display is yellow and reads Reconnecting, and the lost room has turned grey with its cable pulled out"> |

Built for nurseries, and just as happy listening to a dog's corner, a workshop or a relative's room.

## Camera sources

Point it at whatever cameras you already have.

- **UniFi Protect** via the official integration API (`X-API-Key`) — automatic camera discovery and per-camera RTSPS stream URLs, no manual copy-paste.
- **Manual RTSP/RTSPS cameras** for everyone else — Reolink, Tapo, or any generic RTSP source. A skip-UniFi setup path lets non-UniFi users go straight to adding their own stream URLs.
- **A spare phone as a camera** — run Roomtone on the phone in the nursery, tap "Use this phone as a camera", and it shares its microphone over Wi‑Fi. See *Phone-to-phone* below.

## Phone-to-phone

No camera at all? Two phones are enough.

- **Host mode** turns any phone running Roomtone into a camera: it captures its microphone and serves it on the local network, and keeps doing so overnight with the screen off (foreground service, wake + Wi‑Fi lock, automatic microphone recovery).
- **Auto-discovery** — the monitoring phone finds hosts on the same Wi‑Fi by itself; no IP addresses to type.
- **Pairing by code or QR** — the host shows a one-time 6-digit code and a QR code; type the code or scan it once, and the pairing is remembered on both ends. Wrong-code guessing is throttled, each code is spent after use, and the host lists paired monitors and can unpair them any time.
- **Same pipeline as every other camera** — a paired phone is just another camera in the mix: per-camera volume, reconnect-forever, zombie detection, alerts, and session history all apply. If the host's Wi‑Fi address changes, the monitor finds it again by id.
- **Host battery on the monitor** — the phone in the nursery reports its battery level and whether it is plugged in; the monitoring phone shows it with that room and warns before you fall asleep if the host is running down unplugged.
- Everything stays on your LAN; nothing is relayed through the cloud.

## Listening & mixing

Your ears, your mix.

- Listen to multiple cameras **simultaneously** — the OS mixes the streams so you hear every room at once.
- **Per-camera volume and mute** — turn one room down, silence another, all live.
- More than two cameras allowed (with a gentle performance warning when you go higher).
- **Quick-add** a camera to a session that's already running, without interrupting the streams you're already listening to.

## Two looks

One app, two faces, switchable during setup and in Settings.

- **Playful** — the live monitor is a toy mixing desk. Every room is a plastic channel you can dress up: colour, cap, speaker, stickers. Muted rooms are taped over, lost rooms turn grey with a loose cable.
- **Plain** — the same controls and layouts as charts and faders, and nothing that moves by itself.
- **Any number of rooms** — one room fills the screen, more share it, and several video previews can be on at once.
- **Phone, tablet and desktop** — the desk uses the space it gets.
- **App icon and splash follow the look** (Android, can be turned off).

| Dress up a room | Last night, Playful | Last night, Plain |
| :---: | :---: | :---: |
| <img src="docs/screenshots/playful-dress-up.png" width="250" alt="Choosing plastic, speaker, fader, sticker and what is stuffed into the speaker when the Nursery is muted"> | <img src="docs/screenshots/playful-sessions.png" width="250" alt="Sessions as cassettes; under the latest one the tape of each room, spliced where the Nursery dropped for 40 seconds"> | <img src="docs/screenshots/plain-sessions.png" width="250" alt="The same nights as a list, the latest as a timeline per room"> |

<img src="docs/screenshots/playful-tablet.png" width="780" alt="The Playful monitor on a tablet with three rooms side by side">

## Audio-first by design

- **Headphones or the car switch off? Your choice** — the rooms go on playing from the phone, or go quiet. Monitoring itself never stops because a Bluetooth device left (Android).
- **Audio-only by default** — video decoding is turned off (`vid=no`) to save CPU and battery, which is what matters for an all-night monitor.
- Optional **video preview per room**, one tap on the room's camera key, for when you want to peek, several at once if you like. It stays off unless you ask for it, and pauses while the app is in the background.
- **Zoom and position are remembered per camera** — pinch or double-tap a picture on the monitor or in full screen, and drag to move. The next session opens on the same spot.

## Overnight reliability — never silently dies

The whole point: you fall asleep trusting it's still listening.

- **Auto-reconnect** with exponential backoff and retry-forever — a dropped stream comes back on its own.
- **Zombie-stream detection** catches connections that are TCP-open but silently dead and forces a real reconnect.
- **Live-edge catch-up** — every stall leaves a little backlog; the player quietly speeds up (pitch-corrected) until it's back at the live edge, and only rebuilds the connection if the backlog is too big to trim.
- **Realtime or Buffered** — lowest delay that plays straight through jitter, or a jitter buffer of your chosen depth that never interrupts on a flaky WiFi.
- **WiFi-drop detection** and **stream liveness verification** so a flaky network doesn't leave you listening to nothing.

## Android background operation

- **Foreground service** with a persistent notification so Android won't kill the app while you sleep.
- **Lock-screen media controls** and a **wakelock** to keep the CPU alive through the night.
- **Six-step setup** that starts with your look and ends with a sound check, so you hear every room before you rely on it. You can run it again from Settings.
- Guided **battery-optimization** and **notification permission** prompts to get past OEM power management.
- **Auto-resume** monitoring after an app or device restart.
- **Tells you when Android ended the app** — a loud alert instead of a notification that still says "Listening".

## Health & observability

Know it's working — and know why if it isn't.

- **Last night at a glance** — every session as a cassette or a chart, with a timeline per room that shows when it dropped and how long it was gone.
- **What happened, in plain words** — open a session for the full log: connection lost, trying again, back again. Up to 100 sessions are kept.
- **Never a false all-clear** — a room that is connected but silent, muted or turned down to 0 is named as such in the app and in the notification.
- **Active-session mini-bar** that keeps the current session in reach as you move between tabs.
- **Live log viewer** with filtering and color-coded severity.
- **Local notifications** when a stream runs into trouble.

## Audio activity at a glance

See sound without turning the volume up.

- A **real level meter** per camera, measured from the decoded audio itself: a second, silent decoder taps each stream and reads its true loudness. It learns how quiet the nursery normally is and shows how far above that the sound is right now — no per-camera calibration, no false glow from a noisy microphone.
- **Speakers that light up with the sound** in Playful, a live level bar in Plain, and the words next to it: quiet, some noise, loud. A cry reads from across the room, and a steady hum stays dark.
- The **last 60 seconds** of that same level, with everything above your trigger lit, so you can see what happened while you dozed.
- One **sensitivity slider** in Settings that sets how far above the room's quiet level a room lights up.

## Connectivity flexibility

- Local console address **plus an optional remote-URL fallback** (VPN / Tailscale) — configurable per console and per camera. It tries local first, then remote, so you keep working on the road.
- **RTSPS by default**, with a plain-RTSP option when you need it.
- **Quality selection** — defaults to the lowest stream since the audio is identical across qualities, saving bandwidth and battery.

## Persistence & UX

- **Your order on the monitor** — hold a room and drag it to another place, or use **Reorder** in its menu. It is the same order as "Your order" in the camera list.
- **Dress up each room** — plastic, speaker, fader and a sticker: one of ours, any emoji, or a photo you crop yourself.
- **Copy settings to another phone** — the look, the order and dress of the rooms, and if you like the cameras too, as a QR code from phone to phone or as a file. With the cameras in it, whoever has the code or the file can listen in.
- **Sort the camera list your way** — drag it into your own order, or sort A to Z, by recently used, or by most used in the last 7 days (3 to 90).
- **Volume and mute persisted** across restarts.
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
- The app log is at `/tmp/rtsp_mixer.log`, and in the app under the log tab.
