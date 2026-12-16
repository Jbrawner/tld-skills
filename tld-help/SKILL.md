---
name: tld-help
description: |
  Quick reference for all TLD skills: what each does, when to use it, and the standard flow. Use
  when the user says "tld-help", "what are my options", "what can I run", "help".
---

# TLD Help

Print the reference card below, then determine the user's current position in the flow and present context-aware options.

---

## TLD Skills Reference

### Core Flow (run in order)

| # | Skill | What it does | When to use |
|---|-------|-------------|-------------|
| 1 | `/tld-setup` | Loads next ticket from milestone + tracker | Start of every ticket |
| 2 | `/tld-write-tests` | Writes failing tests from the AC | After setup (red phase) |
| 3 | `/tld-build` | Implements code to make tests pass | After tests are written (green phase) |
| 4 | `/tld-audit` | Security + architecture review | After build, before verify (optional) |
| 5 | `/tld-run-test` | Runs tests, drift check, manual QA, commits on approval | After build or audit |
| 6 | `/tld-next` | Moves ticket to the pre-merge status (never Done — Done means merged), determines next step · may mutate next-ticket labels via override loop | After successful commit |

### Automation

**Reading the names:** the **prefix** says who lands the commit — `tld-*` = *you* control commit/push/PR (hands-on, code tickets), `npc-*` = the skill commits *for* you (hands-off, content/doc tickets). The **suffix** says how many human stops — `partial` = more stops, `full` = fewest stops the family's safety allows. `/tld-autoland` is the one exception to the prefix rule: it is the only skill in the framework that merges, and it is gated by a per-ticket label instead of by a stop.

| Skill | What it does | When to use |
|-------|-------------|-------------|
| `/tld-partial-auto` | Chains the full pipeline with 2 human gates (test-spec review + QA), commits on approval, moves the ticket to the pre-merge status | Code tickets you want automated but with review checkpoints |
| `/tld-full-auto` | Runs the pipeline hands-off to a verified checkpoint, then STOPS before commit and preps your manual check; only flags real problems | Code tickets you want driven to ready-to-land unattended, keeping the commit/PR in your hands |
| `/tld-full-auto` on a `no-tests` ticket | Same skill, label-gated path: skips the red phase on purpose and verifies as a regression gate. Checkpoint reads "regression clean, NOT spec-verified" | Real work with no automatable harness (untestable bug, config tweak, skill/doc edit) in a repo that still has a test suite. Label the ticket `no-tests` or `build-only` |
| `/tld-pr` | Lands a standalone ticket, or a whole Story after its last ticket, as one PR: commit → push → open PR, then stops before merge. Refuses mid-Story | After `/tld-full-auto`'s checkpoint on a standalone ticket or a Story's last ticket, when you're ready to ship |
| `/tld-autoland` | **One of two skills that merge** (the other is `/tld-hub`, for lane PRs). Per ticket: fresh branch → `/tld-full-auto` → commit → push → PR → watch CI → squash-merge → back to main → next ticket. One PR per standalone ticket. Accepts a list of IDs; refuses a Story and its sub-tasks. Failures park (work committed + pushed, reason on the ticket) and the run continues | Small bug fixes you'd approve without reading the diff, especially a batch of them. Requires the `auto-land` label per ticket; refuses migrations/auth/RLS/secrets/seed/billing/CI-config outright; never merges on red or unknown |
| `/npc-partial` | Build → STOP for manual QA on uncommitted diff → commit + tld-next on approval | Doc/content tickets where test command is `skip` and you want one QA pause. Refuses to run if the campaign has a real test command |
| `/npc-full` | Build → commit → tld-next, no review pause | Doc/content tickets where test command is `skip` and you trust the build. Refuses to run if the campaign has a real test command |
| `/tld-hub` | Coordinates a wave of lane sessions. A background script watches them with no model use and wakes the hub only when a lane or PR changes: it checks them (liveness, blocking questions, stacks, PRs, Done-before-merge, method, safety, freeze, side sessions, auto-merge), relays your own words, lands one PR at a time and merges it on green after checking every ticket went through `/tld-full-auto`, refills an emptied lane with decision-free backlog, and closes the wave (hands on open work, archives finished lanes, runs `/close-out all`). Never does a lane's dev work. Needs `.tld/hub.md` (docs/HUB_CONFIG.md). Modes: start, tick, relay, land, refill, close | Several lanes are running goals and you want them landed and kept busy while you step away |
| `/tld-lane-watch` | Old name for `/tld-hub tick`, kept so loops started before `/tld-hub` keep working | Nothing new; use `/tld-hub` |

