#!/usr/bin/env bash
#
# Build a Claude Code plugin distribution from the flat-layout repo.
#
# Reads each skill folder at the repo root and assembles them under
#   dist/tld-plugin/
#     .claude-plugin/plugin.json
#     skills/<name>/...
#
# Inside each copied skills/<name>/SKILL.md, rewrites cross-references:
#   /tld-x        -> /tld:x
#   /campaign-x   -> /tld:campaign-x
#
# docs/ ships as skills/docs/, because skills read files from it while they run
# (docs/SHARED_STEPS.md, docs/JIRA.md). `~/.claude/skills/docs/` in a SKILL.md
# becomes `${CLAUDE_PLUGIN_ROOT}/skills/docs/`.
#
# The version field in plugin.json is parsed from the latest `## [vX.Y.Z...]`
# heading in CHANGELOG.md.
#
# Idempotent: removes dist/ before rebuilding.
#
# Tracked in 2ND-215.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
DIST_DIR="${REPO_ROOT}/dist/tld-plugin"
CHANGELOG="${REPO_ROOT}/CHANGELOG.md"

PLUGIN_NAME="tld"
PLUGIN_DESCRIPTION="Test-Led Development skills for Claude Code — milestone-driven workflow over Linear."
PLUGIN_AUTHOR_NAME="Jbrawner"
PLUGIN_AUTHOR_URL="https://github.com/Jbrawner/tld-skills"

# Directories at repo root that are NOT skills.
NON_SKILL_DIRS=(
    ".git"
    ".tld"
    ".claude"
    "dist"
    "docs"
    "scripts"
    "node_modules"
    "__pycache__"
)

# --- helpers --------------------------------------------------------------

is_non_skill_dir() {
    local name="$1"
    for n in "${NON_SKILL_DIRS[@]}"; do
        [[ "$name" == "$n" ]] && return 0
    done
    return 1
}

# Parse version from the first `## [vX.Y.Z...]` heading in CHANGELOG.md.
parse_version() {
    local line
    line="$(grep -m1 -E '^## \[v[^]]+\]' "$CHANGELOG" || true)"
    if [[ -z "$line" ]]; then
        echo "ERROR: no '## [vX.Y.Z...]' heading found in CHANGELOG.md" >&2
        exit 1
    fi
    # Strip the leading `## [` and trailing `]...` keep the version core.
    local version="${line#*[}"
    version="${version%%]*}"
    # Drop the leading 'v' so plugin.json carries a clean SemVer-ish string.
    version="${version#v}"
    echo "$version"
}

write_plugin_json() {
    local version="$1"
    mkdir -p "${DIST_DIR}/.claude-plugin"
    cat > "${DIST_DIR}/.claude-plugin/plugin.json" <<EOF
{
  "name": "${PLUGIN_NAME}",
  "description": "${PLUGIN_DESCRIPTION}",
  "version": "${version}",
  "author": {
    "name": "${PLUGIN_AUTHOR_NAME}",
    "url": "${PLUGIN_AUTHOR_URL}"
  }
}
EOF
}

# Rewrite cross-references in a single .md file in place.
# `/campaign-` first so its result (`/tld:campaign-`) is no longer a match for
# the `/tld-` pattern.
rewrite_refs() {
    local file="$1"
    # Portable in-place edit. BSD sed (macOS) requires `-i ''`; GNU sed
    # (Linux / GitHub Actions ubuntu-latest) treats `-i ''` as an unreadable
    # filename. `-i.bak` works on both — the `.bak` is the backup-extension
    # arg in both dialects — then we delete the backup so output is clean.
    sed -i.bak \
        -e 's|/campaign-\([a-z]\)|/tld:campaign-\1|g' \
        -e 's|/tld-\([a-z]\)|/tld:\1|g' \
        -e 's|~/\.claude/skills/docs/|${CLAUDE_PLUGIN_ROOT}/skills/docs/|g' \
        "$file"
    rm -f "${file}.bak"
}

# --- build ----------------------------------------------------------------

VERSION="$(parse_version)"

rm -rf "${REPO_ROOT}/dist"
mkdir -p "${DIST_DIR}/skills"

write_plugin_json "$VERSION"

skill_count=0
for entry in "${REPO_ROOT}"/*/; do
    name="$(basename "$entry")"
    is_non_skill_dir "$name" && continue
    [[ -f "${entry}SKILL.md" ]] || continue

    cp -R "$entry" "${DIST_DIR}/skills/${name}"
    # Every .md in the folder: a skill can read its own extra files while it runs.
    for md in "${DIST_DIR}/skills/${name}"/*.md; do
        rewrite_refs "$md"
    done
    skill_count=$((skill_count + 1))
done

# Not a skill, but skills read it while they run.
cp -R "${REPO_ROOT}/docs" "${DIST_DIR}/skills/docs"
rewrite_refs "${DIST_DIR}/skills/docs/SHARED_STEPS.md"
rewrite_refs "${DIST_DIR}/skills/docs/TICKET_PICTURES.md"

# --- summary --------------------------------------------------------------

echo "Built tld plugin v${VERSION}"
echo "  Skills:     ${skill_count}"
echo "  Output:     ${DIST_DIR#${REPO_ROOT}/}"
echo "  plugin.json ${DIST_DIR#${REPO_ROOT}/}/.claude-plugin/plugin.json"
