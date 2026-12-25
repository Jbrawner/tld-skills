#!/usr/bin/env python3
"""Verify canonical-block embeds across SKILL.md files match STANDARDS.md.

For each canonical block in STANDARDS.md, this script:
  1. Extracts the canonical body.
  2. Walks every */SKILL.md in the repo, and docs/SHARED_STEPS.md.
  3. If a file embeds the block (detected by a unique fingerprint substring),
     verifies the canonical body appears verbatim (byte-for-byte) in that file.

Also enforces:
  - docs/SHARED_STEPS.md has the six parts skills name, and a skill whose parts
    table names the Local DB safety check also carries the Database guard.
  - No SKILL.md carries its own copy of a step that lives in SHARED_STEPS.md.
  - The ticket skills, and the long skills whose ending matters, fit in what
    Claude Code keeps after a compaction.
  - /tld-hub has a file for each mode, and its SKILL.md names every one.
  - No SKILL.md lists a ticket's changes with a bare `git diff`, which misses new files.
  - No SKILL.md contains the OLD header `**Step completion check:**` or
    `### Step completion check`.
  - No SKILL.md contains the old playbook-step language strings
    (`docs/EXECUTION_PLAYBOOK.md`, `playbook step`, `step tickets`) inside a
    file that embeds the milestone-completion-check block.

Exit 0 = aligned. Exit 1 = drift detected.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
STANDARDS = REPO_ROOT / "STANDARDS.md"

# (canonical_heading, fingerprint_for_detecting_embed)
# Fingerprint must be a substring distinctive enough to identify the block but
# invariant enough to also appear in already-drifted embeds (otherwise drift
# evades detection). The block heading text itself is usually the safest pick.
BLOCKS: list[tuple[str, str]] = [
    ("Numbered shortcut recognition", "### Numbered shortcut recognition"),
    ("Milestone completion check", "### Milestone completion check"),
    ("Recommendation hint", "**Default:** mark `/tld-full-auto` as Recommended."),
    ("Manual-QA classification (setup-time)", "Manual-QA classification (setup-time)"),
    ("Manual-QA classification (verify-time)", "Manual-QA classification (verify-time)"),
    ("Approval keyword set", "### Approval keyword set"),
    (
        "Shared steps pointer",
        "Read `~/.claude/skills/docs/SHARED_STEPS.md`",
    ),
    (
        "Database guard",
        "**Database guard.**",
    ),
    (
        "Tracker resolution",
        "Do not invent an adapter.",
    ),
    (
        "Docs or code ticket",
        "**Decide whether this is a docs ticket or a code ticket.**",
    ),
    (
        "Required workspace labels",
        "| `model:sonnet` | `#5E6AD2` |",
    ),
]

BANNED_GLOBAL = [
    "**Step completion check:**",
    "### Step completion check",
]

# `git diff --name-only` with no commit range misses brand-new files, so a ticket
# that only adds files looked like a ticket with no work and skipped its tests.
# The list comes from docs/SHARED_STEPS.md part 6 instead.
BANNED_FILE_LISTS = [
    "git diff --name-only`",
    "git diff --name-only --cached",
    "git diff --cached --name-only",
    "`git diff` and `git diff --cached` show no uncommitted changes",
]

BANNED_IN_MILESTONE_CHECK_CONTEXT = [
    "docs/EXECUTION_PLAYBOOK.md",
    "playbook step",
    "step tickets",
]

MILESTONE_CHECK_FINGERPRINT = "Milestone completion check"

SHARED_STEPS = REPO_ROOT / "docs" / "SHARED_STEPS.md"

# Part name -> a sentence that only the part's own text contains. A SKILL.md that
# holds the sentence has pasted the step instead of pointing at the shared file.
SHARED_PARTS: dict[str, str] = {
    "1. Load project config": "If any required field in Project (Issue tracker, Project name, Team, Ticket prefix) is missing, stop and output",
    "2. Tracker resolution": "Do not invent an adapter.",
    "3. Current ticket": "**Case B — zero In-Progress tickets assigned to me:**",
    "4. Test command": "Pick the command from campaign Test Commands:",
    "5. Local DB safety check": "**Run the local-DB safety check before any test command",
    "6. Changed files": "grep -vxFf",
}
# Skills that need only the tracker embed that one block (see STANDARDS.md).
EMBEDDABLE_PARTS = {"2. Tracker resolution"}
DB_PART = "5. Local DB safety check"

# What Claude Code keeps after it compacts a session: the first ~5,000 tokens of
# each skill and ~25,000 in all, newest first, counted at 4 characters a token.
# See CONTRIBUTING.md § How long a skill may be.
KEPT_PER_SKILL = 20_000
KEPT_IN_ALL = 100_000
# The app puts a line with the skill's folder above the text, inside the same limit.
HEADER = 100
TICKET_SKILLS = [
    "tld-full-auto",
    "tld-setup",
    "tld-write-tests",
    "tld-build",
    "tld-audit",
    "tld-run-test",
    "tld-align",
]
# Skills whose rules or closing steps were lost in compactions, so each must fit whole.
KEPT_WHOLE = ["tld-full-auto", "tld-hub", "tld-pr", "tld-gate", "release-qa"]

# /tld-hub reads one of these when that mode runs; SKILL.md holds only the rules and the tick.
HUB_FILES = [
    "start.md", "checks.md", "relay.md", "land.md", "refill.md", "close.md", "post.md",
    "scan.py", "watch.mjs",
]


def kept_size(name: str) -> int:
    """Characters of a skill as the app keeps it: no frontmatter, plus the folder line."""
    text = (REPO_ROOT / name / "SKILL.md").read_text(encoding="utf-8")
    return HEADER + len(re.sub(r"\A---\n.*?\n---\n", "", text, flags=re.S))


def check_sizes() -> tuple[list[str], str]:
    """Return failures and a summary of the sizes that have a limit."""
    total = sum(min(kept_size(n), KEPT_PER_SKILL) for n in TICKET_SKILLS)
    whole = {name: kept_size(name) for name in KEPT_WHOLE}
    out = [
        f"{name} is {size:,} characters; past {KEPT_PER_SKILL:,} its ending is lost in a compaction"
        for name, size in whole.items()
        if size > KEPT_PER_SKILL
    ]
    if total > KEPT_IN_ALL:
        out.append(
            f"the ticket skills are {total:,} characters together; "
            f"past {KEPT_IN_ALL:,} a compaction drops tld-full-auto"
        )
    line = (
        f"  Ticket skills: {total:,} of {KEPT_IN_ALL:,} characters\n"
        f"  Kept whole, {KEPT_PER_SKILL:,} each: "
        + ", ".join(f"{name} {size:,}" for name, size in whole.items())
    )
    return out, line


def check_hub_files() -> list[str]:
    """Return a failure for every /tld-hub file that is missing or that SKILL.md does not name."""
    skill = (REPO_ROOT / "tld-hub" / "SKILL.md").read_text(encoding="utf-8")
    out = []
    for name in HUB_FILES:
        if not (REPO_ROOT / "tld-hub" / name).is_file():
            out.append(f"tld-hub/{name} is missing; a mode that reads it cannot run")
        if name not in skill:
            out.append(f"tld-hub/SKILL.md never names {name}")
    return out


def check_shared_steps(skill_files: list[Path]) -> list[str]:
    """Return a failure for every way a skill and docs/SHARED_STEPS.md disagree."""
    if not SHARED_STEPS.exists():
        return ["docs/SHARED_STEPS.md is missing"]
    shared = SHARED_STEPS.read_text(encoding="utf-8")
    out = []
    for part, sentence in SHARED_PARTS.items():
        if f"\n## {part}\n" not in shared:
            out.append(f"docs/SHARED_STEPS.md has no part '## {part}'")
        if sentence not in shared:
            out.append(f"docs/SHARED_STEPS.md part '{part}' lost its text: '{sentence}'")
    for sf in skill_files:
        text = sf.read_text(encoding="utf-8")
        rel = sf.relative_to(REPO_ROOT)
        points = "docs/SHARED_STEPS.md` now, then do the parts" in text
        named = re.findall(r"^\| (\d\. [^|]+?) \|", text, re.M) if points else []
        for part in named:
            if part not in SHARED_PARTS:
                out.append(f"{rel} names a part that does not exist: '{part}'")
        if points and not named:
            out.append(f"{rel} points at the shared steps but names no part")
        if DB_PART in named and "**Database guard.**" not in text:
            out.append(f"{rel} uses the Local DB safety check without the Database guard")
        for part, sentence in SHARED_PARTS.items():
            if part not in EMBEDDABLE_PARTS and sentence in text:
                out.append(f"{rel} has its own copy of '{part}'; point at docs/SHARED_STEPS.md")
    return out


def extract_canonical_body(text: str, heading: str) -> str:
    """Pull the body of a canonical block from STANDARDS.md.

    Heading lines may be `### {heading}` or `### Canonical paste-block: {heading}`.
    Body runs from the first non-blank line after the heading until the next
    `### `, `## `, `---`, or EOF. If the body is wrapped in a code fence
    (``` or ````), the fence lines are stripped so embed-comparison works
    against the raw text.
    """
    lines = text.splitlines()
    head_re = re.compile(
        rf"^### (?:Canonical paste-block: )?{re.escape(heading)}\s*$"
    )
    start = None
    for i, line in enumerate(lines):
        if head_re.match(line):
            start = i + 1
            break
    if start is None:
        sys.exit(f"FATAL: canonical heading not found in STANDARDS.md: {heading}")

    end = len(lines)
    in_fence: str | None = None
    fence_re = re.compile(r"^(`{3,})[A-Za-z0-9_+\-]*\s*$")
    for j in range(start, len(lines)):
        L = lines[j]
        m = fence_re.match(L)
        if m:
            tick = m.group(1)
            if in_fence is None:
                in_fence = tick
            elif L.strip() == in_fence:
                in_fence = None
            continue
        if in_fence is not None:
            continue
        if L.startswith("### ") or L.startswith("## ") or L.strip() == "---":
            end = j
            break

    body_lines = lines[start:end]

    # Strip a leading "**When to use:**" preamble paragraph if present.
    # STANDARDS.md headings may include a "When to use:" framing paragraph
    # that explains who the block is for. Embeds in skills do not include it,
    # so it must be excluded from the canonical body for byte-identical comparison.
    if body_lines:
        # Skip leading blank lines.
        i = 0
        while i < len(body_lines) and not body_lines[i].strip():
            i += 1
        if i < len(body_lines) and body_lines[i].lstrip().startswith("**When to use:**"):
            # Advance past the preamble paragraph (until next blank line).
            j = i + 1
            while j < len(body_lines) and body_lines[j].strip():
                j += 1
            body_lines = body_lines[j:]

    # Paste-blocks in STANDARDS.md wrap the canonical text in a code fence
    # (``` or ````), sometimes preceded by a prose preamble. When a fence is
    # present, the fence's interior IS the canonical body — the preamble is
    # just framing and must be excluded. Embeds include only the interior.
    fence_start = fence_end = None
    fence_marker: str | None = None
    for i, L in enumerate(body_lines):
        m = re.match(r"^(`{3,})\s*$", L)
        if m:
            if fence_start is None:
                fence_start = i
                fence_marker = m.group(1)
            elif L.startswith(fence_marker):
                fence_end = i
                break
    if fence_start is not None and fence_end is not None:
        body_lines = body_lines[fence_start + 1 : fence_end]

    while body_lines and not body_lines[0].strip():
        body_lines.pop(0)
    while body_lines and not body_lines[-1].strip():
        body_lines.pop()

    return "\n".join(body_lines).strip()


