# Adventure Skills

A set of Claude Code skills for **Test-Led Development (TLD)**. Drives a project through small Jira tickets one at a time, with hard stops between phases, drift detection against the ticket spec, side quests in isolated git worktrees, and milestone-boundary gate checks.

---

## Philosophy

**Test-led, not test-driven.** In TDD, tests are a discipline you follow while writing code. Here, tests *are the specification*. If you can't write a test for an acceptance criterion, the criterion is underspecified — fix the ticket, not the code. The implementation is whatever minimum amount of code makes the tests pass.

**Hard stops between phases.** Each ticket runs the same sequence: **red → review → green → verify → commit**. Every transition is a mandatory stop. After failing tests are written, the framework pauses for you to review the spec before any implementation is written. After verification passes, it pauses again for manual QA approval before committing. Silence is not approval; only an explicit approval keyword advances the flow. This is the central guardrail — it stops the agent from racing ahead and shipping work you haven't actually inspected.

**Side quests in isolated worktrees.** When you notice a small unrelated fix mid-ticket, `/tld-side-quest` spins up a separate git worktree, handles the fix there, and returns you to the original ticket without polluting the main context or leaking unrelated changes into the active commit.

**Drift detection.** Before committing, the framework re-reads the ticket's acceptance criteria and checks the actual diff against them. If the implementation has drifted from the spec — extra files, missing AC items, scope creep — the gate flags it and asks before proceeding.

**Milestone boundaries are real gates.** After every ticket in a milestone is Done, `/tld-gate` runs the full regression suite, verifies every ticket's status, and confirms the milestone's exit criteria are met before the next milestone opens. Tickets are cheap; milestones are commitments.

**Why this exists.** Long agentic runs drift. They invent helpers, refactor neighbours, swallow failing tests with try/except, and confidently report "done" on work that doesn't match what was asked for. TLD constrains the agent to one ticket at a time, gates every phase change behind explicit human approval, and uses tests-as-spec to catch drift before it ships.

---

## Two flows: TLD and NPC

The framework ships with three routes. Same ticket model, same hard stops, same issue tracker (Jira or Linear). What differs is how the work gets verified.

| | **TLD (core)** | **TLD no-tests path** | **NPC ("no preview check")** |
|---|---|---|---|
| **Pipeline** | red → review → green → verify → commit | green → verify (regression only) → commit | build → (optional QA pause) → commit |
| **Tests** | mandatory; tests ARE the spec | no new tests; the existing suite must stay green | none — explicitly skipped |
| **Drift check** | yes — diff vs ticket AC | file scope only; missing new tests is not drift | none |
| **Best for** | features, bug fixes, anything that touches behavior | bugs with no harness, config tweaks, skill and doc edits in a repo that still has a suite | content edits, doc updates, copy changes, README tweaks |
| **Trigger condition** | `Test Commands.Backend ≠ skip` AND ticket scope touches code | the ticket carries the `no-tests` (or `build-only`) label | `Test Commands.Backend = skip` AND scope is content/docs only |
| **Skills** | `/tld-write-tests`, `/tld-build`, `/tld-run-test`, `/tld-partial-auto`, `/tld-align` | `/tld-full-auto` (label-gated), `/tld-build` | `/npc-partial`, `/npc-full` |

**TLD is the core.** Hard stops, drift detection, and tests-as-spec are the central guardrails — use TLD for any change with functional impact.

**The no-tests path is for real work that has no harness.** A bug you can only confirm by hand, a config change, an edit to the skill files themselves. Label the ticket `no-tests` and `/tld-full-auto` skips the red phase on purpose instead of stopping at "this AC cannot be encoded as a test," then treats the existing suite as a regression gate. The checkpoint is honest about what it proves: regression-clean, not spec-verified. Your manual check is the spec verification. Unlabeled tickets are unaffected.

**NPC has its place.** A typo fix in a marketing page or a README clarification doesn't benefit from a red phase (there's no behavior to test) and dragging it through one wastes time. NPC trades the test-as-spec guarantee for speed on content-shaped work. The diff is the spec; manual review is the verification. NPC refuses to run when the campaign resolves to a real test command, so a repo with a working suite cannot land untested commits through it by accident.

