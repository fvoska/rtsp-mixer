#!/usr/bin/env bash
# Draws every Android picture and video into build/pictures/android.
#
#   tool/screenshots/android.sh             all of it, about a minute
#   tool/screenshots/android.sh pictures    only pictures, store_video or loops
set -euo pipefail
cd "$(dirname "$0")/../.."
command -v ffmpeg >/dev/null || { echo "ffmpeg is missing"; exit 1; }
flutter=$(command -v flutter) || { echo "flutter is not on the PATH"; exit 1; }
export FLUTTER_ROOT=${FLUTTER_ROOT:-$(dirname "$(dirname "$(readlink -f "$flutter")")")}
[ -f /usr/share/fonts/truetype/noto/NotoColorEmoji.ttf ] ||
  echo "Warning: Noto Color Emoji is missing, stickers will be boxes."

# The app greets by the hour. Move the time zone so that it is always between
# 21 and 22 o'clock, and the same words are in every run.
ahead=$(( (21 - 10#$(date -u +%H) + 24) % 24 ))
[ $ahead -gt 12 ] && ahead=$((ahead - 24))
export TZ="EVE$(( -ahead ))"

out=build/pictures/android
if [ $# -eq 0 ]; then
  rm -rf "$out"
  set -- pictures store_video loops
fi
mkdir -p "$out"
flutter pub get --offline >/dev/null 2>&1 || flutter pub get >/dev/null

# They share nothing, so they run side by side.
pids=()
for part in "$@"; do
  "$flutter" test --no-pub "tool/screenshots/android/${part}_test.dart" \
    >"$out/$part.log" 2>&1 &
  pids+=("$!:$part")
done
failed=0
for entry in "${pids[@]}"; do
  if wait "${entry%%:*}"; then
    echo "${entry#*:}: done"
  else
    failed=1
    echo "${entry#*:}: FAILED, see $out/${entry#*:}.log"
    grep -nE "EXCEPTION|Exception|Error:|Bad state|\[E\]|does not fit" \
      "$out/${entry#*:}.log" | head -8 || true
  fi
done
[ $failed -eq 0 ] && rm -rf "$out/.parts"
exit $failed
