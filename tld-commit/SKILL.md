---
name: tld-commit
description: |
  Commit verified work: the per-ticket landing after /tld-full-auto, or an interrupted flow. Use when the user says
  "tld-commit", "commit the ticket", "finish the commit", "approve the commit". Re-runs the tests,
  then offers commit-and-progress (commit, move the ticket to the pre-merge status, surface the next
  ticket) or commit-only (a mid-ticket checkpoint). Pushes the feature branch after committing.
  A ticket with a visible change then gets its after screenshots and storyboard, uploaded to
  the ticket. Never marks a ticket Done and never opens a PR; /tld-pr
  does that at the story's end.
---

# TLD Commit

You are picking up a pending commit. The user was at (or past) the tld-run-test approval gate, chose to do something else (a break, another task, a new conversation), and now wants to finalize the commit.

**No commit happens without the user's explicit approval. This is a hard rule.**

**This skill never marks a ticket Done.** A commit is not a merge, and a ticket reading Done while its code sits on an unmerged branch is the failure [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md) was written from. The furthest "commit and progress" moves a ticket is the project's **pre-merge status** — work complete, awaiting merge.

## When to use this

- Right after `/tld-full-auto` stops at its verified checkpoint, for every ticket of a Story but its last
- In a new conversation that finds the current ticket's work uncommitted
- User explicitly asks to commit the current ticket's work

## Process

### 1. Load project config

Read `.tld/campaign.md` from the current repo root.
If the file does not exist, stop and output:
  "No campaign found in this repo. Run /campaign-init to scaffold one."
  Do not proceed. Do not attempt to resolve project config from any other source.
Parse the four sections: Project, Test Commands, Stack, Commit format.
If any required field in Project (Issue tracker, Project name, Team, Ticket prefix) is missing, stop and output:
  "Campaign file is missing required Project field: {field}. Run /campaign-edit to fix."
The tracker, team, prefix, and project name from this block are the only ones the skill uses for the rest of this run.

**Tracker resolution:**

This skill's ticket and milestone operations are written using neutral adapter names (`get_issue`, `save_issue`, `list_milestones`, and so on). Resolve every such operation against the tracker named in `.tld/campaign.md` → Project → Issue tracker:

- **Jira** (default) — perform each operation per docs/JIRA.md (milestone = Story, ticket = Sub-task, order = rank, status by category, status changes via workflow transitions). docs/JIRA.md § Tool-name map is the 1:1 lookup.
- **Linear** — call the Linear MCP tools directly; they match the adapter names used in this skill. Contract: docs/ADAPTERS.md.
- **Any other tracker** — stop and output:
    "Issue tracker '{tracker}' is not supported by the TLD skills. Supported: Jira, Linear. See LIMITATIONS.md."
  Do not invent an adapter.

### 1a. Identify the pending work

Check for uncommitted changes:
- `git status` to see staged/unstaged files
- `git diff --name-only` to list modified files

If there are no uncommitted changes, stop: "No pending changes found. Nothing to commit."

### 2. Resolve current ticket

**Case A0 — same-session setup context (check this first):** if THIS session already ran a formal `/tld-setup` whose output carries the active ticket (ID, AC, Files to Create/Modify) and nothing since indicates the ticket changed — `/tld-skip` has not run, no other ticket was set up or landed since, and the user has not said otherwise — use that in-conversation context as the current ticket and skip the tracker query below. A session without that context falls through to the cases below unchanged.

Resolve "me" via the tracker's current-user call, then query the configured project for issues that are In Progress AND assigned to me (see docs/JIRA.md for Jira, docs/ADAPTERS.md for Linear).

**Case A — exactly one In-Progress ticket assigned to me:** That is the current ticket. Load it for full description / AC / files / milestone.

**Case B — zero In-Progress tickets assigned to me:** Stop and output:
  "No In-Progress ticket found. Run /tld-setup to pick one up."
Do not guess, do not walk milestones — that is /tld-setup's job.