When in doubt, default to TLD. Reach for the no-tests label when the work is genuinely untestable rather than merely inconvenient to test, and let NPC fire only when the campaign's test command is literally `skip` AND the change is text/docs.

### How the work lands

The three routes above decide how a ticket gets *verified*. A separate axis decides who *lands* it — and by default, that is always you.

| Landing mode | Stops at | Skills |
|---|---|---|
| **You land it** (default) | A verified, uncommitted checkpoint, then an open PR. Merging is yours. | `/tld-full-auto` → `/tld-commit` or `/tld-pr` |
| **Autoland** (opt-in per ticket) | Merged into the default branch. No stops at all. | `/tld-autoland` |

**A Story lands as one PR, whatever lane builds it.** Its tickets are built one at a time and committed onto one branch (`/tld-commit` per ticket), and one PR opens after the last: `/tld-pr` at the Story's end, or the Story mark of a goal composed by `/tld-goal-handoff`. Only a standalone ticket, a Bug or Task with no parent Story, gets a PR of its own. `/tld-pr` refuses mid-Story, and `/tld-autoland` refuses a Story's tickets.

**Every skill in this framework stops before merge except two.** `/tld-hub` merges a lane's PR on green, only with the user's merge words on record and only after checking every ticket in it went through `/tld-full-auto`. `/tld-autoland` exists for the category of work where a review gate costs more than it protects: small, obvious bug fixes you'd approve without reading. It runs the same `/tld-full-auto` pipeline, then commits, pushes, opens a PR, waits for CI, and squash-merges — one branch and one PR per standalone ticket, so a batch can be handed over in a single command and one bad fix never blocks the rest.

It is gated hard on the way in, because the merge gate is gone:

- The ticket must carry the **`auto-land`** label. There is no override flag and no approval keyword that admits an unlabeled ticket — you opt each one in when you file it.
- Migrations, schema, auth, RLS, secrets, seed data, billing, and CI/branch-protection config are **refused outright**, label or not — screened once on the ticket text and again on the real diff, because a one-line ticket can still produce a migration.
- Nothing merges on a red check, an unfinished check, a conflict, or any state it cannot positively confirm. Unknown is treated exactly like failed.
- A ticket that fails anywhere is **parked, not dropped**: the work is committed and pushed to its own branch, the reason lands on the ticket, and the run continues to the next one.

If you would want to look at the diff before it hits your default branch, that ticket is not an autoland ticket. Use `/tld-full-auto` and `/tld-pr`.

### Pictures for visible changes

A ticket that changes something visible carries before, after and storyboard pictures, so the team sees the change without running the app. A ticket counts as visible when a file in its "Files to Create/Modify" sits under the campaign's `Frontend directory`, `Landing directory` or `Mobile directory`. Every other ticket gets no pictures.

| Picture | Taken by | When | File name |
|---|---|---|---|
| Before | `/tld-setup` | Before any code changes | `<KEY>-before-<slug>-1440.png` |
| After | `/tld-full-auto` | When the ticket is verified, before its commit | `<KEY>-after-<slug>-1440.png` |
| After, for a ticket that did not run full-auto | `/tld-commit` (commit and progress) or `/tld-pr` | Right after the ticket's commit | `<KEY>-after-<slug>-1440-<short commit>.png` |
| Storyboard | The skill that took the after picture, from the before and after pictures | Right after the after picture | `<KEY>-storyboard-<slug>.png` |

`<slug>` names the screen in lowercase hyphenated words. It is fixed at setup, so the after picture is taken on the same page. When `/tld-full-auto` already took the after pictures, `/tld-commit` and `/tld-pr` take none and render nothing: they go straight to the upload. Screenshots are 1440 × 900 pixels of the running app, taken with the codebase's own Playwright; `storyboard/with-app.py` uses the app the worktree already runs, or starts one on a free port and stops it when the pictures are taken, so your own dev servers are never touched. The pictures are saved in `ticket-pictures/<KEY>/` inside the repo's git folder, where every worktree finds them and nothing is committed. The skill that took the after picture uploads all of them to the ticket's Google Drive folder with `/attach-mockups`' script, and a rerun adds no duplicates. A failed upload never blocks the ticket: the report gives the command to run.

---

## Install

Two paths. Pick one.

### Option A — Symlink the repo

```bash
git clone https://github.com/Jbrawner/tld-skills.git ~/code/tld-skills
ln -s ~/code/tld-skills ~/.claude/skills
```