### Recovery + Navigation

| Skill | What it does | When to use |
|-------|-------------|-------------|
| `/tld-align` | Fixes implementation after test failures | After `/tld-run-test` fails |
| `/tld-commit` | Commits the current ticket; asks **commit only** (stay In Progress) vs **commit and progress** (pre-merge status + next). No push/PR, never Done. | Per-ticket landing in a multi-ticket story; or finishing a commit after a detour |
| `/tld-pr` | Lands a standalone ticket, or a whole Story after its last ticket: commit → push → open PR, stops before merge | Story end — one PR for all the story's tickets |
| `/tld-skip` | Reverts to Todo (or Skipped state if the tracker has one) | When a ticket is practically blocked or out of order for today |
| `/tld-cancel` | Marks the current ticket Canceled and removes it from the milestone Order | When a ticket is no longer needed and should not be picked up again |
| `/tld-recenter` | Cuts a fresh branch off the latest default branch (detects via `origin/HEAD` → `main` → `master`); refuses if working tree is dirty | After a PR merges, before starting the next ticket |
| `/tld-save-point` | Recovers your position from milestone + tracker | Start of a new conversation |
| `/tld-dashboard` | Shows progress across all milestones and tickets | When you want the big picture |
| `/lane-map` | Republishes the Lane Map page: every local Supabase stack on this Mac across every product, who holds it, what it is doing, what dev servers and test runs point at it, Docker memory against the limit, ports in use, with a filter per product and a Refresh button that works in the Claude desktop app. Read-only | Several sessions and stacks are running and you've lost track of which is doing what |
| `/close-out` | Asks this session "can I archive you, or is anything lingering?": checks uncommitted files, unpushed commits, background work, dev servers, side sessions, the PR, unanswered questions, unfinished steps, tickets left mid-way and uncaptured follow-ups. Archives at once when all clear; otherwise one table of what lingers and what clears it. `/close-out all` sweeps every other session from this one: one row per session with what lingers and a recommendation, then archives only the rows you pick | A session looks finished and you want it out of the sidebar; `all` when many do |

### Planning

| Skill | What it does | When to use |
|-------|-------------|-------------|
| `/campaign-plan` | Full planning — scope, phases, and tickets, all created in the tracker | Starting a new project from scratch |
| `/milestone-create` | Creates a single milestone (with optional tickets + Order) | Adding one phase without the full /campaign-plan flow |
| `/milestone-sync` | Authors `## Order` sections on existing Linear milestones missing them (Linear only; a no-op on Jira) | When /tld-setup fails because Order is missing or malformed |
| `/tld-ticket` | Creates standardized tracker tickets (feature, bug, QA, polish) | When work needs to be tracked |

### Boundaries + Side Channel

