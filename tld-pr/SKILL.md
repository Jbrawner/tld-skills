---
name: tld-pr
description: |
  Land a standalone ticket, or a whole Story after its last ticket, as one PR: re-run the tests,
  show exactly what will be committed, pushed and PR'd, HARD STOP for approval, then commit if
  needed, move the ticket(s) to the pre-merge status, push the feature branch, open the PR, and stop
  before the merge. Use when the user says "tld-pr", "make a PR", "open a PR", "land it", "push and
  PR", typically after /tld-full-auto's verified checkpoint. A ticket with a visible change that
  this run commits also gets its after screenshots and storyboard, uploaded to the ticket.
  Refuses mid-Story (points to /tld-commit). Never merges, never marks Done, refuses the default branch, never force-pushes.
---

# TLD PR

Land a verified ticket: commit → move to the pre-merge status → push → open a pull request, and **stop before merge.** This is the TLD family's deliberate "you own the landing" step — `/tld-full-auto` leaves a verified, uncommitted checkpoint, and `tld-pr` is how you ship it once your manual check passes. It also works after `/tld-run-test` or `/tld-commit` have already committed (it will skip the commit and just push + open the PR).

**Nothing pushes or opens a PR without your explicit approval at the gate. Merging is never automated.**

**A Story lands as one PR.** A ticket that belongs to a Story (a Jira Sub-task; a Linear issue in a milestone) is committed with `/tld-commit` while the Story still has open tickets, and `tld-pr` opens one PR for the whole Story after its last ticket (step 2b). Only a **standalone ticket** (a Bug or Task with no parent Story) gets a PR of its own.

**This skill does not mark the ticket Done.** An open PR is not a merge, and a ticket that reads Done while its branch sits unmerged is the exact failure [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md) was written from. `tld-pr` moves the ticket to the project's **pre-merge status** (`In PR` by default) and tells you what closes it out.

## When to use this

- Right after `/tld-full-auto` stops at its verified checkpoint on a standalone ticket, or on a Story's last ticket, and your manual check passed
- After `/tld-run-test` or `/tld-commit` committed locally and you now want a PR
- Any time the current ticket's work is verified and you want it committed (if needed), pushed, and PR'd

Trigger phrases: `tld-pr`, "make a PR", "open a PR", "land it", "land the ticket", "push and PR".

**Use `/tld-commit` instead** if you only want a local commit and no push/PR, and for every ticket of a Story but its last.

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

### 2b. Story check: a Story lands as one PR

If the current ticket is a **standalone ticket** (Jira: not a Sub-task; Linear: in no milestone), skip this step. It gets its own PR.

