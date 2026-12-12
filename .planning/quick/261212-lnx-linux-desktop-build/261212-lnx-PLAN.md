---
quick_id: 261212-lnx
mode: quick
---

# Quick Task 261212-lnx: Linux desktop build for Omarchy

Design: `docs/superpowers/specs/2026-12-12-linux-build-design.md`.
The `linux/` scaffold exists but never shipped; releases cover Android, macOS
and Windows only.

## Task 1 — `flutter build linux` against system libmpv
- files: `linux/**`, any Dart call site that breaks on Linux
- action: build with Flutter 3.47.5; fix compile/runtime breakage; window
  title and GTK app id read "Roomtone".
- verify: `flutter build linux --release` succeeds; app launches on Hyprland
  and plays a stream.

## Task 2 — sleep inhibitor while monitoring (Linux)
- files: `lib/core/services/sleep_inhibitor.dart` (new), monitoring start/stop
  call sites, tests
- action: while a monitoring session runs, hold a systemd-logind inhibitor
  (`systemd-inhibit --what=sleep:idle --mode=block … sleep infinity` child
  process); release on stop and on app exit. No-op off Linux. Every failure is
  logged with `appLog` and swallowed: it must never touch playback.
- verify: unit tests; `systemd-inhibit --list` shows Roomtone while monitoring.

## Task 3 — launcher entry
- files: `linux/packaging/` (desktop file, icon, install script)
- action: `.desktop` file (`StartupWMClass` = GTK app id) + 256/512 px icon
  from `assets/branding/mark-1024.png`; `install.sh` copies the bundle to
  `~/.local/share/roomtone` and registers the desktop entry/icon.
- verify: Roomtone shows up in the Omarchy launcher with its icon.

## Task 4 — release artifact
- files: `.github/workflows/release.yml`
- action: `build-linux` job on ubuntu: deps (clang, ninja, GTK3, libmpv,
  libsecret), `flutter build linux --release`, tar the bundle + packaging into
  `rtsp-mixer-<version>-linux-x64.tar.gz`, upload to the release. Update
  banner already falls back to the release page on non-Android — confirm.

## Task 5 — docs
- README platform notes (needs `mpv` installed) and CLAUDE.md where relevant.
