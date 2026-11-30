#!/usr/bin/env bash
# Renders background.html into background.tiff, the picture behind the installer disk image window
# (C42). The TIFF holds a 1x (640 x 400) and a 2x (1280 x 800) image, so Finder picks the sharp one
# on Retina displays. Run it after changing background.html and commit the TIFF: the release only
# copies it and never runs a browser.
#
# Usage: scripts/release/dmg/render-background.sh
# Needs: Google Chrome in /Applications (or CHROME=<path to its binary>).
set -euo pipefail

readonly CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
readonly HERE WORK
trap 'rm -rf "$WORK"' EXIT

[ -x "$CHROME" ] || { echo "Google Chrome not found at $CHROME; set CHROME to its binary." >&2; exit 1; }

render() {
  local scale="$1" output="$2"
  # A throwaway profile keeps the run away from the user's Chrome.
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --no-first-run \
    --user-data-dir="$WORK/profile" --window-size=640,400 --force-device-scale-factor="$scale" \
    --screenshot="$output" "file://$HERE/background.html" >/dev/null 2>&1
  [ -s "$output" ] || { echo "Chrome produced no screenshot at scale $scale." >&2; exit 1; }
}

render 1 "$WORK/background.png"
render 2 "$WORK/background@2x.png"

# -cathidpicheck refuses the pair unless the second image is exactly twice the first.
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$HERE/background.tiff"

echo "Created $HERE/background.tiff"