Otherwise it belongs to a Story (Jira: the Sub-task's parent Story; Linear: its milestone). Read every ticket of that Story with its status (Jira: the Story's Sub-tasks; Linear: the milestone's `## Order`), and list the commits on this branch (`git log origin/{default}..HEAD --format=%s`, with `{default}` resolved as in step 3). Sort each ticket other than the current one:

| The ticket is | It counts as |
|---|---|
| Done, Canceled, or in the pre-merge status | Finished |
| In any other status, with a commit on this branch whose subject names its key | Landing with this PR (step 9 moves it to the pre-merge status) |
| In any other status, with no commit on this branch | **Open** |

**Any open ticket → STOP before committing, pushing or opening anything:**

  "{TICKET-ID} is part of {STORY-KEY} ({story title}), which still has open tickets: {open list}. A Story lands as one PR, after its last ticket. Commit this one with /tld-commit (choose "commit and progress"), then carry on with /tld-setup {first open ticket by rank}. To land the Story without one of its tickets, cancel that ticket in the tracker or move it out of the Story first."

Then end the turn. This is not an approval gate: no keyword and no picked option opens a PR mid-Story.

**No open ticket → this is the Story's end,** and the PR lands the whole Story: step 8 shows the Story, and step 9 titles the PR with the Story key and moves every ticket "landing with this PR" to the pre-merge status along with the current one.

### 3. Branch safety

Determine the current branch (`git rev-parse --abbrev-ref HEAD`) and the repo's default branch (`origin/HEAD` → otherwise `main`, then `master`).

**If the current branch IS the default branch, STOP:**
  "On the default branch ({branch}) — refusing to commit/push a ticket here. Cut a feature branch first (e.g. /tld-recenter), then re-run /tld-pr."
Never commit ticket work directly onto the default branch, and never push to it from this skill.

**Sync check with the default branch (prevents the recurring merge conflict at PR time).**
The usual cause of a conflict when the PR merges is that `{default}` shipped its own release (version bump + changelog) after this branch was cut, so both sides edited the same changelog/version lines. Detect that now:
1. `git fetch origin {default}` (quiet).
2. `git rev-list --count HEAD..origin/{default}` → record as `{behind}` (how many commits `{default}` is ahead of this branch).
   - `{behind}` = 0 → branch is current; no sync needed.
   - `{behind}` > 0 → `{default}` moved forward. The branch will be **rebased onto `origin/{default}` in step 9 before pushing** so the PR merges cleanly. Surface this in the landing plan (step 8).
3. For each `Changelog path` in `.tld/campaign.md`'s Stack section, read `{default}`'s current top version (`git show origin/{default}:{changelog path}`) and compare to this branch's version. **The branch's version must sit strictly ABOVE `{default}`'s.** If it is equal or lower, note the bump it will get during the sync (e.g. main released backend 0.18.0, branch is 0.18.0 → 0.19.0; branch already at 0.15.0 vs main 0.14.1 → keep 0.15.0).
4. **Already-pushed branch with an open PR:** if this branch is already pushed and a PR is open for it, do NOT auto-rebase (rebasing rewrites history and would need a force-push, which this skill never does). STOP and report that main moved forward, and let the user decide.

### 4. Identify what's already done

- `git status --porcelain` and `git diff --name-only` — see what is uncommitted.
- `git log origin/{default}..HEAD --oneline` (or compare against the upstream) — see whether this ticket is already committed.
- Record any pre-existing dirty paths that are NOT part of this ticket's "Files to Create/Modify" (and the configured `Changelog path`). These must never be staged. If a pre-existing dirty path overlaps the ticket's file scope so you cannot tell prior edits from this ticket's work, STOP and ask the user to resolve it.

Two cases:
- **Uncommitted ticket work present** → you will commit it in step 8 after approval.
- **Already committed (clean tree, commits ahead of upstream)** → skip the commit; you will only push + open the PR.

If there is neither uncommitted ticket work nor any unpushed commit, STOP: "Nothing to land — no uncommitted changes and nothing ahead of {default}."

### 5. Local DB safety check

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

### 6. Re-run tests

Each ticket on this branch was verified with its affected tests only. This is the one whole run before the PR.

**Resolve the test command:**

Determine the affected directory scope:
1. Collect the union of:
   a. Files listed in the ticket's "Files to Create/Modify" section.
   b. Uncommitted paths from `git diff --name-only` and `git diff --name-only --cached`, plus every file this branch changes (`git diff --name-only origin/{default}...HEAD`).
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

**Then run, by the first row that fits:**

| The branch | What runs here |
|---|---|
| Only words change in it (every file is on `/tld-docs` step 2's list) | The tests `/tld-docs` step 4 finds for the branch's files, plus each CI job the repo runs for those paths. No whole suite. |
| `/tld-gate` already passed every suite on this exact tree: nothing is uncommitted, and each suite has a `0` in `$(git rev-parse --git-dir)/tld-gate/$(git rev-parse HEAD^{tree})/` | Nothing. Report the gate's results. |
| Step 3 recorded `{behind}` > 0 | The affected tests now (found the way `/tld-build` step 1b does). The whole resolved command runs after the rebase, step 9 item 4e, on the code that will be pushed. |
| Anything else | The whole resolved command, now. |

Capture full output, and say in step 8 which row applied.

**If tests fail, STOP — do NOT commit, push, or open a PR.** Report the failures and present:

---

**What's next?**

> **1.** /tld-align — auto-fix the implementation to match tests
>    Best for: failures look like small implementation gaps

> **2.** Fix manually, then run /tld-pr again
>    Best for: complex failures you want to debug yourself

> **3.** /tld-skip — put the ticket back and work on something else
>    Best for: need a detour to understand the issue

Type **1**, **2**, or **3** to proceed.

### 7. Update CHANGE_LOG.md

Read the `Changelog path` from `.tld/campaign.md`'s Stack section. If the value is blank, skip this step. Otherwise, if the changes are not already committed and the changelog was not updated, add an entry now documenting what changed and the test counts, in the shape the repo's PR doc requires (on a repo that bumps `VERSION` per pull request, that means the bump and a new released section, with `[Unreleased]` left empty). Projects that use a CI changelog gate will fail without it. (If the work is already committed, do not amend it to add a changelog entry — note the omission for the user instead.)

### 8. Present the landing plan for approval

Show the user exactly what will happen:

```
## Ready to land: [TICKET-ID] — [title]
[at a Story's end: ## Ready to land: [STORY-KEY] — [story title] ([N] tickets: [keys])]

### Branch
[current feature branch] → PR into [default branch]

### Sync with [default branch]
[if {behind} = 0: "Up to date with [default] — no rebase needed."]
[if {behind} > 0: "[default] is ahead by [N] commit(s) (e.g. released [versions]). Will rebase this branch onto origin/[default] before pushing. If the changelog conflicts, it auto-resolves — stacks this branch's entry above main's and bumps the version past main's ([old] → [new]). Any non-changelog conflict stops for you."]

### Commit (if uncommitted)
- Files: [list each file with a one-line note on what changed]
- Message: [resolved from .tld/campaign.md Commit format Pattern, ticket ID + title substituted, ` — TLD verified` appended]
[or: "Already committed — will push existing commit(s) and open the PR only."]

### Test results
All [N] tests passing

### Pictures
[a visible change this run commits: "After the commit: after screenshots of [screens]; once the PR is open, a storyboard each, all uploaded to the ticket." — or, when /tld-full-auto already took an after screenshot of every screen: "Already taken by /tld-full-auto: no new pictures; once the PR is open, the upload only, which skips what is already there." — or "Already landed by /tld-commit, pictures done there." — or "Not a visible change: no pictures."]

### Pull request
- Title: [TICKET-ID] — [title]   [at a Story's end: [STORY-KEY] — [story title]]
- Base: [default branch]  ·  Head: [feature branch]
- Will NOT merge — stops after opening the PR

### Tracker
- [TICKET-ID] → [resolved pre-merge status]  (NOT Done — Done is set only after the merge)
[at a Story's end, one line for each ticket step 2b found landing with this PR: [KEY] → [resolved pre-merge status]]
[or, when the tracker has no pre-merge status: "[TICKET-ID] → stays In Progress ([tracker] has no pre-merge status). Done is set only after the merge."]
```

Then present:

---

**What's next?**

> **1.** Approve — commit (if needed), push, and open the PR
>    Best for: manual check passed, ready to land (no merge)

> **2.** /tld-ticket — file something you noticed, then come back to this gate
>    Best for: polish that is not this ticket's work

> **3.** Describe what looks wrong — I'll help fix it
>    Best for: spotted something that needs correction

Type **1**, **2**, or **3** to proceed.

### >>> MANDATORY APPROVAL GATE — STOP HERE <<<

**HARD STOP**, unless the pick already happened. If the message that invoked `/tld-pr` was itself a pick of an option naming a PR ("do the PR", "push and PR", a numbered option whose text says PR), the summary above is the gate and you continue straight to step 9 (see STANDARDS.md § Approval keyword set, "A pick is the approval"). Otherwise do NOT commit, push, or open a PR until the user explicitly approves. Wait for one of:
- Any canonical approval keyword: "approve", "commit", "lgtm", "looks good", "ship it", "go", "proceed", or "1" (see STANDARDS.md § Approval keyword set) → proceed to step 9
- User describes a problem → suggest `/tld-align` or a manual fix, then re-run `/tld-pr`
- "2" → invoke `/tld-ticket`, then come back to this gate

**Do NOT interpret silence, partial responses, or questions as approval.**

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 9. Land it

Only after explicit user approval, in this order:

1. **Commit (only if there is uncommitted ticket work):** stage just this ticket's files (`git add [specific files]` — only files related to this ticket, plus the changelog from step 7 if updated; never `git add -A`/`.`, never stage a pre-existing dirty path recorded in step 4). Commit using the `Pattern` from `.tld/campaign.md`'s Commit format section, ticket ID + title substituted, ` — TLD verified` appended (` — docs` for a docs ticket). Include the campaign's `Co-author` trailer if non-empty; omit it if blank. Never `--amend`. If a pre-commit hook fails, fix the cause and make a NEW commit; do not bypass the hook.
2. **Verify the commit succeeded** (or that the tree was already committed).
3. **After screenshots (only for a ticket item 1 committed, when it is a visible change):** take them now, right after the ticket's commit and before any rebase, the way `/tld-commit` step 6a parts 1 to 3 describe, and note the before commit by part 4's rule at the same time. A ticket an earlier `/tld-commit` landed already has its pictures; leave them. When the ticket's pictures folder already holds an after screenshot for every screen in its `screens.tsv` (`/tld-full-auto` took them at its verified checkpoint, the check in `/tld-commit` step 6a part 2), take none here, and item 8 renders nothing.
4. **Sync onto the latest {default} (only if step 3, Branch safety, recorded `{behind}` > 0):**
   a. `git rebase origin/{default}`.
   b. **Clean rebase** → continue to item 5.
   c. **Conflict ONLY in `Changelog path` file(s)** → auto-resolve: keep `{default}`'s released entries AND re-apply this branch's new entry stacked directly above them; set this branch's version header strictly above `{default}`'s current top version (main released 0.18.0 and branch was 0.18.0 → 0.19.0; branch already 0.15.0 vs main 0.14.1 → keep 0.15.0). Bump the matching version file(s) (package.json, etc.) to the same number. `git add` the resolved files, then `git rebase --continue`.
   d. **Any conflict outside the changelog, or a changelog conflict you cannot mechanically resolve** → `git rebase --abort`, STOP, and report the conflicting files for the user to resolve manually. Never force anything.
   e. After a successful rebase, **run the whole test command** (step 6; for a branch where only words change, that row's tests) on the new base. If tests fail, STOP and report — do not push.
5. **Move the ticket to the pre-merge status** via `save_issue`, and at a Story's end every ticket step 2b found landing with this PR. Resolve the status name per [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md) § The pre-merge status — never hardcode a name, and never fall back to Done when no pre-merge status exists (leave the ticket In Progress and say so). **Do not set a done-category status here under any circumstance:** this skill stops at an open PR, so no merge has been confirmed.
6. **Push the feature branch** to its remote (`git push -u origin {branch}`). Never force-push.
7. **Open the PR ready for review** with `gh pr create --base {default} --head {branch}`, title `[TICKET-ID] — [title]` (at a Story's end `[STORY-KEY] — [story title]`, and the body lists every ticket on the branch), and a body that summarizes what changed, lists the test results, links the ticket, and notes "TLD verified." Capture the PR URL. If the repo gates CI on a label (lab-inventory's `ci:run`), add it now: the branch is verified locally and this is the last push, so CI runs once. **Draft is only for work that is not finished**, and this skill runs on finished work. `ci:run` is a switch, not a one-shot: while it is on, every push re-runs the full suite. So if a fix has to follow (a red CI job, a review change), remove the label before that push (`gh pr edit <N> --remove-label ci:run`) and re-add it once the branch is done.
8. **Storyboard and upload (the same ticket as item 3):** `/tld-commit` step 6a parts 4 and 5, with `pr` set to this PR's number. When item 3 found every after screenshot already taken by `/tld-full-auto`, skip part 4 (its storyboards are done, without a PR number) and run part 5's upload only. Step 11 shows its result.

**Do NOT merge the PR.** Merging stays with the user — this skill always stops at an open PR. "Merge" is the user's word for that step; only `/tld-hub`, for lane PRs, and a goal composed by `/tld-goal-handoff` merge.

### 10. Determine what's next

Runtime state lives in the tracker. From the current ticket's milestone:
1. Read the milestone's ordered ticket list (Linear: the `## Order` section of the milestone description, parsed with the unanchored `({prefix}-\d+)` algorithm; Jira: the milestone Story's child tickets by rank).
2. Walk the Order from the current ticket forward and look up each subsequent ticket's status. **Pick the first ticket whose status is `Todo`** (skip every work-complete status — Done, Canceled, and the pre-merge status — plus In Progress).

- **Next Todo ticket found** → next action is `/tld-setup {next-id}`.
- **No next Todo in this milestone's Order** (every subsequent entry is work-complete or In Progress) → next action is `/tld-gate {milestoneId}` — substitute the milestone's actual `id`; never emit the literal `{milestoneId}`. If you cannot capture the id, fall back to a no-arg `/tld-gate` and warn the user explicitly.
- **Order section malformed or missing** → note it (the work is already landed): "Landed {ticket} and opened the PR, but could not resolve the next ticket — the milestone Order section is malformed. Fix it by hand: one numbered line per ticket." Do not edit it yourself.

### 11. Output

```
## 🚀 Landed — [TICKET-ID] — [title]

- **Commit:** [short-sha] [or "already committed"]
- **Pushed:** [feature branch] → origin
- **PR:** [PR URL]  (ready for review, `ci:run` on where the repo uses it — not merged)
- **Tracker:** [TICKET-ID] → [pre-merge status]  (not Done — Done is set after the merge)
- **Pictures:** [the files item 3 and item 8 saved, or "taken by /tld-full-auto" when item 8 ran the upload only, and the upload's `Done:` line — or "Already landed by /tld-commit" — or "Not a visible change: no pictures." — or what is missing and why, with the command that fixes it]
- **Closes out:** merge the PR, then run `/tld-gate [milestoneId]` to mark it Done
- **Next:** /tld-setup [next-id]   (or /tld-gate [milestoneId] if the milestone just completed)

Review and merge the PR yourself when ready. Run `/clear` then the command above to start the next ticket.
```

**Never emit the literal text `{milestoneId}` or `{next-id}`** — substitute actual values before rendering.

---

**What's next?**

> **1.** Start the next ticket with clean context (Recommended)
>    Best for: PR is open, ready to move on — `/clear`, then run `/tld-setup {next-id}` (or `/tld-gate {milestoneId}` if the milestone just completed)

> **2.** Stay here to review/merge the PR
>    Best for: you want to look at the PR before doing anything else

Type **1** or **2** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT merge the PR, do NOT invoke /tld-setup or any other skill. Wait for the user.**

## Guardrails

- **Never merge.** This skill always stops at an open PR; merging is the user's call.
- **A Story lands as one PR.** Never open a PR while the current ticket's Story still has open tickets (step 2b). Only a standalone ticket gets a PR of its own.
- **Never mark the ticket Done.** Done means merged (docs/DONE_MEANS_MERGED.md). This skill stops before the merge, so the furthest it may move a ticket is the pre-merge status.
- **Never push to the default branch**, and never force-push. Refuse on the default branch (step 3).
- **Stage only this ticket's files** (+ the changelog). Never `git add -A`/`.`; never stage a pre-existing dirty path recorded in step 4.
- **Never `--amend`.** A pre-commit hook failure becomes a new commit, not a bypass.
- **No commit, push, or PR without explicit approval** at the step-8 gate.