| Skill | What it does | When to use |
|-------|-------------|-------------|
| `/tld-gate` | Full regression at milestone boundaries | When `/tld-next` says a milestone is complete |
| `/tld-side-quest` | Small fix in an isolated worktree | Polish, minor fix, or config tweak |
| `/rls-audit` | RLS + SECURITY DEFINER sweep of the live local database, filing a ticket per confirmed new finding | On a recurring schedule (weekly suits most projects), and after any migration touching policies, grants, or DEFINER functions |
| `/docs-drift-audit` | Sweeps the docs (including ones outside the repo) for claims the code contradicts, filing a ticket per confirmed new finding | On a recurring schedule, and after anything that renames a route, retires a table, or changes a price or limit |
| `/test-audit` | Sweeps the whole suite for tests that cannot fail and tests nothing runs, filing a ticket per confirmed new finding | On a recurring schedule, and after any change to a runner config or a CI test job |
| `/quality-sweep` | Multi-agent read of the whole tree through one lens per run (bugs, failure paths, performance, copy, accessibility and so on), filing a ticket per confirmed new finding | On a recurring schedule, one lens per slot, ranked so the most impactful runs while there is budget left |
| `/sweep-init` | Scaffolds the four sweeps above into a repo: baselines, one thin scheduled wrapper per audit and per lens, and a proposed schedule that spreads the slots | Once per project, when pointing the recurring-check family at a repo that does not have it yet |

### Campaign Config

| Skill | What it does | When to use |
|-------|-------------|-------------|
| `/campaign-init` | Scaffolds `.tld/campaign.md` with the four required sections | Setting up TLD in a new repo |
| `/campaign-show` | Displays the campaign's four sections plus an optional tracker snapshot | When you need to see the current project config |
| `/campaign-edit` | Edits a single field in `.tld/campaign.md` | Updating a test command, stack path, or commit pattern |
| `/campaign-validate` | Schema-only check (no tracker calls) | Offline, or right after `/campaign-edit` to confirm the file parses |
| `/campaign-test` | Pre-flight connection check for the campaign (schema + tracker reachability) | Before `/tld-setup`; after `/campaign-init` |
| `/campaign-remove` | Deletes `.tld/campaign.md` (and the `.tld/` dir if empty) | Tearing down TLD config in this repo |
| `/campaign-portless` | Wires portless so this repo or worktree gets a stable `<name>.localhost:1355` URL (installs portless / trusts certs on first run, then per-project: picks a name + free port, writes `.claude/launch.json`, symlinks worktree `.env.local`, registers the alias) | First time on a machine, or first time in a new repo / worktree that needs its own dev URL |

### Meta

| Skill | What it does | When to use |
|-------|-------------|-------------|
| `/tld-experience` | Turn a lived conversation moment into a candidate skill — drafts a SKILL.md, updates supporting docs (CHANGELOG, tld-help, README always; STANDARDS / CONTRIBUTING / LIMITATIONS / RELEASING / ADAPTERS when applicable), opens a PR | Right after a workflow you want to be a one-liner next time |
| `/tld-release` | Cut a new tagged release: bumps CHANGELOG, opens a release PR, publishes the GitHub Release after merge, watches the marketplace auto-bump workflow. Optional arg: `patch` / `minor` / `major` / `vX.Y.Z` | When you're ready to ship a new version of the plugin to `/plugin update tld@claude-skills` users |

### Standard Flow

```
/tld-setup → /tld-write-tests → /tld-build ──→ /tld-audit ──→ /tld-run-test → /tld-next ──→ /tld-setup (next ticket)
     |                              │              (optional)         │              │
     │                              ▼                                  │ (fail)       └──→ /tld-gate {milestoneId}
     ├─→ /tld-partial-auto (all-in-one, 2 gates, commits on approval) ▼                    (when milestone is complete)
     ├─→ /tld-full-auto (hands-off → verified checkpoint) ─→ your manual check ─→ /tld-commit (per ticket)  ⟶  /tld-pr (PR at story end)
     │                                                            /tld-align ──→ retry
     └─→ /tld-autoland (label-gated, no stops) ─→ full-auto ─→ commit ─→ PR ─→ CI green ─→ MERGED ─→ next ticket
```

Two ways to automate a code ticket. `/tld-partial-auto` chains write-tests → build → audit → run-test → next inside one skill with two hard stops (RED review, QA gate) and commits on approval. `/tld-full-auto` runs the same pipeline hands-off, stops only on real problems, and ends at a verified, uncommitted checkpoint — you do your manual check, then land it: in a multi-ticket story, `/tld-commit` each ticket (choose "commit and progress" to move it to the pre-merge status and advance) and run `/tld-pr` once at the end to open a single PR for the branch; or use `/tld-pr` directly to commit + push + PR a standalone ticket (it stops before merge). The standalone `/tld-audit` step on the manual path is optional but recommended after backend / migration / auth changes.

