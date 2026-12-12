#!/usr/bin/env bash
# Render a ticket's storyboard: one PNG with the before and after screenshots side by side,
# laid out like Matt's LAB-3169 example.
#
#   render.sh <values.json> [<output folder>]
#
# The values file names the ticket, its commits, the two screenshots and the words around
# them; README.md in this folder lists every field. Screenshot paths are read relative to
# the values file. The PNG is written as <KEY>-storyboard-<slug>.png into the output folder,
# which defaults to the values file's folder.
#
# Rendering uses the product repo's own Playwright, so run this from the product repo: it
# looks for node_modules/.bin/playwright at the top and in each folder one level down
# (frontend/, landing/ and the like). Set PLAYWRIGHT to the playwright command to use
# another one. Needs: python3, node, and that Playwright's Chromium.
set -euo pipefail

VALUES="${1:-}"
if [ -z "$VALUES" ] || [ ! -f "$VALUES" ]; then
  echo "Usage: render.sh <values.json> [<output folder>]"
  exit 2
fi
OUT_DIR="${2:-$(dirname "$VALUES")}"
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# 1. The product repo's Playwright.
PW="${PLAYWRIGHT:-}"
if [ -z "$PW" ]; then
  for candidate in ./node_modules/.bin/playwright ./*/node_modules/.bin/playwright; do
    if [ -x "$candidate" ]; then PW="$candidate"; break; fi
  done
fi
if [ -z "$PW" ]; then
  echo "No Playwright found here (looked in ./node_modules and each folder one level down)."
  echo "Run this from the product repo, or set PLAYWRIGHT=/path/to/node_modules/.bin/playwright."
  exit 1
fi

# 2. Fill the template with render.py, which checks and escapes every value; the
#    screenshots must be 1440 x 900 PNGs and go in as data URIs. Prints the output file's path.
OUT="$(python3 "$HERE/render.py" "$VALUES" "$HERE/template.html" "$WORK/storyboard.html" "$OUT_DIR")"

# 3. Render the page to a PNG, 1600 px wide and as tall as the content.
if ! "$PW" screenshot --viewport-size "1600, 600" --full-page "file://$WORK/storyboard.html" "$OUT" > "$WORK/playwright.log" 2>&1; then
  echo "Playwright could not render the storyboard:"
  cat "$WORK/playwright.log"
  exit 1
fi
echo "Storyboard: $OUT"