def main() -> int:
    if not STANDARDS.exists():
        sys.exit(f"FATAL: {STANDARDS} not found")

    contrib_text = STANDARDS.read_text(encoding="utf-8")
    canonical = {h: extract_canonical_body(contrib_text, h) for h, _ in BLOCKS}

    skill_files = sorted(REPO_ROOT.glob("*/SKILL.md"))
    if not skill_files:
        sys.exit("FATAL: no SKILL.md files found at repo root")

    summary: list[str] = []
    drift_failures: list[str] = []

    embed_files = skill_files + ([SHARED_STEPS] if SHARED_STEPS.exists() else [])
    for heading, fingerprint in BLOCKS:
        body = canonical[heading]
        embeds = 0
        diffs = 0
        for sf in embed_files:
            text = sf.read_text(encoding="utf-8")
            if fingerprint not in text:
                continue
            embeds += 1
            if body not in text:
                diffs += 1
                drift_failures.append(
                    f"DRIFT: {sf.relative_to(REPO_ROOT)} :: '{heading}' embed differs from canonical"
                )
        summary.append(f"  {heading}: {embeds} embeds, {diffs} drifted")

    banned_failures: list[str] = []
    for sf in skill_files:
        text = sf.read_text(encoding="utf-8")
        rel = sf.relative_to(REPO_ROOT)
        for banned in BANNED_GLOBAL:
            if banned in text:
                banned_failures.append(
                    f"BANNED HEADER: {rel} contains '{banned}'"
                )
        for banned in BANNED_FILE_LISTS:
            if banned in text:
                banned_failures.append(
                    f"MISSES NEW FILES: {rel} lists changes with '{banned.strip('`')}'; "
                    "use docs/SHARED_STEPS.md part 6"
                )
        if MILESTONE_CHECK_FINGERPRINT in text:
            for banned in BANNED_IN_MILESTONE_CHECK_CONTEXT:
                if banned in text:
                    banned_failures.append(
                        f"BANNED LANGUAGE: {rel} contains '{banned}' "
                        "(old playbook-step language inside milestone-check context)"
                    )

    shared_failures = check_shared_steps(skill_files)
    hub_failures = check_hub_files()
    size_failures, size_line = check_sizes()

    print("Canonical block alignment verification")
    print("=" * 50)
    print(f"  ({len(skill_files)} SKILL.md files scanned.)")
    print()
    for line in summary:
        print(line)
    print()
    print(size_line)
    print()
    if drift_failures:
        print("DRIFT FAILURES:")
        for f in drift_failures:
            print(f"  {f}")
        print()
    if banned_failures:
        print("BANNED-STRING FAILURES:")
        for f in banned_failures:
            print(f"  {f}")
        print()
    if shared_failures:
        print("SHARED-STEPS FAILURES:")
        for f in shared_failures:
            print(f"  {f}")
        print()
    if hub_failures:
        print("HUB-FILE FAILURES:")
        for f in hub_failures:
            print(f"  {f}")
        print()
    if size_failures:
        print("SIZE FAILURES:")
        for f in size_failures:
            print(f"  {f}")
        print()
    if drift_failures or banned_failures or shared_failures or hub_failures or size_failures:
        print(
            f"FAIL: {len(drift_failures)} drift(s), "
            f"{len(banned_failures)} banned string(s), "
            f"{len(shared_failures)} shared-steps problem(s), "
            f"{len(hub_failures)} hub-file problem(s), "
            f"{len(size_failures)} size problem(s)"
        )
        return 1
    print("PASS: every embedded copy is byte-identical to STANDARDS.md canonical")
    return 0


if __name__ == "__main__":
    sys.exit(main())
