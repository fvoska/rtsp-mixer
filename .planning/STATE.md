---
gsd_state_version: 1.0
milestone: v1.0
milestone_name: milestone
status: executing
stopped_at: Phase 4 UI-SPEC approved
last_updated: "2026-12-29T09:15:00.000Z"
last_activity: 2026-12-29 -- Quick task 261229-cgf: meter survives a stream change, picture quality remembered, Auto by default
progress:
  total_phases: 4
  completed_phases: 3
  total_plans: 12
  completed_plans: 7
  percent: 58
---

# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-04-01)

**Core value:** Reliable overnight audio from two baby cameras that never silently dies
**Current focus:** Phase 04 — reliability-overnight-monitoring

## Current Position

Phase: 04 (reliability-overnight-monitoring) — EXECUTING
Plan: 1 of 5
Status: Executing Phase 04
Last activity: 2026-12-28 -- Phase 05 (toy-mixer) built and reviewed; the checks on a real phone in 05-SUMMARY.md are open

Progress: [█████░░░░░] 50%

## Performance Metrics

**Velocity:**

- Total plans completed: 0
- Average duration: --
- Total execution time: 0 hours

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| - | - | - | - |

**Recent Trend:**

- Last 5 plans: --
- Trend: --

*Updated after each plan completion*
| Phase 01 P01 | 4min | 2 tasks | 75 files |
| Phase 01 P02 | 5min | 2 tasks | 14 files |
| Phase 02 P01 | 5min | 2 tasks | 8 files |
| Phase 02 P02 | 3min | 2 tasks | 5 files |
| Phase 03 P01 | 3min | 2 tasks | 6 files |
| Phase 03 P02 | 4min | 3 tasks | 4 files |

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- [Roadmap]: 4 phases derived from requirements -- Foundation/Auth, Streaming, Android Background, Reliability
- [Roadmap]: macOS desktop (PLAT-01) in Phase 1 for rapid dev iteration; Android device (PLAT-02) deferred to Phase 3 with foreground service work
- [Roadmap]: Cry detection, audio level meters, and per-camera listening modes confirmed as v2 scope
- [Phase 01]: Skipped riverpod_generator/riverpod_lint due to Dart 3.9.2 analyzer conflicts; manual providers until ecosystem catches up
- [Phase 01]: Used ThemeData.dark(useMaterial3: true) constructor per Flutter 3.35 deprecation
- [Phase 01]: Used validateStatus in Dio for cleaner CSRF retry control flow
- [Phase 01]: LoginScreen uses callback parameter for auth, to be wired to Riverpod in Plan 03
- [Phase 01]: Used manual Riverpod providers (AsyncNotifier) due to riverpod_generator Dart 3.9.2 incompatibility
- [Phase 01]: GoRouter-Riverpod bridge via _AuthChangeNotifier with ref.listen for refreshListenable
- [Phase 02]: Used audio-only media_kit_libs variants to minimize binary size and CPU usage
- [Phase 02]: Pan filter uses mono-to-stereo lavfi format compatible with mpv af property
- [Phase 02]: Used ConsumerStatefulWidget for MonitoringScreen to trigger startMonitoring in initState
- [Phase 02]: Sliders disabled when camera is not playing, LinearProgressIndicator during connecting state
- [Phase 03]: Removed isSticky from AndroidNotificationOptions -- not in flutter_foreground_task 9.2.2 API
- [Phase 03]: eventAction set to nothing() -- monitoring uses no periodic TaskHandler polling
- [Phase 03]: Renamed updateMediaItem to setCameraNames to avoid BaseAudioHandler signature conflict
- [Phase 03]: audio_service configured with androidStopForegroundOnPause to minimize dual-notification issue

### Pending Todos

None yet.

### Quick Tasks Completed

