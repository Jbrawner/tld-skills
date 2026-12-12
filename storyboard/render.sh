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

# 2. Fill the template. Every value is checked and escaped; the screenshots must be
#    1440 x 900 PNGs and go in as data URIs. Prints the output file's path.
OUT="$(python3 - "$VALUES" "$HERE/template.html" "$WORK/storyboard.html" "$OUT_DIR" <<'PY'
import base64, html, json, os, re, struct, sys

values_path, template_path, page_path, out_dir = sys.argv[1:5]
values_dir = os.path.dirname(os.path.abspath(values_path))

def stop(message):
    print(message, file=sys.stderr)
    sys.exit(1)

try:
    with open(values_path, encoding="utf-8") as f:
        values = json.load(f)
except (OSError, ValueError) as error:
    stop(f"Could not read the values file {values_path}: {error}")
if not isinstance(values, dict):
    stop("The values file must hold one JSON object.")

def text(obj, field, prefix=""):
    value = obj.get(field)
    if not isinstance(value, str) or not value.strip():
        stop(f"The values file needs {prefix}{field}: a non-empty string.")
    return value.strip()

key = text(values, "key")
if not re.fullmatch(r"[A-Z][A-Z0-9]+-[0-9]+", key):
    stop(f"key must be a ticket key such as LAB-123, not {key!r}.")
slug = text(values, "slug")
if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", slug):
    stop(f"slug must be lowercase words joined by hyphens, such as reagent-search, not {slug!r}.")
title = text(values, "title")
before_commit = text(values, "before_commit")
# after_commit is optional: an after screenshot taken on the verified change, before
# its commit, has no commit yet.
after_commit = values.get("after_commit")
if after_commit is None:
    after_commit = ""
if not isinstance(after_commit, str):
    stop("after_commit must be a string, or left out when the after screenshot was taken before the commit.")
after_commit = after_commit.strip()
unchanged = text(values, "unchanged")

pr = values.get("pr", "")
if pr is None:
    pr = ""
pr = str(pr).strip().lstrip("#")

sources = values.get("sources")
if not isinstance(sources, list) or not sources or not all(isinstance(s, str) and s.strip() for s in sources):
    stop("The values file needs sources: a list of one or more non-empty strings.")

def screenshot(name):
    panel = values.get(name)
    if not isinstance(panel, dict):
        stop(f"The values file needs {name}: an object with image, heading and caption.")
    path = os.path.join(values_dir, text(panel, "image", f"{name}."))
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        stop(f"The {name} screenshot is missing: {path}")
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        stop(f"The {name} screenshot is not a PNG: {path}")
    width, height = struct.unpack(">II", data[16:24])
    if (width, height) != (1440, 900):
        stop(f"The {name} screenshot is {width}x{height}; screenshots must be 1440x900: {path}")
    uri = "data:image/png;base64," + base64.b64encode(data).decode("ascii")
    return uri, text(panel, "heading", f"{name}."), text(panel, "caption", f"{name}.")

before_uri, before_heading, before_caption = screenshot("before")
after_uri, after_heading, after_caption = screenshot("after")

if after_commit:
    meta = f"Before: commit {before_commit} · After: commit {after_commit}"
    after_source = f"1440 × 900 screenshot of commit {after_commit}, taken right after the ticket's commit."
else:
    meta = f"Before: commit {before_commit} · After: verified change"
    after_source = "1440 × 900 screenshot of the verified change, taken before its commit."
if pr:
    meta += f" · PR #{pr}"

fields = {
    "KEY": key,
    "TITLE": title,
    "META": meta,
    "BEFORE_HEADING": before_heading,
    "BEFORE_CAPTION": before_caption,
    "BEFORE_SOURCE": f"1440 × 900 screenshot of commit {before_commit}, taken before any code changed.",
    "AFTER_HEADING": after_heading,
    "AFTER_CAPTION": after_caption,
    "AFTER_SOURCE": after_source,
    "UNCHANGED": unchanged,
    "SOURCES": " · ".join(s.strip() for s in sources),
}
with open(template_path, encoding="utf-8") as f:
    page = f.read()
for name, value in fields.items():
    page = page.replace("{{" + name + "}}", html.escape(value))
page = page.replace("{{BEFORE_IMAGE}}", before_uri).replace("{{AFTER_IMAGE}}", after_uri)
left = re.findall(r"\{\{[A-Z_]+\}\}", page)
if left:
    stop(f"The template still has unfilled fields: {', '.join(sorted(set(left)))}")
with open(page_path, "w", encoding="utf-8") as f:
    f.write(page)
print(os.path.join(out_dir, f"{key}-storyboard-{slug}.png"))
PY
)"

# 3. Render the page to a PNG, 1600 px wide and as tall as the content.
if ! "$PW" screenshot --viewport-size "1600, 600" --full-page "file://$WORK/storyboard.html" "$OUT" > "$WORK/playwright.log" 2>&1; then
  echo "Playwright could not render the storyboard:"
  cat "$WORK/playwright.log"
  exit 1
fi
echo "Storyboard: $OUT"
