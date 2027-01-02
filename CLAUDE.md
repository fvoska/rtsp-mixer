## Project

**Roomtone**

A baby monitor app that connects to Unifi Protect cameras, extracts audio from RTSP streams, and lets a parent listen to two rooms simultaneously with per-camera volume mixing and optional video preview. Designed to run reliably overnight on Android with the screen off — something the Unifi app and VLC can't do.

**Core Value:** Reliable overnight audio from two baby cameras that never silently dies — the parent must be able to trust it's still listening when they fall asleep.

### Constraints

- **Platform**: Android primary, web nice-to-have — Flutter is the candidate framework
- **Network**: Same LAN only — no need for cloud relay or remote tunneling
- **Audio only by default**: Video decoding disabled at runtime (`vid=no`). Optional video preview toggle available but auto-suspends 30 s after the app is backgrounded/screen off (`_pictureGrace` in `MonitoringScreen`), so a quick return finds the pictures still on.
- **Reliability**: Must survive 8+ hours unattended — auto-reconnect is non-negotiable
- **Background**: Android must not kill the app — foreground service with persistent notification

## Technology Stack

## Recommended Stack
### Core Framework
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| Flutter | 3.47.5 (pinned in CI and the session hook) | Cross-platform app framework | Only viable option that covers Android (primary) + web (nice-to-have) with strong native interop for audio/foreground services. React Native's RTSP ecosystem is worse. Native Android-only kills the web goal. |
| Dart | 3.12+ | Application language | Comes with Flutter. Strong async/stream primitives fit the event-driven architecture (WebSocket listeners, audio streams). |
### RTSP Audio Playback
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| media_kit | ^1.2.6 | RTSP stream connection and audio decoding | Built on libmpv (which uses FFmpeg internally). Supports RTSP natively, handles multiple simultaneous Player instances, and provides volume control per-player. This is the core of the app. |
| media_kit_video | ^1.2.6 | Video rendering for optional preview | Provides `Video` widget and `VideoController`. Used for optional video preview toggle — off by default, video disabled via `vid=no` mpv property. |
| media_kit_libs_video | ^1.0.6 | Full native libraries (FFmpeg with RTSP demuxer) | **Must use video libs, not audio-only.** The `media_kit_libs_audio` build strips the RTSP/RTSPS demuxer (`Unknown lavf format rtsp` error). The video libs include all protocol demuxers. Video decoding is disabled at runtime via `vid=no` to save CPU. |
### Background Execution
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| flutter_foreground_task | ^11.0.3 | Android foreground service with persistent notification | Most actively maintained foreground service package. Supports two-way communication between service and UI isolate. Auto-resume on boot. Provides `mediaPlayback` foreground service type required by Android 14+. |
| audio_service | ^0.18.19 | Media session integration (lock screen, notification controls) | Integrates with Android's MediaSession for play/pause/volume on lock screen and notification area. Provides WAKE_LOCK. Complements flutter_foreground_task for the media playback use case. |
### Unifi Protect API Integration
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| dio | ^5.11+ | HTTP client for Protect API | Industry-standard Flutter HTTP client. Supports interceptors for auth token refresh, cookie management, and self-signed certificate handling (Unifi consoles use self-signed certs). |
| web_socket_channel | ^3.0+ | WebSocket client for real-time events | Dart-native WebSocket implementation. Connects to Protect's `wss://` updates endpoint for smart detection events (baby crying). |
| flutter_secure_storage | ^11.2+ | Credential storage | Stores Unifi Protect API key. On macOS without signing, falls back to in-memory storage (see memory note). **Not used on Linux**: its Linux backend keeps every value in one keyring blob and lost the login on rewrite, so `LinuxStorageBackend` (`lib/core/storage/linux_storage.dart`) puts `api_key`/`manual_cameras`/`peer_cameras` in the keyring (one item each, via `secret-tool`) and everything else in `~/.config/roomtone/config.json`. Under `flutter test` Linux keeps the plugin so tests never touch the real config/keyring. |
| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/proxy/protect/integration/v1/cameras` | GET | List cameras (X-API-Key auth) |
| `/proxy/protect/integration/v1/cameras/{id}/rtsps-stream` | GET | Get RTSPS URLs per quality (high/medium/low) |
| `/proxy/protect/api/bootstrap` | GET | Full NVR data — **does NOT work with X-API-Key** (returns 500), needs cookie auth |
| `wss://.../proxy/protect/ws/updates?lastUpdateId=X` | WS | Real-time smart detection events |
- RTSPS URLs use per-channel aliases (e.g. `rtsps://{nvr_ip}:7441/{alias}?enableSrtp`), NOT camera IDs
- Get aliases from the `/cameras/{id}/rtsps-stream` integration endpoint
- RTSP must be enabled per-camera in Unifi Protect settings (Advanced > RTSP)
### UI Framework
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| Flutter Material 3 | (built-in) | UI components | Default Flutter UI. Simple app with sliders, lists, and status indicators. No need for a custom design system. |
### State Management
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| riverpod | ^3.4+ | Application state management | Handles async state well (stream connections, API responses). Provider-based architecture maps cleanly to this app's needs: auth state, camera list, player state, volume levels, connection status. |
### Audio Level Metering
| Technology | Version | Purpose | Why |
|------------|---------|---------|-----|
| PCM tap level metering (`ao=pcm` → named pipe) | -- | Visual audio activity indicator | The prebuilt media_kit FFmpeg has NO audio analysis filters on ANY platform: the Android build is configured with `--disable-filters` and re-enables only `overlay`/`equalizer` (verified by reading the `libmpv.so` configure string), and macOS lacks `ebur128`/`astats`/`aformat` too. Encoded AAC bitrate barely tracks loudness (near-CBR). So the meter is a SECOND, silent mpv `Player` per camera (`PcmLevelTap`, `lib/features/monitoring/services/pcm_level_tap.dart`) with `ao=pcm`, `ao-pcm-file=<FIFO>`, `audio-format=s16`, `audio-channels=mono`, `audio-samplerate=48000` (the rate sets how fast the meter starts: mpv's `ao_pcm` writes nothing until 65536 samples have queued, i.e. 8.2 s at 8 kHz vs 1.4 s at 48 kHz — do not lower it), plus `demuxer-lavf-probe-info=nostreams` to skip the 2-5 s stream probe; Dart reads the FIFO non-blocking through libc FFI (`PcmFifo`) every 250 ms (on Windows the same `PcmFifo` API is a Win32 named pipe `\\.\pipe\roomtone-<pid>-tap-<id>` via kernel32 `CreateNamedPipeW` + `PIPE_NOWAIT`, since mpv's `ao_pcm` opens its file with a plain `CreateFileW`) and `PcmLevelMeter` computes short-term RMS in dBFS. `AudioLevelTracker` turns that into a noise-floor-relative 0..1 level (rolling 5-min floor/ceiling, fast attack / slow release) that drives the card border, level bar and 60 s waveform. Every tap has a pipe name of its own, never reused while the app runs: the tap it replaces is still shutting down and deletes its pipe last, which under a shared name blinded the new one for good (`pcm_level_tap_test.dart` runs this on the real mpv where libmpv is installed). If the tap cannot start (no FIFO support, console refuses the extra session) the level falls back to the `audio-bitrate` proxy; the main player is never touched. `audio-pts` tracks stream flow (silence detection). |
### Supporting Libraries
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| connectivity_plus | ^7.3+ | Network connectivity monitoring | Detect WiFi disconnection for auto-reconnect logic |
| flutter_local_notifications | ^22.3+ | Push notifications | Cry detection alerts when app is in background |
| wakelock_plus | ^1.2+ | Keep CPU awake | Prevent deep sleep during audio playback overnight |
| logging | ^1.3+ | Structured logging | Debug overnight connection issues after the fact |
## Alternatives Considered
| Category | Recommended | Alternative | Why Not |
|----------|-------------|-------------|---------|
| RTSP playback | media_kit | vlc_flutter / flutter_vlc_player | Less maintained, no audio-only variant, heavier binary size. media_kit's libmpv is more reliable for audio-only RTSP. |
| RTSP playback | media_kit | ffmpeg_kit_flutter_new | FFmpegKit is a command-line tool wrapper, not a player. Good for transcoding/processing but wrong abstraction for real-time audio playback. Would require piping FFmpeg output to a separate audio player. |
| RTSP playback | media_kit | Raw FFmpeg via platform channels | Too much native code to maintain. media_kit already wraps libmpv/FFmpeg properly. |
| Audio mixing | Two media_kit Players | Manual PCM mixing with flutter_pcm_sound | Unnecessary complexity. Two independent Player instances with per-player volume IS the mixer. The OS audio subsystem handles the actual sample mixing. |
| Foreground service | flutter_foreground_task | flutter_background_service | flutter_foreground_task is more actively maintained, better documented, and explicitly designed for foreground services rather than generic background execution. |
| State management | riverpod | bloc | BLoC is more boilerplate for an app this size. Riverpod's async providers map better to stream-based state. |
| HTTP client | dio | http | dio has interceptors (needed for auth token management) and better error handling. The built-in `http` package is too bare-bones for API client work with cookies and retries. |
| Protect API | Custom Dart client | Port hjdhjd/unifi-protect to Dart | Full port is overkill. We need ~5% of that library's functionality. Better to implement just the endpoints we need, referencing the TypeScript source. |
## Web Platform Limitations
- **Android:** Full functionality. media_kit uses libmpv natively for RTSP.
- **Web:** Cannot play RTSP streams. Would require a server-side proxy converting RTSP to HLS/WebSocket, adding 5-30 seconds of latency. This defeats the purpose for a baby monitor.
## Installation
# Core dependencies
# Dev dependencies
## Key Version Constraints
| Constraint | Reason |
|------------|--------|
| Flutter >= 3.44.0 / Dart >= 3.12.0 | Required by flutter_foreground_task 11.x, go_router 18.x and record 7.x |
| Kotlin Gradle plugin 2.3.20 | Flutter 3.47's template version; configured in `android/settings.gradle.kts`. Kotlin 2.2+ removed the `kotlinOptions {}` block — `android/app/build.gradle.kts` uses `kotlin { compilerOptions { jvmTarget } }` |
| Gradle >= 8.14.0 | Required by the Flutter 3.47+ Gradle plugin (the release runner tracks Flutter `stable`; 8.13 broke the v1.13.0 APK build). Wrapper pinned in `android/gradle/wrapper/gradle-wrapper.properties`. |
| AGP 8.11.1 | Hard minimum of the Flutter 3.47+ Gradle plugin. Deliberately NOT yet on AGP 9 (Flutter's template default): AGP 9 switches to built-in Kotlin and the new DSL, a migration that must be verified with a real Android build. Set in `android/settings.gradle.kts`. |
| Android minSdk >= 24 | Flutter default; also required by record_android, flutter_secure_storage 11 and flutter_local_notifications 22 |
| Android targetSdk >= 34 | Required for foreground service type declarations |
## Sources
- [media_kit on pub.dev](https://pub.dev/packages/media_kit) -- v1.2.6, verified 2026-04-01
- [media_kit GitHub](https://github.com/media-kit/media-kit) -- RTSP support, multiple player instances, audio-only libs
- [flutter_foreground_task on pub.dev](https://pub.dev/packages/flutter_foreground_task) -- v9.2.2, verified 2026-04-01
- [hjdhjd/unifi-protect GitHub](https://github.com/hjdhjd/unifi-protect) -- v4.28.0, TypeScript reference implementation for Protect API
- [unifi-protect API docs](https://github.com/hjdhjd/unifi-protect/blob/main/docs/ProtectApi.md) -- Bootstrap, WebSocket, authentication
- [unifi-protect events source](https://github.com/hjdhjd/unifi-protect/blob/main/src/protect-api-events.ts) -- Binary WebSocket protocol reference
- [Unifi Protect RTSP community thread](https://community.ui.com/questions/Access-UniFi-Protect-camera-RTSP-stream/b1ba4c62-0764-4223-80d0-650768b0f87f) -- RTSPS port 7441, RTSP port 7447
- [Ubiquiti Protect Webhooks](https://help.ui.com/hc/en-us/articles/25478744592023-Send-UniFi-Protect-Alerts-to-Web-Services-using-Webhooks) -- Alternative to WebSocket for smart detection
- [audio_service on pub.dev](https://pub.dev/packages/audio_service) -- Background audio with media notification
- [flutter_pcm_sound GitHub](https://github.com/chipweinberger/flutter_pcm_sound/) -- Evaluated but not recommended (unnecessary for this architecture)
- [Browser RTSP limitations](https://www.red5.net/blog/how-to-use-rtsp-protocol-in-browsers/) -- Why web cannot play RTSP directly

## Conventions

### Commits and PR titles — Conventional Commits (release-please)

Releases and the CHANGELOG are generated by release-please from commit messages on `main`. PRs are **squash-merged with the PR title as the commit message**, so the PR title is what release-please parses — a non-conventional title means the change is silently dropped from the CHANGELOG and version bump.

- **PR titles MUST be Conventional Commits formatted**: `type(scope): description`, e.g. `feat(help): add setup guides`. This is the single most important rule.
- **Creating a PR — always derive title and description from the whole branch:**
  1. Before opening any PR, review ALL commits on the branch with `git log --oneline main..HEAD` (and optionally `git diff main...HEAD --stat` to see the full changeset). The FIRST commit is often only a plan or a preparation and MUST NOT be used as the title just because it comes first.
  2. Compose the PR title as a single Conventional Commits line (`type(scope): description`) describing the OVERALL change across all commits — the type reflects the substantive change (a feature PR is `feat(...)` even if the first commit is `docs:`/`test:`/`chore:`).
  3. Compose the PR description to summarize the whole diff and all meaningful commits, not just one.
  4. ALWAYS pass an explicit title AND body to the PR-creation tool (`gh pr create --title ... --body ...`, or the GitHub MCP `create_pull_request` with explicit `title` and `body`) — never omit them and let GitHub default them from the first commit.
  5. If a PR was already opened with a default title/description, update it (`gh pr edit --title ... --body ...`) rather than leaving it.
- Individual commit messages must follow the same format (CI lints both via `.github/workflows/conventional-commits.yml`; config in `commitlint.config.mjs`).
- Allowed types (mirrors `release-please-config.json`): `feat`, `fix`, `perf`, `refactor`, `docs`, `chore`, `build`, `ci`, `style`, `test`, `revert`.
- `feat` bumps the minor version, `fix`/`perf` bump the patch; a `!` after the type (e.g. `feat!:`) marks a breaking change and bumps the major version.

### Defensive error handling — streams must never break

This is a baby monitor. Parents fall asleep trusting it. **No exception may kill a running audio stream.**

- Wrap all non-critical operations (metadata polling, UI updates, filter setup, property reads) in try/catch. Log the error with `appLog` and continue.
- Only propagate exceptions that genuinely prevent the stream from functioning (e.g., failed `player.open()`).
- Never call `setProperty` with a filter/value that hasn't been verified to work on this FFmpeg build. If a filter might not exist, catch the async failure via the error stream and recover.
- State update failures (e.g., index out of range during a poll) must not bubble up — catch, log, skip.
- Prefer degraded functionality over crash: if a feature (metering, debug info, video toggle) fails, disable that feature silently and keep audio playing.

### media_kit FFmpeg build limitations

The prebuilt `media_kit_libs_video` (macOS) ships a stripped FFmpeg. These are **known missing**:
- Audio filters: `ebur128`, `astats`, `aformat`, `stereotools`, `pan` (via lavfi)
- The `lavfi` wrapper cannot pass `|` characters via `setProperty` — mpv parses them as filter chain separators before FFmpeg sees them. Neither `\|`, `[...]` quoting, nor `graph="..."` quoting works.
- L/R stereo panning is **not currently implemented** due to the above. Deferred to a future phase (may require custom FFmpeg build).

Do NOT attempt to use lavfi audio filters without first verifying they exist in the build. A failed filter via `setProperty` kills the audio stream asynchronously (mpv error: "Audio filter initialized failed!" → "No video or audio streams selected").

Anything that needs decoded audio (metering, analysis) goes through a separate, disposable `Player` (see `PcmLevelTap`), never the one the parent is listening to — a failure there costs a feature, not the stream.

Paired phone cameras (`CameraSource.peer`, `lib/features/peer/`) stream constant-bitrate PCM16 WAV over HTTP, so the bitrate proxy is blind for them: the tap is their primary meter as well (except on mobile data, see below), and the fallback is the dBFS the host phone measures on its own microphone (`/roomtone/v1/status` → `LevelSource.host`), never the bitrate. The same status poll carries the host's battery (`battery: {percent, plugged}`, read via `battery_plus` on the host, optional on the wire so older hosts still pair) into `CameraAudioState.hostBattery` for the card's chip and low-battery warning; it is a courtesy readout and must never affect the stream.

FFmpeg's log is shared by all players in the process, and libmpv hands it to the player created first. media_kit turns its `tcp: …` lines into errors of that player, so they may be about any room: `mayConcernAnotherRoom` filters them before anything restarts a stream.

### Live edge, latency and stream modes

A live stream's demuxer packet cache can only grow: mpv reads as fast as the network delivers and plays at exactly 1x, so every stall (Doze, audio-focus duck, WiFi hiccup, the NVR's start-up burst) leaves a backlog that nothing drains. Facts verified against the mpv manual, do not re-derive them:

- With `cache=yes`, `demuxer-readahead-secs` is **ignored** (`cache-secs`, default ~1000 s, wins); only `demuxer-max-bytes` bounds the cache. Keep that cap generous so a backlog stays *visible* in `demuxer-cache-duration` instead of backing up into the TCP socket.
- media_kit sets `cache-on-disk=yes` on every player; `_applyPlaybackTuning` pins it to `no`.
- A weak WiFi does not slow a stream down, it stops it: TCP doubles its wait with every packet lost again (0.2 s, 0.4 … 6.4), so nothing comes for 6, 13 or 27 s and then all of it at once. That connection is fine again. `DriftWatchdog` therefore skips (`drop-buffers`, live within half a second) and reconnects only when that did not help.
- After an outage TCP may wait as long again although the way is free. `StallBreaker` tries the way itself while nothing arrives and has the room reconnected the moment it is open. When the way was never gone the fault is at the camera or the console; a new connection would only add a gap.
- The sound has a connection of its own that asks for nothing else (`allowed_media_types=audio`, `_soundOnlyFor`); with `vid=no` alone the picture is still sent, a hundred times the data. The meter does the same. A camera that cannot be opened that way is asked for everything (`_noteOpened`). A picture is a separate player (`PictureStream`), so it can neither delay nor interrupt the sound. Never put the two back into one stream.
- The quality is that of the picture only (`pictureSource`); the sound always stays on the smallest stream, as all of them carry the same sound. `AppSettings.qualities` holds what somebody chose, by camera id; a camera missing there is on Auto. `AutoQuality` begins with the best, gives way when the picture falls behind or any room loses sound, and waits longer after every step up that failed. With battery saver or mobile data Auto is the smallest. Never let a change of quality reopen the sound.
- Skips and stalls are written down with `missedDetail`: that sound was never heard, so the session counts it as a drop although the connection held.
- Catch-up is a `speed` nudge (`DriftWatchdog`, `lib/features/monitoring/services/drift_watchdog.dart`): `audio-pitch-correction` auto-inserts mpv's **built-in** `scaletempo2` (mpv C code, not an FFmpeg lavfi filter, so the stripped FFmpeg build is irrelevant). Past a 5 s limit it skips; stop+open is the last resort, never the first response to lag.
- `StreamMode.realtime`: `cache-pause=no` (a dropout beats a pause), lavf `fflags=+nobuffer`, trim to ~0.2 s. `StreamMode.buffered`: mpv's native jitter buffer, `cache-pause=yes` + `cache-pause-initial=yes` + `cache-pause-wait=<bufferedDelaySeconds>`, trim back to that depth.
- `audio-buffer` (the "Audio buffer" slider) is the decoded-sample buffer in front of the device. It is unrelated to the packet cache; never compare the two.

### Video preview gestures

`ZoomSurface` (`lib/features/monitoring/widgets/zoom_surface.dart`; used by `ToyPictureScreen`, the full screen of both looks, and by `CroppedPicture`, the pictures on the monitor) replaces `InteractiveViewer`, which loses to the page around it: `Scrollable` claims a vertical drag after 18 px (a scale needs 36), and while it moves it ignores new pointers on its content, so the second finger of a pinch never arrives. Hence the pinch follows raw touches through a global pointer route and holds the page; one finger pans only while the picture is zoomed and not at that edge. The view is stored as a scale plus a centre in fractions of the picture (`VideoView`), per camera id, under the storage key `video_views`. Never store pixels: the frame size differs between phone, tablet and orientation.

Always build the picture with `cameraVideo()` (`CameraPicture` on the monitor): media_kit's `Video` pauses its player when the app goes to the background and never resumes it.

The full screen names every other room at all times; only the keys fade. A tag leads to that room in place (`_id` in `ToyPictureScreen`), never by a new route, which would turn the phone upright and back. A room whose picture is off is lent one while it is looked at and gives it back when the screen moves on or begins to close (`LiveDeskActions.openPicture`), so that looking around leaves no traffic behind. A paired phone has no picture and its tag takes no touch.

### Looks

Two looks over one app: `AppLook.toy` ("Playful", a toy mixing desk) and `AppLook.plain`. Design: `docs/superpowers/specs/2026-12-28-toy-mixer-design.md`. States and wording come from `ChannelMood`, layouts from `MonitorLayout`, both shared by the looks; a channel only gets state and `RoomActions` and never touches a provider or player. Grey plastic means lost, masking tape means muted, a yellow display means attention: use them for nothing else. Every part of a channel is there in every shape and size: speaker (with sticker and muffler), bars of the last minute, name, words, fader and keys. Where space is short the fader gives way first, as most people leave it at 100 and use the volume of the phone; `channel_geometry_test.dart` and `plain_geometry_test.dart` check it. Idle motion stays at or below 10 frames a second and stops with reduced motion, battery saver and a hidden screen.

Pages around the monitor (settings, help, logs, session details, phones) are built from `lib/core/widgets/look_page.dart`: `LookPage` instead of `Scaffold` + `AppBar`, `LookGroup` instead of `Card`, `LookNotice` for errors, `lookDangerStyle` for buttons that take something away. These read the look from the theme. Buttons, switches, segments, list tiles and text fields are styled in `ToyTheme`/`AppTheme`, so leave their `style` and `border` alone. `test/features/look/pages_test.dart` sweeps every page in both looks; add new pages there.

### Themes and settings pages

`ThemeColors` (`lib/core/theme/theme_colors.dart`) holds what people picked: a `ColorTheme` and on top of it a hue, a strength, a main and a second colour. It is never a finished colour. `ToyColors.dressed` and `AppTheme.schemeFor` make those per mode, changing hue and colourfulness but never lightness (`Oklch`), so text stays readable; `theme_colors_test.dart` tries every background and many colours in all six modes. Without a choice both return the original themes, untouched.

`ToyColors.accent` is the main colour and can be anything. `ToyColors.yellow` means "needs attention" and never changes: use it for nothing else. The same goes for `StatusColors`, `error` and the grey of a lost room; the daylight ground keeps away from grey and yellow (`_apart`), Plain's main colour from the colours of trouble (`_calm`). `ToyMode.of` knows OLED by a ground of exactly `#000000`, so no other mode may have it. Outside the theme read `context.toy`, never `ToyColors.day` or `.night`: those are the originals.

The first level of the settings (`SettingsScreen`) is a card per page, and each says how things are set. A new setting goes on one of those pages (`/settings/...`, inside the tab), not on the first level. Sliders that change the theme hand it on when the finger lets go.

### Colours, stickers and cables

A `ToyPlastic` is one of seven named colours or any colour (`ToyPlastic.own`), which is moved away from grey, as grey means lost; `ChannelPalette` works out its edges and inks. A `ChannelDress` has one place for a sticker, an `emoji` or a `picture`; `copyWith` with one clears the other. A picture that comes off stays in `lastPicture`, one per room, and the dress-up screen offers it beside the picture that is worn. A picture is packed like a cover (below) at 160 px, white rim included, so that it travels with copied settings. The first ones were square JPEGs without that packing (`isCutSticker` is false) and are still worn. Open both only through `openSticker`, which refuses files that claim to be huge. Where the sticker is (`StickerSpot`) is kept in radii of the speaker from its middle, so it is right in every layout; it is painted below words and keys and never hides them.

A `cover` is a picture in place of the `muffler`, made in `PictureEditorScreen` (which also makes the stickers, `PictureUse`): a 224 px JPEG with its transparency packed beside it (`packCover`, `openCover`), as a PNG would be five times as long. `BackgroundRemover` asks ML Kit through `CutOut.kt` on Android (Play services load the model on first use; the ready-made plugin needs AGP 9) and falls back to `plainBackground`, so it works, less well, on every platform. It must never be needed: rubbing out by hand always works.

Cables to pictures come from `pictureWires`, which routes them clear of every other channel (`picture_wires_test.dart` checks all combinations). A channel draws only its own end (`wired`). Without a wire the cable bows over the edge and goes behind the channel (`ToyArt.cableLoop`, `looseLoop`): painted before the body, its rising half once more after it. No cable ends in the air.

The preview on the dress-up screen never shows the real room, only its volume and mute to begin with: its sound is made up (`sampleLevel`), and its plug can be pulled (`ChannelGeometry.plugReach`), which draws it as a lost room and says "Just a preview". Nothing done to the preview may reach a stream. On the monitor the cable shows the connection, and its plug is a quick way to remove the room (`ChannelGeometry.unplug`, `RoomActions.onRemove`): it always asks first, as a tap in the dark can land there. Once confirmed the room is in `LiveDeskActions.leaving`: the plug comes out, the channel fades (`LiveDesk`), and a timer, not the end of the animation, removes it, as no frame is drawn with the screen off. With reduced motion it goes at once. The Plain look has no plug and removes from the menu, with the same fade.

### Order of the rooms

The live monitor always shows rooms in the user's own order (`AppSettings.cameraOrder`), whatever the picker sorts by: sorted by use, faders would change places from night to night. Only the view is ordered (`MonitoringScreen._roomsOf`); the notifier's list keeps the order rooms were started in, so look a room up by id, never by its place on screen. `LiveDesk` moves channels; a channel puts the `lift` it is given behind its keys and fader, so that holding one of those never lifts it.

### Hidden cameras

`AppSettings.hiddenCameras` holds cameras of the console that are left out wherever rooms are chosen. Offer rooms from `orderedCamerasProvider`, which leaves them out; `CameraState.cameras` and `everyCameraProvider` keep all of them, for names, colours (a default colour goes by the place among all cameras) and the order. A hidden camera is never selected: `CameraNotifier` takes it out of the choice and out of `groupRooms`, so nothing plays that no list shows. For the same reason a room of the running session (`roomsInUseProvider`) cannot be hidden, as the choice is what a restart resumes with. Cameras added on the phone are removed, never hidden.

### Landing page and what the app opens with

`lib/features/landing/`. It is called landing page in the settings and in code, "Home" in the tab bar, and its title is "Roomtone". `AppSettings.startPage` (home cameras unless changed) says where a start leads; `SetupGate._opening` decides it once, and what was running when the app closed, listening or sharing, comes first. Opening never starts anything. `RoomGroup.cameras` and `.phones` each remember the rooms they last listened to (`CameraNotifier.rememberRooms`, called by `SessionStarter`); `chooseGroup` switches between them and must never be called while a session runs. A choice with one camera in it counts as cameras, so somebody who mixes both keeps the mix. The page only warns when something is wrong; keep it that way.

The card of the running session lists the rooms (`RunningRooms`): words and bars as on the monitor, in its order (`roomOrderProvider`), no controls. The same card under Sessions has no rooms.

### After an update

`WhatsNew` (`lib/features/about/providers/whats_new_provider.dart`) shows `/whats-new` once, on the first start after an update. The words are the entries of `CHANGELOG.md` without scope and links (`newsSince`), so the title of a `feat`, `fix` or `perf` PR is read by parents: write it for them. `MainShell` asks once per run and pushes the page over the app. It never stands before a session or microphone that goes on by itself; then it waits for another start. `last_version` is written when the page was handed out, and by `SetupGate` on a new install and after signing out, which empties the storage: neither is an update.

`UpdateWatch` (`lib/core/services/update_watch.dart`) looks for a newer release at the start, every 6 hours on screen and on coming back, never with the screen off. A failed check leaves what is known. The strip shows `offered`, About shows `newer`, which a dismissed strip does not hide.

### Paired phones through a VPN

A VPN carries no broadcast, so discovery finds nobody there. A host therefore tells all its addresses (`localAddresses`, sorted Wi-Fi, VPN, mobile; read again every 10 s) in the QR code, in `/pair` and in `/status`, never in the open `/info`. The monitor keeps them (`ProtectCamera.peerAddresses`), and `findPeer` tries all at once; only an answer with the right host id counts, as a stranger may have the same private address, and only then is the pairing code sent. Tell the kind of an address by its interface, never by its number: carriers use 100.64.0.0/10 like Tailscale. When either phone is on mobile data the URL gets `format=ulaw` (`peerUrlInFormat`; never save that URL) and there is no meter tap: that is 101 instead of 334 MB an hour, measured on a tailnet. `PeerHostServer` must not write to a socket while a flush is on its way, `dart:io` throws then; what comes meanwhile waits in the listener.

### Feature list and store pictures

`docs/features/features.json` is the one list of what the app does on which platform, with the words that stores and the website use; the skill `app-features` keeps it. Its stored words stay unless they are no longer true. `android-screenshots` draws the pictures and videos for Google Play and the website from `tool/screenshots/android`. Both store what a run found (`docs/features/state.json`, `docs/features/pictures/`), so the next one only looks at what changed: never edit those two by hand, except `no_picture`. Rooms and nights in all pictures are made up in `tool/screenshots/stage.dart`.

### Copying settings

`lib/features/transfer/`: `SettingsBundle` is what goes to another phone, as a JSON file or directly over the WiFi (`SettingsLink`). For the latter one QR code (`SettingsTicket`) holds the addresses of the phone that gives, a port, an id and a fresh AES-256-GCM key; the other phone fetches the whole file from there, sealed with that key, which never crosses the network. The offer lasts as long as the code is on screen, until it was fetched. Never log a ticket or a code, and never put settings into the code itself: they do not fit. A bundle is input from outside: `tryParse` never throws, limits the size, and takes only addresses a camera can have. A new setting travels with `AppSettings` by itself; anything else that is worth copying has to be added to the bundle. Never include sessions, paired phones (their token is for one phone) or volumes, and never log a bundle: it can hold the API key. `SettingsTransfer.apply` refuses while listening.

### The bars of the last minute

Always through `levelBars(history, count, total: levelSamples)`. Bars are tied to the running number of a sample, not to its place in the window; otherwise every new sample shifts the borders and bars change height while they move.

### Starting, stopping, restarting

Everything that opens or closes players goes through `AudioPlayerNotifier._runLifecycle`. Code outside it uses `SessionStarter` to start and stop, never `startMonitoring` or `stopMonitoringAndCleanup` directly. Two of these steps at once leave a player nobody owns, which keeps sounding after Stop. Every surface that names the state of a session uses `sessionStatusOf`/`monitorTitle`; a connected room that sends no sound is `SessionStatus.silent`, not healthy.

A start puts every chosen room into the state as `connecting` before the first one opens, and connects them one after the other through `_connectCard`, which writes onto the card that is there by then. Never replace the whole list afterwards: rooms may have been muted, removed or added meanwhile.

### Logs

Everything goes through `appLog`, which takes passwords, tokens and stream keys out (`withoutSecrets`) before anything is shown, stored or handed on; add a pattern there when a new kind of secret can end up in a line. While a session runs `SessionLog` also writes every line to a file of its own (`session_logs/<id>.log`, the last 30, middle cut out beyond 600 KB) and goes on with it when the app was ended and resumes. It must not use `appLog` itself. `SessionPulse` adds the state of every room every 5 minutes and says when the app stood still. `sessionReport` is what a session saves to a file.

### Phone turned down

`lowVolumeProvider` holds the media volume of the phone (`MediaVolume.kt`, Android only) while it is below 20 %, and null otherwise or when the setting is off. Every surface that says "Listening" takes it: `DeskReading.of` and `monitorTitle` (`lowVolume:`). A lost or silent room is said first, and rooms muted on purpose are not a warning. The app never changes the volume itself; it only shows the slider of the phone. `VolumeAlert` notifies once, after 20 s, and only while the app is not on screen.

### Media keys and lost audio devices

A car or a pair of headphones sends "pause" or "stop" as it switches off, and audio_service delivers it like a key someone pressed. `OutputGuard` (`lib/features/monitoring/services/output_guard.dart`) tells the two apart by the device leaving within 10 s of the key, before or after (and ignores the "play" many cars press as they connect, which Android reports as the same key); `AppSettings.outputLoss` then decides. A lost device must never end monitoring. The notification's own Stop is a custom action (`MonitoringAudioHandler.stopAction`) so that it is never mistaken for a device's stop key.

### Authentication

Uses the official Protect integration API with `X-API-Key` header (not cookie/CSRF login). The bootstrap API (`/proxy/protect/api/bootstrap`) does NOT accept API key auth — returns 500.

## Architecture

Architecture not yet mapped. Follow existing patterns found in the codebase.

## Old planning files

`.planning/` holds the plans, research and summaries from when this project was run with GSD, a planning workflow that is no longer used. They are kept as a reference for why things were built the way they are. Do not update them or add to them, and where they disagree with the code or this file, they are out of date.
