---
quick_id: 261212-lnx
status: complete
---

# Quick Task 261212-lnx: Linux desktop build for Omarchy — Summary

Verified on Omarchy (Arch + Hyprland) with Flutter 3.47.5 and system mpv
0.42: built, installed with `install.sh`, launched from the app launcher,
logged in, streamed Fiona with a live PCM meter, sleep lock listed in
`systemd-inhibit --list`, login and camera selection survive a restart.

**Delivered**
- `SleepInhibitor` (`lib/core/services/sleep_inhibitor.dart`): logind
  sleep/idle lock via `systemd-inhibit … cat` for the session, taken/dropped
  with the foreground-service start/stop. Child reads our stdin, so a killed
  app releases the lock (verified by killing the app mid-session).
- `linux/packaging/`: `.desktop` (StartupWMClass `tech.voska.rtsp_mixer`),
  512 px icon, `install.sh` → `~/.local/share/roomtone`. Window title Roomtone.
- `release.yml` `build-linux`: Ubuntu build, `rtsp-mixer-<v>-linux-x64.tar.gz`
  (needs system mpv). Not yet exercised by a real release run. Update banner
  unchanged: off Android it already links the release page.

**Linux breakage found and fixed**
- RTSPS failed: system FFmpeg uses GnuTLS; mpv 0.42 `tls-verify=yes` rejects
  the self-signed cert, and with it off the handshake still fails. Linux now
  forces plain RTSP like Windows (`platformForcesPlainRtsp`).
- Notifications threw "Linux settings must be set": added Linux init settings
  (critical urgency, `roomtone` theme icon).
- Login and selection lost on every run: flutter_secure_storage_linux keeps
  all keys in one keyring JSON blob and a rewrite read it back empty (the
  plugin also builds its schema name from a dangling pointer). Replaced on
  Linux by `LinuxStorageBackend`: `api_key`, `manual_cameras`, `peer_cameras`
  in the keyring (one item each, `secret-tool`), the rest in
  `~/.config/roomtone/config.json`; `sessions.json` moved there from
  ~/Documents; fresh-install marker skipped on Linux.
- Resume with an empty selection hung on "Connecting…": now clears the
  resume flag and `was_monitoring` and shows the picker (all platforms).
- `install.sh` false "libmpv missing" under pipefail; silent storage
  delete/deleteAll fallbacks now logged.

**Left open**
- The GTK header bar shows on Hyprland (cosmetic).
- First real `build-linux` CI run happens on the next release.