Restart Claude Code. Commands appear without a namespace prefix:
- TLD: `/tld-help`, `/tld-setup`, `/tld-build`, …
- Campaign: `/campaign-init`, `/campaign-show`, …
- Milestone: `/milestone-create`, `/milestone-sync`, …

Run `/tld-help` to confirm.

**Pros:** works immediately, easy to update with `git pull`, easy to read or hack on the skill source files.
**Cons:** no namespace prefix — if another skill on your machine happens to share a name (`setup`, `build`, etc.), the names collide. Updates are manual.

### Option B — Install as a Claude Code plugin

In Claude Code, run:

```
/plugin marketplace add https://github.com/Jbrawner/claude-skills
/plugin install tld@claude-skills
```

Every command is namespaced under `/tld:`:
- TLD: `/tld:help`, `/tld:setup`, `/tld:build`, …
- Campaign: `/tld:campaign-init`, `/tld:campaign-show`, …
- Milestone: `/tld:milestone-create`, `/tld:milestone-sync`, …

The marketplace at [Jbrawner/claude-skills](https://github.com/Jbrawner/claude-skills) auto-tracks each release of this repo, so `/plugin update tld@claude-skills` pulls the latest version when one ships.

**Pros:** clean `/tld:` namespace prevents conflicts with other skills; one-line update via `/plugin update`; no clone or symlink to maintain.
**Cons:** updates land when a new tagged release ships, not on every `main` commit — so you don't get unreleased changes. If you want bleeding edge or want to hack on the source, use Option A.

### Heads-up about command names below

The Getting Started section uses Option A's command form. If you installed via Option B, mentally substitute:

| Option A (symlink) | Option B (plugin) |
|---|---|
| `/tld-x` | `/tld:x` |
| `/campaign-x` | `/tld:campaign-x` |
| `/milestone-x` | `/tld:milestone-x` |
| `/npc-x` | `/tld:npc-x` |

If the slash commands don't appear after restart, check that `~/.claude/skills` resolves to the cloned directory (Option A) and that each skill subdirectory contains a `SKILL.md` file at its root, or that the plugin is enabled in Claude Code's `/plugin` view (Option B).

---

## Getting Started

Each repo gets its own per-repo campaign config. Once the campaign is in place, every TLD command reads it for the project pointer, test commands, stack paths, and commit format. There is no global "active project" — one campaign per repo.

The flow has four steps:

### 1. Scaffold the campaign

```
/campaign-init
```

Creates `.tld/campaign.md` at the repo root with the four required sections (Project, Test Commands, Stack, Commit format) and bootstraps the nine required workspace labels (`effort:low`, `effort:medium`, `effort:high`, `model:opus`, `model:sonnet`, `model:haiku`, `side-quest`, `no-tests`, `auto-land`). It will ask you which team and project to point at, what command runs your tests, and where your stack lives.

### 2. Verify tracker connectivity

```
/campaign-test
```

Pre-flight check. Verifies the campaign file is well-formed, that the team and project actually exist, that your ticket prefix matches, and that all nine required labels are present. Read-mostly; the only write path is creating any missing labels, and only after you say yes.

### 3. Create or sync milestone structure

If your tracker project is empty:

```
/campaign-plan
```

Walks scope → milestones → tickets and creates everything in the tracker. On Jira that is a milestone **Story** with its tickets as child **Sub-tasks**, ordered by Jira's native rank. On Linear it also writes the `## Order` section on each milestone description that the TLD skills read to know which ticket is next.

If you already have milestones and tickets on Linear but the milestones are missing `## Order` sections (this step is Linear-only — Jira has no Order text):

```
/milestone-sync
```

Authors `## Order` sections on existing milestones using their existing ticket lists. Idempotent — re-running skips milestones that already have a valid Order section.

### 4. Pick up the first ticket

```
/tld-setup
```

Walks the project's milestones in `sortOrder`, finds the first ticket that is not work-complete (not Done, not Canceled, and not in the project's pre-merge status), marks it In Progress, loads its full description and acceptance criteria, and tells you what to run next. From here you're in the standard ticket loop: `/tld-write-tests` → `/tld-build` → `/tld-run-test` → `/tld-next`. Every transition is a hard stop you have to approve.

