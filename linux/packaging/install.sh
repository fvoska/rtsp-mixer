#!/usr/bin/env bash
# Install Roomtone for the current user: copies this bundle to
# ~/.local/share/roomtone and registers the launcher entry and icon.
# Requires the system mpv package (Arch/Omarchy: `sudo pacman -S mpv`).
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
DEST="$DATA/roomtone"

# Not `ldconfig -p | grep -q`: under pipefail grep's early exit SIGPIPEs
# ldconfig and the check reports a false "missing".
if [[ "$(ldconfig -p 2>/dev/null)" != *libmpv.so* ]]; then
  echo "warning: libmpv not found. Install mpv first (Arch: sudo pacman -S mpv)." >&2
fi

rm -rf "$DEST"
mkdir -p "$DEST"
cp -r "$SRC/rtsp_mixer" "$SRC/lib" "$SRC/data" "$DEST/"

install -Dm644 "$SRC/roomtone.png" "$DATA/icons/hicolor/512x512/apps/roomtone.png"
mkdir -p "$DATA/applications"
sed "s|@BUNDLE_DIR@|$DEST|g" "$SRC/roomtone.desktop" > "$DATA/applications/roomtone.desktop"

command -v update-desktop-database >/dev/null && update-desktop-database "$DATA/applications" || true
if [ -f "$DATA/icons/hicolor/index.theme" ] && command -v gtk-update-icon-cache >/dev/null; then
  gtk-update-icon-cache -q "$DATA/icons/hicolor" || true
fi

echo "Installed Roomtone to $DEST"
