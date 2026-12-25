# Contributing to Adventure Skills

Thanks for taking a look. This document covers how the skills framework is designed to behave, the rules that keep it from breaking, and the canonical text of shared blocks that appear across multiple skills.

## How to contribute

### Test-led philosophy

Adventure Skills drives work through **Test-Led Development (TLD)**: tests are written before any implementation, and the tests ARE the specification. If you can't write a test for an acceptance criterion, the criterion is underspecified.

Write the minimum implementation to make tests pass. No speculative features, no "while I'm in here" refactors, no abstractions beyond what the tests require.

Tests are not a checkpoint. They are the definition of done.

### Hard stops

Skills run a strict phase sequence: **red → review → green → verify → commit**.

- **red** — write failing tests that encode the acceptance criteria
- **review** — present the tests and STOP; wait for the user to approve the spec before any implementation code is written
- **green** — write the minimum implementation to make tests pass
- **verify** — run the full test command and a drift check against the ticket spec
- **commit** — present a manual-QA checklist, STOP, and only commit after explicit user approval

Every transition between phases is a **mandatory hard stop**. A skill that finishes its phase must not invoke another skill, write implementation code after writing tests, or commit before manual-QA approval.

Silence is not approval. Questions are not approval. Only a canonical approval keyword advances the flow — see [STANDARDS.md § Approval keyword set](STANDARDS.md#approval-keyword-set) for the full list.

If a skill's output does not end with a hard-stop directive and a "What's next?" options block, something is wrong — either the skill forgot the gate or the user is about to lose a review opportunity.

### The no-drift rule

Several blocks of prose appear verbatim across multiple skills because the same logic has to run in several places (setup, verification, automated pipeline). **The canonical versions of these blocks live in [STANDARDS.md](STANDARDS.md).** If you need to change the wording or logic of a shared block:

1. Edit the block in [STANDARDS.md](STANDARDS.md) first.
2. Then update every SKILL.md that embeds the block to match exactly.
3. A future CI linter will enforce this (deferred to v0.2). Until then, it's on the contributor.

**A step that several skills run the same way is not a block at all.** It lives once in [docs/SHARED_STEPS.md](docs/SHARED_STEPS.md): project config, tracker, current ticket, test command, local DB safety check, changed files. A skill points at it and names the parts it needs, so one ticket reads those steps once instead of once per phase. The check script fails a skill that pastes its own copy, names a part that does not exist, or runs tests without the Database guard line.

Do NOT edit a block in a single SKILL.md and leave the others stale. Do NOT introduce a local variant with slightly different wording — if a skill needs a context-specific addition, add it as a separate paragraph below the canonical block, not a replacement.

---

## CHANGE_LOG.md scope

`CHANGE_LOG.md` (or whatever path the campaign's `Stack.Changelog path` field points at) is updated by the skills that commit: `/tld-run-test`, `/tld-commit`, `/tld-pr` and `/tld-docs` each read the configured path and add an entry as part of the commit step.

`/tld-docs` adds one only when a changed file sits in a codebase that has a changelog. Docs outside every codebase get no entry unless the repo's own PR doc asks for one.

## Canonical shared blocks

The 11 canonical reusable blocks (6 shared blocks + 5 paste-blocks) have moved to **[STANDARDS.md](STANDARDS.md)**. The rules around editing them (the "no-drift rule" above) still apply — STANDARDS.md is now the source of truth that skill copies must match.

For the canonical set of approval keywords every gate skill accepts, see [STANDARDS.md § Approval keyword set](STANDARDS.md#approval-keyword-set).

---

## How long a skill may be

When a long session is compacted, Claude Code keeps only the start of each skill it used: about the first 20,000 characters, and about 100,000 characters across all of them, newest first. The oldest skill can be dropped completely. In a ticket run the oldest is `/tld-full-auto`, the one that holds the stop conditions.

| Rule | Why |
|---|---|
| `/tld-full-auto`, `/tld-hub`, `/tld-pr`, `/tld-gate` and `/release-qa` each stay under 20,000 characters, rules and stop conditions first | The part that is kept must be the part that stops a bad run |
| The six ticket skills and `/tld-align` stay under 100,000 characters together | Past that, `/tld-full-auto` is the one that is dropped |
| Steps only some runs need go in a file, read when needed: under `docs/` when several skills read it, in the skill's own folder when only that skill does | `docs/TICKET_PICTURES.md` and `tld-hub/land.md` are the examples |
| A skill that runs many times in one session keeps its text short | Every call loads the whole text again: one hub session loaded `/tld-hub` 108 times |
| A description starts with what the skill does, in its first 28 characters | A long skill list is shortened to about that much for skills that are seldom used |

The check script enforces the first two.

---

## `scripts/` — hand-maintained tooling

Four files, none of them skills and none of them shipped in the built plugin (`build-plugin.sh` packages only directories containing a `SKILL.md`). They are edited by hand.

| Script | What it does | How it runs |
|---|---|---|
| `build-plugin.sh` | Packages the skills into `dist/tld-plugin` | By hand, and by `/skills-release` |
| `verify-block-alignment.py` | Fails if any embedded canonical block drifts from STANDARDS.md, a skill copies or misnames a shared step, or the ticket skills outgrow what a compaction keeps | By hand, before a PR |
| `verify-build-plugin.py` | Checks `build-plugin.sh` against its mechanically-checkable AC | By hand |
| `tld-loop.sh` | Ralph-style per-ticket autonomous loop — one fresh `claude -p` per ticket, each driven through `/tld-full-auto`, committed, then moved to the pre-merge status. `--pr` then pushes and opens the PR; `--merge` squash-merges on positively-confirmed green CI and marks the merged tickets Done | By hand, from a project repo's root; the landing flags are per-run permission |

**`tld-loop.sh` is a terminal entry point, not a skill, and nothing in this repo invokes it.** The dependency runs one way: the script shells out to `claude -p`, which invokes `/tld-full-auto` per ticket. `/tld-full-auto` has no knowledge of the script and never calls it, so tracking the file here buys version history, review and a backup — not reachability. Its landing flags do not change that division: `--pr` and `--merge` are deterministic bash in the wrapper, run only because the operator passed the flag, and the inner Claude runs remain hard-denied `git push` and `gh` on every path. `--merge` follows the same discipline as `/tld-hub` — merge only on a positively-confirmed green CI result, believe the merge only after a `gh pr view` re-read says `MERGED`, treat "cannot tell" as "failed" — and only after that confirmation does it mark the run's tickets Done, which is exactly the write [docs/DONE_MEANS_MERGED.md](docs/DONE_MEANS_MERGED.md) permits. It lived outside any repository until it was moved in, which is why the incident recorded in [docs/DONE_MEANS_MERGED.md](docs/DONE_MEANS_MERGED.md) had no diff anyone could review: the script driving the entire autonomous pipeline had no history at all.

Install it as a symlink so the checked-in copy and the one you run cannot drift:

```bash
ln -sf ~/.claude/skills/scripts/tld-loop.sh ~/.claude/tld-loop.sh
```

---

## Campaign File + Milestone Contract

Skills no longer parse a playbook. Structure and runtime state live in two places and nowhere else:

1. **The tracker** — authoritative for the milestone list, per-milestone metadata (purpose, scope, exit criteria), the ordered ticket sequence within each milestone, and every ticket's status (Todo / In Progress / pre-merge / Done / Canceled). One thing it is *not* authoritative for: whether a ticket's code is actually on the default branch. `Done` is a claim, and git is the record — see [docs/DONE_MEANS_MERGED.md](docs/DONE_MEANS_MERGED.md). How the order is stored is tracker-specific: on Jira it is the sub-tasks' native rank; on Linear it is the `## Order` section of the milestone description, and milestones sort by `sortOrder`.
2. **`.tld/campaign.md`** — a per-repo file holding only static local config: which issue tracker and project to talk to, what test commands to run, where the stack lives, and how commits should be formatted. No milestone list. No Active section. No ticket-order cache.

The rest of this section defines the exact contract both sides must meet.

### `.tld/campaign.md` schema

Four sections, in this order:

```markdown
# Campaign: {Project name}

## Project
- Issue tracker: {tracker}
- Project name: {Project name}
- Team: {Team}
- Ticket prefix: {PREFIX}

## Test Commands
- Backend: {command to run backend tests}
- Frontend: {command to run frontend tests}
- Landing: {command to run landing-site tests, if the project has a landing surface}
- Full: {command to run the full regression suite — used by /tld-gate}

## Stack
- Backend directory: {path}
- Frontend directory: {path}
- Landing directory: {path to landing-site code, if the project has one}
- Database: {the local database(s), e.g. Supabase local at 127.0.0.1:54321; stack 2 at 127.0.0.1:54621}
- Reset command: {optional, v0.3: the command that resets the lane's own local database from empty, or blank}
- Changelog path: {path to repo CHANGELOG, if the project keeps one}

## Commit format
- Pattern: {example, e.g. feat(PREFIX-XXX): title}
- Co-author: {full Co-Authored-By trailer line}
```

That is the whole file. If a skill needs a value that is not in one of these four sections, the value does not exist yet — do not invent a new field inside a skill. File a ticket to extend this contract first.

**Location:** `{repo-root}/.tld/campaign.md`. The directory is gitignored; the file is per-clone.

### Linear milestone description schema (Linear only)

Every milestone must have a description with these six sections, in this order:

```markdown
## Purpose
{one to three sentences — why this milestone exists}

## Scope
{bullet list or prose — what is in and out}

## Order
1. PREFIX-XXX
2. PREFIX-YYY
3. PREFIX-ZZZ

## Exit Criteria
{bullet list — what must be true before the milestone is Done}

## Dependencies
{milestone names or "None"}

## Risk
{Low / Medium / High with a one-line rationale}
```

The `## Order` section is the authoritative ticket sequence for the milestone. It is written by hand; the skills that pick the next ticket read it.

### Order-section parser (the one non-obvious bit)

When `save_milestone` receives `1. PREFIX-199`, Linear silently rewrites it to a markdown link:

```markdown
1. [PREFIX-199](https://linear.app/.../PREFIX-199)
```

Skills will see both forms in the wild — freshly-written milestones before Linear re-renders, mixed hand-edited + auto-linked lists, and older milestones where every line is already linked. The parser has to handle all of them.

**Use this algorithm:**

1. Find the line matching `^## Order\s*$`.
2. Capture every following line until the next `^## ` header or end-of-description.
3. Within that block, scan line-by-line. For each line, find the first regex match of `(PREFIX-\d+)` (unanchored) — this is the ticket ID for that position.
4. The resulting list, in line order, is the ticket sequence.

**Do NOT** anchor the regex on `^\d+\.\s+` — the literal `[` that Linear inserts before the ticket ID breaks any anchor that assumes the ID immediately follows the list marker.

**Do NOT** split on `, ` or assume one ticket per line without the numbered prefix — the contract is "one ticket per numbered list item" and parsers should enforce that shape.

The `PREFIX` comes from `.tld/campaign.md`'s `## Project` → `Ticket prefix` field. Skills compose the regex from that value; it is not hardcoded.

### Writer/reader matrix

Every TLD and campaign skill falls into exactly one category below. This matrix is the drift canary — if a new skill lands and does not fit cleanly, the contract needs to change, not the skill.

| Category | Skills | Write target |
|---|---|---|
| **Writes `.tld/campaign.md`** | `/campaign-init`, `/campaign-edit` | Local file — creates or edits the four sections |
| **Writes tracker structure** (tickets) | `/tld-ticket` | The tracker — creates tickets under the active milestone |
| **Writes tracker ticket status** (state transitions) | `/tld-setup`, `/tld-skip`, `/tld-commit`, `/tld-run-test`, `/tld-pr`, `/tld-docs` | The tracker — flips ticket status (Todo ↔ In Progress ↔ pre-merge). **None of them writes Done** — see the Done-means-merged note below the table. |
| **Writes Done** (after confirming a merge) | `/tld-gate`, `/tld-hub` | The tracker — the only two skills allowed to set a done-category status, and only once the code is confirmed on the default branch. |
| **Read-only** | `/tld-write-tests`, `/tld-build`, `/tld-align`, `/tld-audit` | Nothing in the campaign file or ticket status — queries the tracker and/or the campaign file. `/tld-audit` also posts its findings comment and files out-of-scope findings as tickets |
| **Local-git only** (no tracker, no campaign.md) | `/tld-recenter` | Local git — creates a fresh branch off `main`; refuses if working tree is dirty |
| **Aggregator** (writes indirectly, via sub-skills) | `/tld-full-auto` | Whatever sub-skills write. `/tld-full-auto` runs the pipeline only to a verified checkpoint and stops before commit — it never commits, pushes, opens a PR, or marks Done itself. It is the one aggregator that also writes a tracker resource of its own: a best-effort ticket comment (LOW audit findings on a clean run; the stop reason on any stop). |
| **Merges the default branch** (the only such skill) | `/tld-hub` | A lane's PR + the tracker. Merges on positively-confirmed green CI with the user's merge words on record, then marks the merged tickets Done. A goal composed by `/tld-goal-handoff` does the same for its own Stories; the skill itself only prints text. See the merge note below the table. |
| **Writes release artifacts** (CHANGELOG bump + release branch + GitHub Release) | `/skills-release` | This repo — bumps `CHANGELOG.md`, opens a release-branch PR, and after merge runs `gh release create` to publish a tagged GitHub Release. Then watches the marketplace auto-bump workflow that runs in `Jbrawner/claude-skills`. Does not touch the tracker or `.tld/campaign.md`. |

**Done means merged.** A ticket may reach a done-category status only after its code is confirmed on the default branch, so the status-writing skills above stop at the project's **pre-merge status** (`In PR` by default) instead. Only two skills write Done: `/tld-gate`, whose reconciliation pass confirms the merge first, and `/tld-hub`, which confirms its own merge before transitioning. One exception, claimed by outcome rather than label: a ticket whose realized diff is empty has nothing to merge and may be marked Done directly, saying so. The rule, the incident that produced it, and the merge-confirmation procedure are in [docs/DONE_MEANS_MERGED.md](docs/DONE_MEANS_MERGED.md). Changing a skill so it writes Done earlier is the one edit in this repo that reintroduces a known production failure — do not.

`/tld-gate` both reads and writes: it verifies the milestone, and on a PASS it closes out the tickets whose merges it just confirmed. It never writes Done on an unconfirmed or unverifiable merge.

`/tld-pr` is the TLD family's landing step: it commits the verified work (if not already committed), moves the ticket to the pre-merge status, pushes the feature branch, and opens a pull request — then stops before merge. On the human-landed path it is the only ticket-flow skill that pushes a branch or opens a PR in the current repo (the `/skills-release` tooling aside). It refuses to run on the default branch.

`/tld-hub` is the single deliberate exception to "merging is never automated," and it is worth understanding why the exception is safe before extending it. It merges only a PR whose tickets each went through `/tld-full-auto`, only with the user's own merge words on record, and only on a positively-confirmed green CI result — red, unfinished, conflicted, and unknown all stop the merge. It turns on GitHub's auto-merge on the first two conditions, never earlier, because GitHub then merges on green without asking the hub.

**Do not widen the merge condition.** "Probably passed," "auto-merge will handle it," and "no checks configured, assume fine" are each a way for an unreviewed change to reach the default branch unannounced.

`/tld-run-test` appears under "Writes ticket status" because its QA gate closes the current ticket out on approval (step 5a). If the user declines at that gate, the skill writes nothing.

`/tld-recenter` is the only TLD skill that does NOT load the project config ([docs/SHARED_STEPS.md](docs/SHARED_STEPS.md) part 1). It operates purely on git state (`git status`, `git checkout`, `git pull --ff-only`, `git checkout -b`) and intentionally does not read `.tld/campaign.md` — there is no project config it needs. Every other skill in this matrix loads the campaign first.

### Error handling: tracker unreachable

There is no offline mode. If a tracker call fails (network error, auth failure, rate limit, 5xx), the skill surfaces the error and exits. Skills must not proceed against stale cached state — the campaign file has no ticket-order or status cache by design, so there is nothing to fall back to.

### Rule: no local state cache

Tracker ticket status (Todo / In Progress / pre-merge / Done / Canceled) is the **sole** indicator of runtime position. The campaign file has no `Active.Current`, no `Active.Order`, no per-milestone cache. Resume after `/clear` works by reading the In-Progress ticket from the tracker, not from disk.

Adding a local state cache re-introduces drift risk — don't. If a skill thinks it needs one, it is solving the wrong problem.