**Case C — two or more In-Progress tickets assigned to me:** Stop and call `AskUserQuestion` with one option per ticket (each option's label = ticket ID + title). Question text: "Multiple tickets are In Progress — pick the one to act on." Do not guess.

If the tracker is unreachable at any step, stop and output:
  "Cannot reach the issue tracker — aborting. No offline mode."
Do not fall back to cached state; there is none.

### 2a. Local DB safety check

**Run the local-DB safety check before any test command or destructive database operation.**

Read `Stack.Database` from `.tld/campaign.md`. It names every local database this project may use, one or more, each by address and, where two projects can share a port, by container (e.g. `Supabase local at 127.0.0.1:54321 (container supabase_db_abc); stack 2 at 127.0.0.1:54621 (container supabase_db_abc_2)`). A lane picks one of them with the prefix its test commands carry.

Work out which database the commands will reach, without opening any file that is a link:
1. **The command prefix.** If a test command begins by sourcing a file (`. <file> &&` or `source <file> &&`), run that prefix in the same command and print the host and port of each database variable it sets, never a key, token or password: `. <file> && env | grep -E '^(SUPABASE_URL|VITE_SUPABASE_URL|DATABASE_URL|SUPABASE_PROJECT_ID|SUPABASE_DB_PORT)=' | sed -E 's#//[^@/]*@#//#'`, or the equivalent for this project's stack. What the prefix sets wins over any file.
2. **The env files.** Where the prefix sets nothing, the tools read the repo's env files (`.env*`, the platform config). `ls -la` each file's folder to see which are links. A real file: read its database URL lines only. A link into another checkout: leave it closed; the checkout hook that made it refuses a file naming a remote host, so the link counts as local and stands for the first database `Stack.Database` names.
3. **The container.** If `Stack.Database` names a container for that database, confirm with `docker ps --format '{{.Names}} {{.Ports}}'` that this container owns its port; two projects can share a port, and only the container name tells them apart.

If the database found names a host that is not `127.0.0.1` or `localhost`, or is one `Stack.Database` does not name, **HARD ABORT immediately**:

```
🛑 ABORT: [Non-local database detected | Database not named by Stack.Database]

Found: [host:port, and the container that owns the port]
Set by: [the prefix file, env file or config that set it]
Campaign Stack.Database: [value from campaign.md]

This skill runs tests or destructive operations against the database.
Refusing to proceed against a database the campaign does not name as local.

Fix: point the commands at a database Stack.Database names. If this one is local and meant to be used, add it to Stack.Database first.
```

Do not proceed. Do not run any tests. Do not run any commands. Stop completely.

Otherwise say in one line which named database the commands reach and what set it, e.g. `Database: stack 2 at 127.0.0.1:54621 (supabase_db_abc_2), set by .tld/lane-2-env.sh`.

### 3. Re-run tests

Since the codebase may have changed (manual edits, other work on the branch), re-run tests to make sure everything still passes.

**Resolve the test command:**

Determine the affected directory scope:
1. Collect the union of:
   a. Files listed in the ticket's "Files to Create/Modify" section.
   b. Uncommitted paths from `git diff --name-only` and `git diff --name-only --cached`.
2. Classify the scope against campaign Stack paths:
   - All affected paths under `Stack.Backend directory` → backend-only.
   - All affected paths under `Stack.Frontend directory` → frontend-only.
   - All affected paths under `Stack.Landing directory` → landing-only.
   - Mixed, neither, or empty → both/unsure.

Pick the command from campaign Test Commands:
  - backend-only → Backend command.
  - frontend-only → Frontend command.
  - landing-only → Landing command.
  - both/unsure → Full command.

If the chosen command is empty, fall back to the Full command.
If the Full command is also empty, stop and output:
  "No test command defined in .tld/campaign.md Test Commands. Run /campaign-edit to set one."

**Run only the affected tests.** The whole suite runs once, before the PR (`/tld-gate` or `/tld-pr`), not on every ticket.

1. **Find them.** The test files this ticket adds or changes, plus every test file that imports or names a changed file (`git grep -lF '<name>' -- '*.test.*' '*.spec.*'`; Vitest's `related` and Jest's `--findRelatedTests` follow imports for you).
2. **Narrow the resolved command to those files.** Keep its prefix (`. <file> &&`), its build step and its worker limit, and pass the paths to the test runner.
3. **Run the whole resolved command instead** when the change touches a migration, code many features share (a hook, a helper, a common component), test setup, config or a dependency; when step 1 finds nothing; or when the runner cannot take file paths.

A docs ticket runs the tests `/tld-docs` step 4 finds, and no others. In the output, say which tests ran: "affected tests, {n} files" or "whole suite, because {reason}".

Capture full output.

**If tests fail:**

Report the failures and present options:

---

**What's next?**

> **1.** /tld-align — auto-fix the implementation to match tests
>    Best for: failures look like small implementation gaps

> **2.** Fix manually, then run /tld-commit again
>    Best for: complex failures you want to debug yourself

> **3.** /tld-skip — put the ticket back and work on something else
>    Best for: need a detour to understand the issue

Type **1**, **2**, or **3** to proceed.

Stop here. Do not commit.

### 4. Update CHANGE_LOG.md

Read the `Changelog path` from `.tld/campaign.md`'s Stack section. If the value is blank, skip this step. Otherwise, check whether the file at that path was updated; if not, add an entry now. Projects that use a CI changelog gate will fail without it.

### 5. Choose how to land it

If tests pass, show the user what will be committed:

```
## Ready to Commit: [TICKET-ID] — [title]

### Files to commit
[list each file with a one-line note on what changed]

### Test results
All [N] tests passing ([affected tests, n files | whole suite, because ...])

### Commit message
[resolved from .tld/campaign.md Commit format Pattern, with the ticket ID and title substituted in, and ` — TLD verified` appended (` — docs` for a docs ticket)]

### Pictures
[visible change: "After the commit (commit and progress only): after screenshots of [screens], a storyboard each, all uploaded to the ticket." — or, when /tld-full-auto already took an after screenshot of every screen: "Already taken by /tld-full-auto: no new pictures; the upload only, which skips what is already there." — or "Not a visible change: no pictures."]
```

Then ask **how to land it.** Coming out of /tld-full-auto or /tld-run-test the ticket is already verified, so the usual answer is option 1: commit it and move it out of the working set in one step.

---

**What's next?**

> **1.** Commit and progress: commit, move [TICKET-ID] to [pre-merge status], and surface the next ticket (Recommended)
>    Best for: the ticket is finished and verified, the normal case out of /tld-full-auto or /tld-run-test. This is also the right per-ticket choice inside a multi-ticket story. It does not mark the ticket Done — Done is set only after the merge — and it does not open a PR; you still run /tld-pr once at the story's end for a single PR.

> **2.** Commit only: commit and leave [TICKET-ID] In Progress
>    Best for: a checkpoint when more work remains on this ticket. You'll run /tld-commit again and pick "commit and progress" once its work is actually finished.

> **3.** /tld-ticket: file something you noticed, then come back to this gate
>    Best for: a polish item that is not this ticket's work

> **4.** Describe what looks wrong, and I'll help fix it
>    Best for: spotted something that needs correction

Type **1**, **2**, **3**, or **4** to proceed.

### >>> MANDATORY APPROVAL GATE — STOP HERE <<<

**HARD STOP.** Do NOT commit until the user picks a landing mode. Wait for one of:
- "1", "commit and progress", "progress", "commit and update the ticket", "mark done", "done", "land it" → **Commit and progress**: do step 6, step 6a, then step 7. (A user who says "mark done" is saying "this ticket is finished," which is the mode this option means. It still does not write a done-category status — step 7 says what it writes instead, and step 8 tells the user.)
- "2", "commit only", "just commit", "checkpoint", or a bare "commit" → **Commit only**: do step 6, then stop (skip step 7; the ticket stays In Progress).
- Any other generic approval that names no mode ("approve", "lgtm", "looks good", "ship it", "go", "ok", "proceed", "yes"; see STANDARDS.md § Approval keyword set) → take the **Recommended** option 1, **Commit and progress**: do step 6, step 6a, then step 7.
- "3" → invoke `/tld-ticket`, then come back to this gate.
- User describes a problem → suggest `/tld-align` or a manual fix.

Read it the way the user phrased it: **"commit and update the ticket" / "commit and progress" moves the ticket out of the working set (a tracker write) and advances, while a bare "commit" lands just the code and leaves the ticket In Progress.** Do NOT treat silence, partial responses, or questions as approval. Whichever mode lands, step 8 states exactly what happened — including the status it actually wrote — so the user is never left re-running the same command blind.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 6. Commit

Only after the user picks a landing mode (Commit only or Commit and progress):

1. Stage the relevant files: `git add [specific files]` — only files related to this ticket
2. Commit using the `Pattern` from `.tld/campaign.md`'s Commit format section, substituting the ticket ID and title (append ` — TLD verified`, or ` — docs` for a docs ticket). If the campaign's `Co-author` field is non-empty, include that line in the commit trailer; if blank, omit it.
3. Verify the commit succeeded

**Push the branch after committing**, then do NOT open a PR. Push the current feature branch so the work is durable and ready for review — never push to the default branch, never force-push. Opening the PR stays `/tld-pr`'s job (the story-end landing) or the user's own. Note: each push may trigger CI / GitHub Actions — that's expected. **Exception:** if a PR is already open for this branch, do NOT push automatically — stop, tell the user a PR is open, and let them decide (they'll say whether to push). Check with `gh pr view` (or `gh pr list --head <branch>`) if unsure whether one exists.