| ID | Date | Slug | Summary | Plan |
|----|------|------|---------|------|
| 260514-siv | 2026-05-14 | session-history | Persist last 10 sessions to `sessions.json`; shell-based bottom NavigationBar with IndexedStack (Monitor/Sessions/Logs) keeps audio running across tabs; ActiveSessionBar mini-player; Stop moved to FAB; `startMonitoring` made idempotent | [PLAN](quick/260514-siv-session-history/260514-siv-PLAN.md) · [SUMMARY](quick/260514-siv-session-history/260514-siv-SUMMARY.md) |
| 260516-vgb | 2026-05-17 | allow-more-than-2-cameras-with-performan | Drop hard 2-camera cap (`canStartMonitoring` now requires only `selectedIds.isNotEmpty`); add `hasPerformanceRisk` getter; remove `toggleCamera` silent-reject branch; idle picker shows tertiary-container warning banner when selection > 2; live monitoring toolbar shows compact warning Chip when active count > 2 | [PLAN](quick/260516-vgb-allow-more-than-2-cameras-with-performan/260516-vgb-PLAN.md) · [SUMMARY](quick/260516-vgb-allow-more-than-2-cameras-with-performan/260516-vgb-SUMMARY.md) |
| 260524-ffx | 2026-05-24 | guard-android-only-call-sites-for-window | Add `!kIsWeb && Platform.isAndroid` guards so `flutter build windows` compiles; two-layer guarding — `ForegroundServiceManager` and `audioHandlerProvider` are internal no-ops on non-Android, and direct `FlutterForegroundTask.*` call sites in `main.dart`/`app.dart`/`monitoring_screen.dart` are gated explicitly; Android behavior unchanged | [PLAN](quick/260524-ffx-guard-android-only-call-sites-for-window/260524-ffx-PLAN.md) · [SUMMARY](quick/260524-ffx-guard-android-only-call-sites-for-window/260524-ffx-SUMMARY.md) |
| 260720-mrc | 2026-07-20 | manual-rtsp-cameras | Open the app to non-Unifi users: `CameraSource {unifi, manual}` + `ProtectCamera.manual()`; manual RTSP cameras persisted locally (`manual_cameras`) and composed with Unifi cameras in `CameraNotifier`; `AuthMode {unifi, manual}` + `skipUnifi()` + persisted `auth_mode`; login-screen skip action; idle-picker Add-RTSP-camera dialog, delete, and `CameraSourceBadge` shown only when sources are mixed; manual URLs played verbatim (skip Unifi RTSPS↔RTSP rewrite) | [PLAN](quick/260720-mrc-manual-rtsp-cameras/260720-mrc-PLAN.md) · [SUMMARY](quick/260720-mrc-manual-rtsp-cameras/260720-mrc-SUMMARY.md) |
| 260722-pdb | 2026-07-22 | add-remote-url-fallback-connectivity-loc | Local-preferred/remote-fallback (VPN/Tailscale) connectivity: console + manual cameras carry an optional remote address; auth verify, camera refresh, stream open, reconnect, and quality switch iterate ordered [local, remote] candidates with per-candidate timeouts, failing only when both fail; Settings Connection section (edit/clear all addresses), add-camera Remote URL field, Help "Remote access" section; `replaceUrlHost` helper + `remote_host` storage + `ProtectCamera.remoteUrl` | [PLAN](quick/260722-pdb-add-remote-url-fallback-connectivity-loc/260722-pdb-PLAN.md) · [SUMMARY](quick/260722-pdb-add-remote-url-fallback-connectivity-loc/260722-pdb-SUMMARY.md) |
| 260723-hk2 | 2026-07-23 | card-redesign | Hybrid A+B camera card redesign: edge-to-edge tinted status banner for problem states (amber reconnecting / red error), identity-only header, full-width status line for Live/Connecting…, "Muted" in volume row; fixes "Re…" truncation and inconsistent header tint | [PLAN](quick/260723-hk2-redesign-camera-card-on-monitoring-scree/260723-hk2-PLAN.md) · [SUMMARY](quick/260723-hk2-redesign-camera-card-on-monitoring-scree/260723-hk2-SUMMARY.md) |
| 260723-mkn | 2026-07-23 | card-polish-animations | Camera card polish: spinner/icon optically centered with status label (`_StatusLine` center-aligned; `_StatusBanner` icon centered on first text line); banner, status line, volume Muted↔% text, and connecting↔slider swaps animate via `AnimatedSize` + fade-only `AnimatedSwitcher` (~200–250ms) so state changes no longer pop | [PLAN](quick/260723-mkn-polish-camera-card-fix-spinner-text-alig/260723-mkn-PLAN.md) · [SUMMARY](quick/260723-mkn-polish-camera-card-fix-spinner-text-alig/260723-mkn-SUMMARY.md) |
| 260723-oj0 | 2026-07-23 | add-quick-camera-add-to-session | Quick-add cameras to a live session (inverse of quick-remove): `AudioPlayerNotifier.addCameraToSession` appends one camera to the running mix without touching other streams (no AsyncLoading/stopMonitoring); per-camera connect logic single-sourced into `_connectCamera`; toolbar "Add camera" control opens picker (`_AddCameraSheet`) listing only out-of-session cameras via pure `addableCameras` helper; restores saved volume/mute and persists selection | [PLAN](quick/260723-oj0-add-quick-camera-add-to-session/260723-oj0-PLAN.md) · [SUMMARY](quick/260723-oj0-add-quick-camera-add-to-session/260723-oj0-SUMMARY.md) |
| 260723-skr | 2026-07-23 | fix-false-alive-stream-candidate-confirm | Fix Tailscale exit-node false-alive candidate: `_confirmStreamAlive` now requires positive evidence (audioParams sampleRate > 0, real audio/video track via new `hasRealTrack`, or mpv `track-list/count` > 0); grace-window silence disqualifies only after 4s + 6s extended window with `track-list/count` parsing to 0 both times, so the dead `local` candidate throws and the remote (ts.net) candidate gets tried; plumbing failures still degrade to assume-alive | [PLAN](quick/260723-skr-fix-false-alive-stream-candidate-confirm/260723-skr-PLAN.md) · [SUMMARY](quick/260723-skr-fix-false-alive-stream-candidate-confirm/260723-skr-SUMMARY.md) |
| 260723-pki | 2026-07-23 | strengthen-claude-md-pr-title-descriptio | Rework CLAUDE.md "Never accept GitHub's auto-generated PR title" bullet into a 5-step "Creating a PR" procedure: review all branch commits (`git log --oneline main..HEAD`) before composing, title = Conventional Commits line for the OVERALL change (never the first pre-dispatch `docs:` plan commit), description summarizes the whole diff, always pass explicit title+body to `gh pr create`/MCP `create_pull_request`, fix already-opened PRs via `gh pr edit` | [PLAN](quick/260723-pki-strengthen-claude-md-pr-title-descriptio/260723-pki-PLAN.md) · [SUMMARY](quick/260723-pki-strengthen-claude-md-pr-title-descriptio/260723-pki-SUMMARY.md) |
| 260723-sph | 2026-07-23 | redesign-spl-indicator-absolute-realtime | SPL indicator redesign: level bar now shows absolute pseudo-SPL from encoded `audio-bitrate` (log mapping 2→96 kbps via pure `audio_level_meter.dart` helper, pts flow kept for silence only); card outline alpha ∝ recent peak-to-trough variation of that level (baby-cry visualization, EMA `_baselineLevel` removed); new 10 s rolling Audacity-style mirrored `_WaveformChart` (CustomPaint, 20-slot `levelHistory` on `CameraAudioState`) on live cards | [PLAN](quick/260723-sph-redesign-spl-indicator-absolute-realtime/260723-sph-PLAN.md) · [SUMMARY](quick/260723-sph-redesign-spl-indicator-absolute-realtime/260723-sph-SUMMARY.md) |
| 260724-83t | 2026-07-24 | add-about-page-with-licenses-version-inf | New `/about` page (Help pattern, top-level route above shell + Settings ListTile entry): runtime version via explicit `package_info_plus` dep, "Made by Filip Voska" + selectable contact email, bundled `CHANGELOG.md` asset rendered as selectable text, open-source licenses via `showLicensePage`; all async reads degrade gracefully (never crash) | [PLAN](quick/260724-83t-add-about-page-with-licenses-version-inf/260724-83t-PLAN.md) · [SUMMARY](quick/260724-83t-add-about-page-with-licenses-version-inf/260724-83t-SUMMARY.md) |
| 260724-eoz | 2026-07-24 | add-build-status-and-latest-release-badg | README badges under title: Release workflow `badge.svg` linking to Actions runs page + shields.io `github/v/release` badge linking to latest release; markdown image-in-link syntax, title/description untouched | [PLAN](quick/260724-eoz-add-build-status-and-latest-release-badg/260724-eoz-PLAN.md) · [SUMMARY](quick/260724-eoz-add-build-status-and-latest-release-badg/260724-eoz-SUMMARY.md) |
| 260724-fsd | 2026-07-24 | rewrite-readme-md-as-an-up-to-date-selli | README rewritten from 5-line stub into selling-point feature overview: ten `##` sections (camera sources, listening & mixing, audio-first, overnight reliability, Android background, health & observability, audio activity, connectivity, persistence & UX, platforms); badges + H1 preserved verbatim; all claims traced to CHANGELOG/lib (no invented features, no deferred stereo-pan claim, web honestly marked unsupported) | [PLAN](quick/260724-fsd-rewrite-readme-md-as-an-up-to-date-selli/260724-fsd-PLAN.md) · [SUMMARY](quick/260724-fsd-rewrite-readme-md-as-an-up-to-date-selli/260724-fsd-SUMMARY.md) |
| 260724-h2l | 2026-07-24 | render-in-app-changelog-as-markdown-with | About changelog rendered as parsed markdown: dependency-free `parseChangelog()` (`lib/features/about/changelog.dart`) for the release-please subset; one collapsed-by-default `ExpansionTile` per release (Help accordion pattern) with bold scope prefixes and primary-colored link spans via `Text.rich`; empty/malformed parse falls back to existing plain monospace text; "Made by" card body trimmed to just name + email | [PLAN](quick/260724-h2l-render-in-app-changelog-as-markdown-with/260724-h2l-PLAN.md) · [SUMMARY](quick/260724-h2l-render-in-app-changelog-as-markdown-with/260724-h2l-SUMMARY.md) |
| 260725-82q | 2026-07-25 | harden-test-suite-against-timing-flakine | Test suite hardened and put behind CI: new `.github/workflows/tests.yml` runs `flutter analyze --fatal-infos` + `flutter test --coverage` on every PR (nothing ran the suite before); `test/support/async.dart` `waitFor`/`waitForValue`/`waitForAsyncValue` replace four silently-expiring poll loops and two fixed-sleep-then-assert races; `AuthNotifier.backgroundValidationDelay` made injectable (−6s wall clock) with the revoke test's ordering pinned by a `Completer` gate on the fake client; uptime fixture moved off the minute boundary; `ProtectApiClient._dio` `late final`→`late` so `setDioForTest` stops throwing `LateInitializationError` (7.2%→93.2% via new error-mapping / alias / 429-retry tests); `AppLogger` file sink off under `FLUTTER_TEST` + `resetForTest()`. 315→336 tests, 46.3%→48.3% line coverage. Findings in `docs/test-coverage-analysis.md` | [PLAN](quick/260725-82q-harden-test-suite-against-timing-flakine/260725-82q-PLAN.md) · [SUMMARY](quick/260725-82q-harden-test-suite-against-timing-flakine/260725-82q-SUMMARY.md) |
| 260725-azh | 2026-07-25 | fix-changelog-hyperlinks-not-tappable | Changelog hyperlinks made functional: they were painted primary-colored but carried no gesture recognizer, so every link looked tappable and did nothing. New `lib/core/services/external_link_launcher.dart` is the single outbound-link choke point — `url_launcher` in `LaunchMode.externalApplication`, http/https-with-host allowlist, every failure (rejected scheme, no browser, channel error) swallowed into a logged `false`, `@visibleForTesting externalLinkOpener` seam; `AndroidManifest` gained an `ACTION_VIEW`/`https` `<queries>` intent for Android 30+ package visibility. The inline regex moved out of the widget into pure tested `parseInlineMarkdown()` returning typed `ChangelogInline` runs (the link target used to be discarded at parse time). `_BulletText` StatefulWidget owns/disposes one `TapGestureRecognizer` per link, rebuilt only when the bullet text changes; links underlined as well as tinted; non-launchable targets get no recognizer and render as plain text. Each expanded release gained a "View changes on GitHub" row for the previously-unrendered `compareUrl` (kept off the `ExpansionTile` header to avoid fighting its expand/collapse target). Changelog asset now read via `DefaultAssetBundle` so tests stub it. 336→356 tests | [PLAN](quick/260725-azh-fix-changelog-hyperlinks-not-tappable/260725-azh-PLAN.md) · [SUMMARY](quick/260725-azh-fix-changelog-hyperlinks-not-tappable/260725-azh-SUMMARY.md) |
| 260725-ev6 | 2026-07-25 | redesign-visual-identity-nightwatch-layo | Whole-app visual identity ("Nightwatch" shape + "Roomtone" petrol/teal palette), replacing the seeded dark-only M3 theme. Explicit `AppTheme.light`/`AppTheme.dark` on a petrol→teal axis; the hardcoded `statusOnline/Offline/Connecting` constants (tuned for a dark ground, failing contrast on a light card) became a per-brightness `StatusColors` ThemeExtension covering live/connecting/reconnecting/offline/warning, with all call sites converted. New persisted `AppSettings.themeMode` (system default) wired to `MaterialApp.router` and a System/Light/Dark segmented control in Settings. Six TTFs vendored into `assets/fonts/` (Outfit 600 display, Nunito Sans 400/600/700 UI, Roboto Mono 400/500 with tabular figures for every numeric readout) — bundled, never fetched. Monitor screen and camera card restyled to 20px radii, roomier spacing, 48dp+ targets, larger slider thumbs, a teal activity halo replacing the 1px border (existing threshold/clamp math frozen, NaN-sanitised so a bad poll can't throw out of `build`), and a pulsing "Listening · 6h 12m" status line. New crescent level-meter logo generated numerically by `tool/branding/generate_mark.py` (no SVG rasterizer exists in CI) with a `verify_assets.py` gate; adaptive + Android 13 monochrome launcher icons, themed splash, and a matching notification small icon replace the stock Flutter mark everywhere. 356→409 tests | [PLAN](quick/260725-ev6-redesign-visual-identity-nightwatch-layo/260725-ev6-PLAN.md) · [SUMMARY](quick/260725-ev6-redesign-visual-identity-nightwatch-layo/260725-ev6-SUMMARY.md) |
| 260725-fst | 2026-07-25 | rename-app-to-roomtone | App renamed to **Roomtone**, and the second name the app used for itself unified onto it: the launcher and About said "RTSP Mixer" while every notification, the foreground-service channel, and the Help text said "Baby Monitor". Changed `android:label`, `MaterialApp.title`, `_appName`, media-session album, Windows `appName`, the startup log line, the Unifi API-key name suggested in Help, README/CLAUDE.md headings, and the stock `pubspec.yaml` description. Notification titles now read 'Listening'/'Paused' rather than repeating the app name, which Android already renders in the notification header. Deliberately unchanged: `applicationId`/`namespace` (`tech.voska.rtsp_mixer`) to keep install identity stable, the Dart package name `rtsp_mixer` to avoid churning every import, and all notification channel IDs (changing one resets users' per-channel notification preferences). 409 tests green | _(/gsd-fast — no plan artifacts)_ |
| 260725-old | 2026-07-25 | add-oled-mode-to-dark-theme | Extra OLED mode for the dark theme, for minimal panel luminance on the OLED screen of a phone left on a nightstand all night. New `AppTheme.darkOled` re-grounds the two largest always-on areas — scaffold and bottom bar — on exactly `#000000` (a black OLED pixel draws no current); cards/sheets/app bar go *near*-black (`#0A1213`) rather than black so the Nightwatch ground/surface/inset stack keeps its depth cues. `_oledScheme()` is `_darkScheme().copyWith()` over the surface family alone, so accents, status colours and every `on*` pairing stay shared and cannot drift. Crucially the variant is selected at the `MaterialApp.darkTheme` seam via `AppTheme.darkFor(oled:)`, NOT as a fourth `ThemeMode` — Flutter resolves `darkTheme` both for an explicit `ThemeMode.dark` and for `ThemeMode.system` under a dark OS, so one swap honours the toggle from either source (pinned by `oled_mode_wiring_test.dart` against a faked platform brightness). New persisted `AppSettings.oledDark` (default off) plus an "OLED black" switch under the theme picker; the switch stays usable in light mode and its subtitle keys off the *rendered* brightness so it says "Applies once dark mode is active" instead of looking broken. Testing caught that the field's `as bool?` decode would throw on a wrong-typed value — and `_loadFromStorage` swallows that, so one bad field would have silently reset every setting; replaced with a tolerant `_boolOrFalse`. Contrast pinned numerically (7:1 for body text on black, 1.15:1 for dividers) rather than by eye. 409→441 tests | [PLAN](quick/260725-old-add-oled-mode-to-dark-theme/260725-old-PLAN.md) · [SUMMARY](quick/260725-old-add-oled-mode-to-dark-theme/260725-old-SUMMARY.md) |
| 260919-p2p | 2026-09-19 | phone-as-camera-host-pairing | Phone-to-phone mode: any phone running Roomtone can be a **host** (captures its mic and serves an endless PCM16 WAV over HTTP on the LAN, kept alive overnight by the foreground service with the `microphone` type); the monitor **auto-discovers** hosts via a dependency-free UDP beacon, **pairs by 6-digit code or QR** (`roomtone://pair?…`), stores a bearer token and plays the host through the unchanged media_kit pipeline as `CameraSource.peer`. Host stores only token hashes, rotates the code per pairing, throttles guessing, lists/revokes paired monitors; monitor re-resolves a moved host by id before open/reconnect and reads the host's own RMS level via `/status`. New deps: record, mobile_scanner, qr_flutter, crypto; Kotlin 2.1.0→2.2.20 (Android build unverified in-session). 441→535 tests | [PLAN](quick/260919-p2p-phone-as-camera-host-pairing/260919-p2p-PLAN.md) · [SUMMARY](quick/260919-p2p-phone-as-camera-host-pairing/260919-p2p-SUMMARY.md) |
| 260919-foa | 2026-09-19 | rethink-the-activity-monitor-level-drive | Real loudness meter: a second silent mpv Player per camera writes decoded PCM (`ao=pcm`) into a FIFO read via libc FFI, `PcmLevelMeter` → dBFS, `AudioLevelTracker` → noise-floor-relative level (bitrate proxy only as fallback); that one level drives the card border/halo directly and a 60 s waveform with threshold guides; `levelThreshold` setting (default 0.25, new key) replaces `activityThreshold` | [PLAN](quick/260919-foa-rethink-the-activity-monitor-level-drive/260919-foa-PLAN.md) · [SUMMARY](quick/260919-foa-rethink-the-activity-monitor-level-drive/260919-foa-SUMMARY.md) |
| 260919-p7d | 2026-09-19 | realtime-buffered-stream-modes | Drift reconnects replaced by a two-tier live-edge guard: the old watchdog compared the demuxer packet cache against the unrelated `audio-buffer` + 1 s, and `demuxer-readahead-secs` was inert under `cache=yes`, so every stall's residue forced a stop+open each cooldown. Now tier 1 plays at 1.1x (1.05x buffered) via mpv `speed` + built-in scaletempo2 until the backlog is back at target; stop+open only past a 10 s hard limit. New `StreamMode` realtime (cache-pause off, lavf nobuffer, ~0.2 s target) / buffered (mpv native jitter buffer via cache-pause-initial/-wait = `bufferedDelaySeconds` 0.5–5 s), `cache-on-disk` pinned off, Settings segmented control + delay slider. 535→593 tests | [PLAN](quick/260919-p7d-realtime-buffered-stream-modes/260919-p7d-PLAN.md) · [SUMMARY](quick/260919-p7d-realtime-buffered-stream-modes/260919-p7d-SUMMARY.md) |
| 260920-cnq | 2026-09-20 | add-an-in-app-update-checker-that-querie | In-app update check on launch: `UpdateChecker` hits GitHub's public unauthenticated `releases/latest` endpoint for fvoska/rtsp-mixer (own Dio, normal TLS verification, 5s/8s timeouts), parses tag/asset/draft-prerelease tolerantly into `AppUpdate`, and `selectUpdate` compares it against the running `package_info_plus` version with per-version dismissal persisted via `StorageService`; every failure mode (offline, 403/404/500, malformed JSON, unparseable tag) resolves to no banner + one `UPDATE` log line, never a crash. `UpdateBanner` renders a dismissible Material 3 strip in `MainShell` (above `ActiveSessionBar`, shown on all tabs) with a Download action via the existing `openExternalLink` guard (APK asset on Android, release page elsewhere); off the network entirely under `flutter test`. No new dependency. 593→654 tests | [PLAN](quick/260920-cnq-add-an-in-app-update-checker-that-querie/260920-cnq-PLAN.md) · [SUMMARY](quick/260920-cnq-add-an-in-app-update-checker-that-querie/260920-cnq-SUMMARY.md) |
| 260927-qqp | 2026-09-27 | add-windows-support-to-the-pcm-level-tap | PCM level tap (activity meter + waveform) now runs on Windows: `PcmFifo` gains a kernel32 named-pipe backend (`\\.\pipe\roomtone-<pid>-tap-<id>`, `PIPE_NOWAIT`, Peek+Read) that mpv's `ao_pcm` opens like a file; previously Windows fell back to the flat bitrate proxy | [PLAN](quick/260927-qqp-add-windows-support-to-the-pcm-level-tap/260927-qqp-PLAN.md) · [SUMMARY](quick/260927-qqp-add-windows-support-to-the-pcm-level-tap/260927-qqp-SUMMARY.md) |
| 261212-lnx | 2026-12-12 | linux-desktop-build | Linux/Omarchy build: logind sleep inhibitor while monitoring (`systemd-inhibit … cat`, released if the app dies); launcher entry + `install.sh`; release job publishes a linux-x64 tarball (system mpv); plain RTSP on Linux (GnuTLS can't do Protect RTSPS); Linux notification init; `LinuxStorageBackend` keeps api_key/manual/peer cameras in the keyring via secret-tool and the rest in `~/.config/roomtone/config.json` (plugin's single-blob keyring lost the login); resume with empty selection no longer hangs; Omarchy bar widget (`linux/omarchy-plugin/fvoska.roomtone`) over a private control socket with per-camera volume and level meters; single-instance app | [PLAN](quick/261212-lnx-linux-desktop-build/261212-lnx-PLAN.md) · [SUMMARY](quick/261212-lnx-linux-desktop-build/261212-lnx-SUMMARY.md) |
| 261228-cif | 2026-12-28 | fix-live-session-add-remove-bugs-and-add | An added camera shows its card at once as connecting (only the connect is queued; removal or Stop mid-connect releases it); level tap moved from 8 to 48 kHz because mpv's `ao_pcm` fills 65536 samples before its first write, plus fast probe and no PCM warm-up: first reading 10.3 s → ~1.6 s, measured; notification and media item list the cameras in the session after every add/remove; level poll merges onto the latest state; camera picker ordering (custom drag, A to Z, recently used, most used in the last X days, default 7) from session history. 708→744 tests | [PLAN](quick/261228-cif-fix-live-session-add-remove-bugs-and-add/261228-cif-PLAN.md) · [SUMMARY](quick/261228-cif-fix-live-session-add-remove-bugs-and-add/261228-cif-SUMMARY.md) |
| 261228-izm | 2026-12-28 | video-zoom-and-pan-remembered-per-camera | `ZoomablePicture` replaces `InteractiveViewer` + nine overlay buttons on the video preview: pinch follows raw touches through a global route and holds the page (a moving `Scrollable` ignores new pointers, so the second finger never arrived), one finger pans only while zoomed and not at an edge, double-tap, hold-to-zoom row below the picture, position map; `VideoView` (scale + fractional centre) stored per camera id under `video_views`. 744→780 tests | [PLAN](quick/261228-izm-video-zoom-and-pan-remembered-per-camera/261228-izm-PLAN.md) · [SUMMARY](quick/261228-izm-video-zoom-and-pan-remembered-per-camera/261228-izm-SUMMARY.md) |
| 261229-cgf | 2026-12-29 | meter-survives-stream-change-auto-quality | Every `PcmLevelTap` has a pipe of its own (the old one deleted the pipe of its successor, so the meter died with every reconnect or quality change). Quality is that of the picture only, remembered per camera in `AppSettings.qualities`, `AutoQuality` by default | [PLAN](quick/261229-cgf-meter-survives-stream-change-auto-quality/261229-cgf-PLAN.md) · [SUMMARY](quick/261229-cgf-meter-survives-stream-change-auto-quality/261229-cgf-SUMMARY.md) |

### Blockers/Concerns

- ~~Research flags media_kit RTSP audio-only as untested~~ — **resolved**: media_kit_libs_audio lacks RTSP demuxer, must use media_kit_libs_video with vid=no
- ~~Protect API auth method uncertainty~~ — **resolved**: X-API-Key via integration API, bootstrap API does NOT work with API key
- L/R stereo panning deferred — prebuilt FFmpeg lacks audio filters (ebur128, astats, stereotools, pan all missing)
- OEM battery optimization killing foreground service — Phase 3 risk, needs real device testing

## Session Continuity

Last session: --stopped-at
Stopped at: Phase 4 UI-SPEC approved
Resume file: --resume-file

**Planned Phase:** 04 (Reliability + Overnight Monitoring) — 5 plans — 2026-04-24T09:00:20.299Z