### Worked example: `.tld/campaign.md`

This is the real campaign file from the Adventure Skills repo itself, showing the four required sections:

```markdown
# Campaign: Adventure Skills

## Project
- Issue tracker: Jira
- Project name: Adventure Skills
- Team: 2ndFoundry
- Ticket prefix: 2ND

## Test Commands
- Backend: cd backend && npm run test:run
- Frontend: cd frontend-next && npm test
- Landing: cd landing && npm test
- Full: cd frontend-next && npm test && cd ../backend && npm run test:run && cd ../landing && npm test

## Stack
- Backend directory: backend
- Frontend directory: frontend-next
- Landing directory: landing
- Database: Supabase local at 127.0.0.1:54321
- Changelog path: CHANGELOG.md

## Commit format
- Pattern: feat/(2ND-XXX): title
- Co-author: Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
```

That is the whole schema. If a skill ever appears to need a value not in one of those four sections, it doesn't — please open an issue.

### Worked example: Linear milestone `## Order` section

Planning skills write `## Order` in plain numbered form:

```markdown
## Order
1. ABC-199
2. ABC-200
3. ABC-202
```

Linear silently rewrites this on save into auto-linked form:

```markdown
## Order
1. [ABC-199](https://linear.app/.../ABC-199-foundation-add-contributingmd...)
2. [ABC-200](https://linear.app/.../ABC-200-foundation-add-limitationsmd...)
3. [ABC-202](https://linear.app/.../ABC-202-foundation-define-campaign-file...)
```