### 6a. After pictures, storyboard and upload (visible changes only)

Matt's bot builds the team presentation from the pictures on each ticket. Right after the ticket's commit, a ticket that changes something visible gets its after screenshots and a storyboard, and all its pictures go to the ticket through `/attach-mockups`' upload script. This runs in **Commit and progress** mode only: a commit-only checkpoint is not the ticket's last commit, so it takes no pictures. Every part keeps a file that already exists, so running this step again sends the same files and the upload skips each one.

**1. Is it a visible change?** The same test as `/tld-setup` step 7a: a file in the ticket's "Files to Create/Modify" or in its commit sits under the campaign's `Frontend directory`, `Landing directory` or, when the campaign has the line, `Mobile directory`, leaving out the files that step says never count. Not a visible change: take no pictures, upload nothing, and say so in step 8.

**2. The pictures folder and its screens.** `P="$(cd "$(git rev-parse --git-common-dir)" && pwd)/ticket-pictures/<KEY>"`, the folder `/tld-setup` saved the before pictures in. Its `screens.tsv` gives each screen's slug and page path, one per line. With no `screens.tsv` (the ticket was set up before `/tld-setup` took pictures), choose the screens and slugs the way `/tld-setup` step 7a part 4 does and write the file now; those screens have no before picture.

