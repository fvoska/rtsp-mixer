# Linux desktop build (Omarchy) — short design

**Intent.** Run Roomtone on an Omarchy (Arch + Hyprland) laptop as an overnight
listener, and ship a Linux download with every GitHub release.

**Goals**
- `flutter build linux` works against the system libmpv (Arch `mpv` package).
- Setup and monitoring flows work on Linux; fix whatever breaks.
- While monitoring, block system sleep/idle-suspend (systemd-logind inhibitor);
  a failure to inhibit is logged and never touches playback.
- Launcher entry (`.desktop` + icon) so it shows up in Omarchy's app launcher.
- Release workflow builds a Linux `.tar.gz` (requires system mpv); the update
  banner on Linux points to the release page.

**Non-goals.** AUR/omarchy-pkgs packaging, AppImage/Flatpak bundling libmpv,
tray icon, media-key integration.

**Anti-goals.** Anything Linux-specific that can stop the audio stream.

**Constraints.** Flutter 3.47.5 (pinned in CI). Same defensive rules as
CLAUDE.md: degrade features, never the stream.

**Approaches**
1. *Tarball linking system mpv* (picked): small, matches how media_kit_libs_linux
   works (it links system libmpv), trivial for Arch users (`pacman -S mpv`).
2. AppImage bundling libmpv + FFmpeg: self-contained but large, fragile glibc /
   GPU-driver interplay, more CI.
3. Local build only: least work, but no download for releases.

**Left to the builder.** Exact inhibitor mechanism (`systemd-inhibit` child
process vs D-Bus), tarball layout, desktop-file install helper.
