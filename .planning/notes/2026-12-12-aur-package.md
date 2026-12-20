---
date: "2026-12-12 20:30"
promoted: false
---

# Publish Roomtone to the AUR as `roomtone-bin` (deferred, wanted)

User likes it but not now. Neither `roomtone` nor `rtsp-mixer` was taken on
the AUR as of 2026-12-12.

**Why:** on Omarchy, `yay` and the Install › AUR menu (`omarchy-pkg-aur-install`,
an fzf over `yay -Slqa`) would list it, so it installs without the tarball dance.
mpv/gtk3/libsecret come in as dependencies, and updates ride normal system
updates (`yay`), uninstall is `yay -R roomtone-bin`.

**Shape:**
- `-bin` package repackaging the release tarball
  (`rtsp-mixer-<v>-linux-x64.tar.gz`, built by release.yml `build-linux`).
  NOT a from-source package: that would make every user pull the Flutter SDK.
- Install to `/opt/roomtone`, `/usr/bin/roomtone` symlink,
  `/usr/share/applications/roomtone.desktop` (Exec=/usr/bin/roomtone),
  `/usr/share/icons/hicolor/512x512/apps/roomtone.png`.
  depends: `mpv gtk3 libsecret`; optdepends: a Secret Service keyring.
- Keep `PKGBUILD` + `.SRCINFO` in `linux/aur/`; test locally with
  `makepkg -si` against a release tarball before publishing.
- Release automation: after `build-linux` uploads the tarball, bump
  pkgver/sha256 and push to `ssh://aur@aur.archlinux.org/roomtone-bin.git`
  (e.g. KSXGitHub/github-actions-deploy-aur).
- App: when running from `/opt/roomtone`, the update banner should say
  "update with yay" instead of linking the tarball.
- README: AUR as the recommended Linux install, tarball as fallback; installing
  both gives two launcher entries, so pick one. If the bar widget exists by
  then, the package should install it too (system plugin path, or a
  post-install hint).

**Needs the user:** an aur.archlinux.org account with an SSH key (they become
maintainer), and that private key as a GitHub secret (e.g.
`AUR_SSH_PRIVATE_KEY`) for the release step.