**Already taken by `/tld-full-auto`?** When `$P` already holds an after screenshot for every screen in `screens.tsv` (`<KEY>-after-<slug>-1440.png`, the name `/tld-full-auto` gives the ones it takes at its verified checkpoint), the after pictures and storyboards are done. Take no screenshots and render nothing: skip parts 3 and 4 and go straight to part 5, the upload. When any screen in `screens.tsv` lacks an after screenshot (a ticket built without full-auto), carry on with part 3 as written.

**3. After screenshots.** Through `with-app.py`, the way `/tld-setup` step 7a parts 5 and 6 describe: it uses the app this worktree runs or starts one and stops it again; the repo's own Playwright at 1440 × 900; for a signed-in screen, the sign-in file `e2e/.auth/pictures.json` in the folder whose Playwright takes the picture, saved again by part 6's script in the same call; every PNG looked at before it is kept. One screenshot per screen, at its page path, named for the commit just made:

```bash
C="$(git rev-parse --short HEAD)"
python3 ~/.claude/skills/storyboard/with-app.py <folder> -- bash -c '
<folder>/node_modules/.bin/playwright screenshot --viewport-size "1440, 900" --wait-for-timeout 3000 "$APP_URL<page path>" "$0/<KEY>-after-<slug>-1440-$1.png"
' "$P" "$C"
```

When `with-app.py` stops with a message, take no after pictures, say so in step 8 with that message, and go to part 5: the before pictures still go to the ticket. Never start a dev server any other way.

**4. The storyboard.** For each screen that has both pictures, write `$P/storyboard-<slug>.json` with the fields `storyboard/README.md` lists, then render it from the product repo's root, so it uses that repo's Playwright:

| Field | Value |
|---|---|
| `key`, `title`, `slug` | The ticket's key and title, and the screen's slug |
| `before_commit` | The commit the before picture shows: the parent of the ticket's first commit (the first line of `git log --reverse --format=%h --grep='<KEY>[^0-9]'`, then `git rev-parse --short <that>^`) |
| `after_commit` | `$C` |
| `pr` | Empty: there is no PR yet |
| `before`, `after` | The two picture file names, a heading each, and a caption saying only what that screenshot shows |
| `unchanged` | What the ticket left as it was, from its description and AC |
| `sources` | The files the ticket changed, and the ticket key |

```bash
bash ~/.claude/skills/storyboard/render.sh "$P/storyboard-<slug>.json"
```

It writes `$P/<KEY>-storyboard-<slug>.png`. When the script stops (a missing field, a picture of the wrong size), report its message in step 8; never work around it. A screen with no before picture gets no storyboard: say which.

**5. Upload the pictures.** Jira only: on another tracker, leave the pictures in the folder and say so in step 8. Write `$P/upload.tsv`, one line per picture in the folder (every before, after and storyboard PNG): the ticket key, a tab, the picture's full path. An empty list means nothing to upload. Run the dry run, which must list every picture under this ticket's Drive folder and no other ticket's, then the real upload, with the Jira site and email that `acli jira auth status` prints. Uploading is part of this step and needs no separate yes, for this ticket's own pictures only:

```bash
bash ~/.claude/skills/attach-mockups/attach-mockups.sh "$P/upload.tsv" --dry-run
JIRA_SITE=<site> JIRA_EMAIL=<email> bash ~/.claude/skills/attach-mockups/attach-mockups.sh "$P/upload.tsv" </dev/null
```

`</dev/null` keeps it from waiting for a typed answer: the script signs in by itself with the saved Google and Jira sign-ins, and never shows a token. It skips a file already in the ticket's Drive folder and a link already on the ticket, so running it again creates no duplicates. Its last line must read `0 failed`; run it once more after a failure. Still failing, or a sign-in is missing: leave the pictures in the folder, and step 8 shows the script's message and this command with `$P` written out in full, for the user to run in a terminal tab. An upload that fails never blocks the ticket. Then check the ticket the way `/attach-mockups` step 5 does: every picture has exactly one Weblink, and none is in Jira's own files.

### 7. Progress the ticket (Commit and progress mode only)

**Skip this entire step if the user chose Commit only** — the commit is done and the ticket stays In Progress.

If the user chose **Commit and progress**:
1. Move the ticket to the **pre-merge status** via `save_issue`. Resolve the status name per [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md) § The pre-merge status — never hardcode a name. If the tracker has no pre-merge status, leave the ticket In Progress and say so in step 8. **Never set a done-category status here:** nothing has been merged, and this skill does not even open a PR.
2. Determine what's next from the current ticket's milestone:
   - Read the milestone's ordered ticket list (Linear: the `## Order` section parsed with the unanchored `({prefix}-\d+)` algorithm; Jira: the milestone Story's child tickets by rank).
   - Walk the Order from the current ticket forward and pick the first ticket whose status is `Todo` (skip every work-complete status — Done, Canceled, and the pre-merge status — plus In Progress).
   - **Next Todo found** → next action is `/tld-setup {next-id}`.
   - **No next Todo** (every later entry is work-complete or In Progress) → next action is `/tld-gate {milestoneId}` — substitute the milestone's actual `id`; never emit the literal `{milestoneId}`. If you cannot capture the id, fall back to a no-arg `/tld-gate` and warn the user explicitly.
   - **Order section malformed or missing** → note it (the commit and the status change already landed): "Committed {ticket} and moved it to {pre-merge status}, but couldn't resolve the next ticket — the milestone Order section is malformed. Fix it by hand: one numbered line per ticket." Do not edit it yourself.

### 8. Output

**Never emit the literal text `{milestoneId}` or `{next-id}`** — substitute the actual values before rendering.

**If Commit only (a checkpoint you chose, leaving the ticket open):**

```
## Checkpoint committed — [TICKET-ID] — [title]
- Commit: [short-sha]
- Files: [list]
- Ticket: still In Progress, by your choice (commit-only). Nothing else is needed now. When the ticket is actually finished, run /tld-commit again and pick "commit and progress" to move it out of the working set.
```

Then present:

---

**What's next?**

> **1.** Keep working on this ticket (Recommended)
>    Best for: the usual reason to commit-only, there's more to do here before it's done

> **2.** /tld-commit, then "commit and progress", once the ticket is finished
>    Best for: that checkpoint was actually the last of the work; land it and move the ticket out of the working set now

> **3.** /tld-pr: open the PR for the branch
>    Best for: end of the story, push the branch and open one PR for review

Type **1**, **2**, or **3** to proceed.

**If Commit and progress:**

```
## Landed — [TICKET-ID] — [title]
- Commit: [short-sha]
- Files: [list]
- Tracker: [TICKET-ID] → [pre-merge status]  (not Done — Done is set only after this branch merges)
- Pictures: [the files step 6a saved, or "taken by /tld-full-auto" when it skipped to part 5, and the upload's `Done:` line — or "Not a visible change: no pictures." — or what is missing and why, with the command that fixes it]
- Next: /tld-setup [next-id]   (or /tld-gate [milestoneId] if the milestone just completed)
```

Then present:

---

**What's next?**

> **1.** Start the next ticket with clean context (Recommended)
>    Best for: standard flow — `/clear`, then run `/tld-setup {next-id}` (or `/tld-gate {milestoneId}` if the milestone just completed)

> **2.** /tld-pr — open a PR for the work so far
>    Best for: end of the story — push the branch and open one PR for all its tickets

Type **1** or **2** to proceed.