Both forms are valid; the parser reads either, plus mixed lists where one line was hand-edited after Linear linked the rest. The full parser algorithm is in [CONTRIBUTING.md](CONTRIBUTING.md#order-section-parser-the-one-non-obvious-bit).

---

## Compatibility

A few hard assumptions are baked in. Plan around them.

| Area | Assumed | Why it matters |
|---|---|---|
| **Issue tracker** | Jira or Linear | Jira (Cloud, via the Atlassian MCP connector) is the default; Linear is also wired end to end. `/campaign-init` accepts GitHub Issues / Other in the schema, but downstream TLD skills will fail on those until per-tracker adapters land. |
| **Test runner** | Vitest or Jest | The verify phase parses output that looks like Vitest/Jest. Mocha / AVA / `node:test` may technically work; pytest / RSpec / `go test` / `cargo test` are untried. |
| **Local database** | Supabase local; `Stack.Database` names its address, or several when a project runs more than one stack | `/tld-gate` and `/tld-audit`'s RLS checks target `127.0.0.1:54321`. The local-DB safety check resolves the stack the commands will reach (the lane prefix in the test commands, else the env files, never opening one that is a link) and refuses any database `Stack.Database` does not name. Other Postgres setups will fail or produce misleading output. `/rls-audit` is the exception: it resolves the port from the repo's Supabase config or `DATABASE_URL`, works against any Postgres, and refuses any host that is not loopback. |
| **Linear MCP surface** (Linear only) | `save_milestone` does not expose `sortOrder` | Newly-created milestones land at the bottom of the list. Reorder by hand in the Linear UI after `/campaign-plan` or `/milestone-create`. One-time fix per reorder. |
| **Python** | 3.11 or newer, on `PATH` as `python3` | Only `/docs-drift-audit` needs it. Its engine reads the per-repo baseline with `tomllib`, which entered the standard library in 3.11; nothing else is imported from outside the standard library, so there is no install step. Every other skill is unaffected. |
| **Node** | 18 or newer, on `PATH` as `node` | `/test-audit` and `/quality-sweep` ship an engine as a single `.mjs` file each. Both import only `node:fs` and `node:path`, so there is no install step and no dependency to keep current. Every other skill is unaffected. |
| **Release QA contract** | `docs/release-qa/README.md`, `docs/release-qa/FLOW_MATRIX.md` and `docs/release-qa/runs/TEMPLATE.md` in the repo | Only `/release-qa` needs them. They are the whole product-specific half of the walk: the README holds the project config (every key required, plus the optional `Seed` key naming the data a walk prepares before its first sign-in, and an optional `## Servers` table, one row per server the walk can run on: its URL, its automated walk command, how the AI walk reaches it, its build proof, `every row` or `smoke` rows, its render command, run-record name and walk mark, and optionally the checks that have to pass on it before the next tag (`Before the first tag`, which the skill asks about by name) and the console noise it excuses; without the table the walk runs on local only), the matrix holds the flows (a `(smoke)` flow name puts a row on the smoke path), the template holds the run-record shape. Without all three the skill stops and names the missing file rather than inventing a walk. Every other skill is unaffected. |
| **Week plan contract** | `docs/plans/README.md` and `docs/plans/TEMPLATE.md` in the repo, plus one `<date>-week.md` per week anywhere under `docs/plans/` (tracked or not, the contract says which) | Only `/week-plan` needs them. The README holds the project config and the shape of a week, the template holds the shape of a week file, and the dated file holds that week's order and reasons. Status is never in the file: `week-plan/plan-status.sh` reads it live from Jira by status category, so the skill is Jira-only until an adapter lands. An optional `Week release` key (for example `Week of <monday>`) makes each week a Jira release too, and the status script then shows which plan tickets carry it and which tickets in it the plan does not link. Without the README the skill stops and names it. Every other skill is unaffected. |
| **Mockup attachments** | `acli` signed in, `jq` and `curl`, the user's own Atlassian API token (macOS Keychain item `jira-attach-mockups`, or `JIRA_API_TOKEN`), and for Google Drive either the Google Drive connector in Claude (no sign-in) or the Google Cloud CLI signed in as contact@2ndfoundry.com, used when it happens to be signed in | Only `/attach-mockups` needs them, and the picture uploads `/tld-full-auto`, `/tld-commit` and `/tld-pr` run with its script, which need the Jira token saved in the Keychain. `attach-mockups/attach-mockups.sh` uploads each file to its ticket's Google Drive folder under "Jira attachments" and links it under the ticket's Attachments → Weblinks; nothing goes into Jira's own file storage. Claude runs the upload itself, mockups included; when gcloud cannot reach Drive it uploads through the Drive connector, so nobody is asked to sign in to Google. The ticket descriptions must name the PNG files. Jira only. Every other skill is unaffected. |

For the full list, see [LIMITATIONS.md](LIMITATIONS.md). For the issue tracker adapter interface contract (every tracker call the TLD skills make, with parameters, response fields, and edge cases), see [docs/JIRA.md](docs/JIRA.md) for Jira and [docs/ADAPTERS.md](docs/ADAPTERS.md) for Linear. For what a ticket's status is allowed to claim — and why `Done` is written only after a merge is confirmed — see [docs/DONE_MEANS_MERGED.md](docs/DONE_MEANS_MERGED.md).

---

## Resources

| Document | What's in it |
|---|---|
| [LIMITATIONS.md](LIMITATIONS.md) | Known constraints — Jira/Linear only, Vitest/Jest assumed, Supabase local DB assumed |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Test-led philosophy, hard-stop rules, the no-drift rule, and the full Campaign File + Milestone contract (campaign schema, milestone description schema, the `## Order` parser algorithm, and the writer/reader matrix) |
| [STANDARDS.md](STANDARDS.md) | Canonical text of the 15 reusable shared blocks (6 shared + 9 paste-blocks) that appear verbatim across multiple skills (the source of truth for `scripts/verify-block-alignment.py`) |
| [CHANGELOG.md](CHANGELOG.md) | Release history — what's added, changed, and removed |
| [RELEASING.md](RELEASING.md) | How to cut a new release — the 4-step procedure, what the workflow automates, recovery if it fails, and PAT rotation |
| [docs/ADAPTERS.md](docs/ADAPTERS.md) | Issue tracker adapter interface — every MCP call the TLD skills make, parameters and response fields, and edge cases (auto-linking, rate limits) for future Jira / GitHub Issues adapter authors |
| [docs/DONE_MEANS_MERGED.md](docs/DONE_MEANS_MERGED.md) | Why no skill marks a ticket Done before its code is on the default branch — the pre-merge status, how to confirm a merge without grepping commit messages, and the reconciliation check that finds tickets whose Done is a lie |
| [CONTRIBUTING.md § `scripts/`](CONTRIBUTING.md#scripts--hand-maintained-tooling) | The four hand-maintained scripts, including `tld-loop.sh` — the per-ticket autonomous loop you run from a terminal, which no skill invokes |

---

## License

MIT. See [LICENSE](LICENSE).
