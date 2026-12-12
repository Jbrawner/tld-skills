# Fill the storyboard template for render.sh. Every value is checked and escaped; the
# screenshots must be 1440 x 900 PNGs and go in as data URIs. Prints the output file's path.
#
#   python3 render.py <values.json> <template.html> <page to write> <output folder>
#
# This lives in its own file so bash never parses it: macOS's bash 3.2 reads a heredoc
# inside $( ... ) for quotes first, and one apostrophe in a comment broke the script.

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