**A Story lands as one PR, whatever lane builds it.** Its tickets are committed one at a time onto one branch and open one PR after the last. Only a standalone ticket (a Bug or Task with no parent Story) gets a PR of its own. `/tld-goal-handoff` groups any list of keys this way, `/tld-pr` refuses mid-Story, and `/tld-autoland` refuses a Story's tickets.

`/tld-autoland` is the third way, and the only one that ends at *merged* instead of at a gate. It wraps `/tld-full-auto` with the landing steps and takes a batch of standalone tickets: `/tld-autoland AS-31 AS-32 AS-33`. Because there is no merge gate, the gate moves to the door — a ticket needs the `auto-land` label to get in, protected surfaces (migrations, auth, RLS, secrets, seed, billing, CI config) are refused on both the ticket text and the real diff, and nothing merges unless CI is positively green. Anything that goes sideways parks that one ticket with its work committed and pushed, then the run moves on. Reserve it for bug fixes you would approve without reading; everything else belongs on the `/tld-full-auto` → `/tld-pr` path.

**Pictures for visible changes.** A ticket whose files sit under the campaign's frontend, landing or mobile folder gets pictures; any other ticket gets none. `/tld-setup` takes the before screenshots before any code changes. When the worktree runs no app, the skill starts one for the pictures and stops it again. `/tld-full-auto` takes the after screenshots of the same pages when the ticket is verified, before its commit, named `<KEY>-after-<slug>-1440.png`, and renders a storyboard of each screen. For a ticket that did not run through full-auto, `/tld-commit` (commit and progress) or `/tld-pr` takes them right after the ticket's commit, with the commit in the name; when full-auto already took them, those two only run the upload. They are saved in `ticket-pictures/<KEY>/` inside the repo's git folder, which every worktree shares and nothing commits, and go to the ticket's Google Drive folder with `/attach-mockups`' script, which the skill runs itself.

### Tips
- Type the option number (1–N depending on the block) at any "What's next?" prompt to proceed
- `/tld-save-point` in a new conversation replaces the old /compact paste
- `/tld-side-quest` keeps your main context clean
- `/tld-audit` is automatically marked **(Recommended)** by `/tld-setup` when the ticket touches the backend, has migration/auth/RLS in scope, or names an endpoint — run it then for a security pass before verify
- `/tld-dashboard` for a quick progress check anytime
- `/tld-help` doesn't list itself in the reference card above (it's the card)

---

After printing the reference card, check the conversation context and git state to determine the user's current position, then present context-aware options:

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

**If there's an active ticket with uncommitted changes:**

---

**What's next?**

> **1.** /tld-commit — commit pending changes
>    Best for: resume committing after a detour

> **2.** /tld-dashboard — see overall progress
>    Best for: orient yourself before deciding

> **3.** /tld-side-quest — handle a quick fix first
>    Best for: noticed polish worth handling before committing

Type **1**, **2**, or **3** to proceed.

**If there's an active ticket in progress (no uncommitted changes):**

---

**What's next?**

> **1.** /tld-save-point — pick up where you left off
>    Best for: resume the active ticket

> **2.** /tld-dashboard — see overall progress
>    Best for: want the big picture before diving in

> **3.** /tld-side-quest — handle a quick fix first
>    Best for: noticed polish worth handling before resuming

Type **1**, **2**, or **3** to proceed.

**If no context is available:**

---

**What's next?**

> **1.** /tld-save-point — figure out where you are
>    Best for: starting a fresh conversation, recover context

> **2.** /tld-dashboard — see overall progress
>    Best for: want the big picture first

> **3.** /tld-ticket — plan a new ticket
>    Best for: spotted work to track before diving in

Type **1**, **2**, or **3** to proceed.
