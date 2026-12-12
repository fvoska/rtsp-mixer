#!/usr/bin/env bash
# Package a `flutter build linux --release` bundle as
# rtsp-mixer-<version>-linux-x64.tar.gz in the repo root. Used by both the PR
# build (tests.yml) and the release (release.yml) so they ship the same thing.
set -euo pipefail

VERSION="${1:?usage: package.sh <version>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
NAME="rtsp-mixer-$VERSION-linux-x64"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

[ -x "$BUNDLE/rtsp_mixer" ] || { echo "no release bundle at $BUNDLE" >&2; exit 1; }

mkdir -p "$STAGE/$NAME"
cp -r "$BUNDLE/." "$STAGE/$NAME/"
cp "$ROOT/linux/packaging/roomtone.desktop" \
   "$ROOT/linux/packaging/install.sh" \
   "$ROOT/linux/packaging/roomtone.png" \
   "$ROOT/linux/packaging/INSTALL.md" "$STAGE/$NAME/"
mkdir -p "$STAGE/$NAME/omarchy-plugin"
cp -r "$ROOT/linux/omarchy-plugin/fvoska.roomtone" "$STAGE/$NAME/omarchy-plugin/"
tar -C "$STAGE" -czf "$ROOT/$NAME.tar.gz" "$NAME"
echo "$ROOT/$NAME.tar.gz"
