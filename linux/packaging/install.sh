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

# Omarchy: install the bar widget (linux/omarchy-plugin) and put it on the bar.
PLUGIN_SRC="$SRC/omarchy-plugin/fvoska.roomtone"
PLUGINS="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins"
if [ -d "$PLUGIN_SRC" ] && command -v omarchy >/dev/null && [ -d "$(dirname "$PLUGINS")" ]; then
  if [ -L "$PLUGINS/fvoska.roomtone" ]; then
    # A developer's symlink into a checkout: leave it pointing where it does.
    echo "Bar widget is a symlink ($(readlink "$PLUGINS/fvoska.roomtone")), leaving it"
  else
    mkdir -p "$PLUGINS"
    rm -rf "$PLUGINS/fvoska.roomtone"
    cp -r "$PLUGIN_SRC" "$PLUGINS/fvoska.roomtone"
    rm -rf "$PLUGINS/fvoska.roomtone/tests"
    echo "Installed the Roomtone bar widget to $PLUGINS/fvoska.roomtone"
  fi
  omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
  sleep 1
  omarchy bar put fvoska.roomtone --section right >/dev/null 2>&1 \
    && echo "Roomtone is on the bar" \
    || echo "Add it to the bar with: omarchy bar put fvoska.roomtone --section right"
fi
