---
name: tld-setup
description: |
  Start the next TLD ticket: find it (or take a ticket key), mark it In Progress, load its files and
  print the context needed before writing tests. A visible change also gets its before screenshots
  here. Use when the user says "tld-setup", "set up next ticket", "start the next ticket". Always
  the first step of any ticket.
---

# TLD Setup

You are preparing the next ticket for test-led development. Your job is to identify the right ticket, pull its full context from the issue tracker, and give the user everything they need to review before running `/tld-write-tests` or `/tld-full-auto`.

## Inputs

The user may provide:
- A specific ticket ID (e.g., `ABC-149`) — Mode A: use that ticket directly
- Nothing — Mode B: find the next ticket automatically from Linear milestones

Structure and order come from Linear. Local project config comes from `.tld/campaign.md`.

## Process

### 1. Shared steps

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written |
| 2. Tracker resolution | As written |
| 6. Changed files | Only "Save what was there", in step 6 |

### 2. Determine the target ticket

**Mode A — explicit ticket ID provided:**

Validate the ID matches the `{prefix}-\d+` pattern from the campaign. If not, stop and ask the user to re-run with a valid ID.

Call `get_issue` on the ID with `includeRelations: true`. If In Progress, proceed (the user is resuming). Capture `projectMilestone` for context.

If the ticket is already work-complete — Done, Canceled, or in the project's pre-merge status (see [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md)) — use AskUserQuestion:

> Ticket {TICKET-ID} is already {status}. Proceed with setup anyway?

Options, in this order (default is Cancel):

- **Cancel** — abort cleanly. Do not modify the ticket's Linear state. Report: "Cancelled. {TICKET-ID} is {status} and was left untouched. Run `/tld-setup` with no argument to find the next ticket."
- **Proceed anyway** — continue with the existing Mode A flow.

If the user's response is ambiguous, default to **Cancel** (default-No pattern). Only proceed when the user explicitly picks "Proceed anyway".

Skip to step 4.

**Mode B — no ticket ID:**

> **Jira path:** there is no `## Order` text to parse. Walk the milestone **Stories** by rank; for each, list its child **Sub-tasks** ordered by rank (`parent = "<storyKey>" ORDER BY Rank ASC`) and return the first sub-task that is not work-complete (not Done, not Canceled, and not in the pre-merge status — see [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md) § Two questions, two tests), not already In Progress for someone other than you (a sub-task claimed by another assignee is skipped — the multi-person rule), and whose blockers are all work-complete (its `is blocked by` links all resolved — a blocker awaiting a merge has had its work delivered and does not block). A still-blocked sub-task is skipped: take the next ready sub-task by rank, and if every remaining unfinished sub-task is blocked, report the outstanding blockers instead of returning one. Read the sub-tasks with `view: "full"` and `issuelinks` in `fields`: the default view leaves out links, parent and assignee id without an error, so a blocked sub-task would look ready. Resolve "me" via `atlassianUserInfo`. See docs/JIRA.md § Milestone and ordering. The Linear `## Order` walk below does not apply.

1. Call `list_milestones` for the configured project, sorted by `sortOrder` ascending.
2. If the result is empty, stop and output:
     "No milestones in project '{project name}' — create one in the tracker first (Jira: a Story), then add its tickets with /tld-ticket."
3. Walk the milestones in order. For each milestone:
   a. Call `get_milestone` to read its description.
   b. Parse the `## Order` section using the algorithm in step 3.
   c. If the `## Order` section is missing or yields zero ticket IDs, stop and output:
        "Milestone '{name}' has a malformed or missing `## Order` section. Fix it by hand: one numbered line per ticket."
   d. For each ticket ID in the parsed Order, look up its status (batched `list_issues` or per-ticket `get_issue`).
   e. Return the first ticket that is **not work-complete** — skip Done, Canceled, and the project's pre-merge status alike. All three mean the ticket's work is finished; see [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md) § Two questions, two tests.

   _Note: Mode B intentionally accepts In-Progress tickets — this is how `/tld-setup` recovers an orphaned ticket from a prior session. The walks in `/tld-commit`, `/tld-pr` and `/tld-skip` do the opposite (they skip In Progress), because there an In-Progress ticket is one another session holds. The divergence is deliberate._
4. If every ticket in every milestone is work-complete (Done, Canceled, or pre-merge), stop and output:
     "All tickets in all milestones are resolved. Nothing to do." If any of them are sitting in the pre-merge status, add: "{N} are awaiting a merge — /tld-gate closes them out once merged."

### 3. Parse the `## Order` section

Use this algorithm on the milestone description:

1. Find the line matching `^## Order\s*$`.
2. Capture every following line until the next `^## ` header or end-of-description.
3. Within that block, scan line-by-line. For each line, take the first regex match of `({prefix}-\d+)` (unanchored — do NOT anchor on `^\d+\.\s+` because Linear rewrites `1. PREFIX-XXX` to `1. [PREFIX-XXX](url)`, breaking any anchor that assumes the ID immediately follows the list marker).
4. The resulting list, in line order, is the ticket sequence.

The `{prefix}` comes from the Ticket prefix field of the campaign file — it is not hardcoded.

### 4. Pull ticket details

Use `get_issue` with `includeRelations: true` on the target ticket. Extract:
- Title
- Full description
- Acceptance criteria
- Dependencies (`blockedBy` relations)
- Milestone (`projectMilestone`)
- Labels (the `labels` array, e.g. `["effort:low","model:sonnet"]`)
- Any test commands or file references mentioned in the description

### 5. Check dependencies

For each blocker in `blockedBy`:
- Check its status.
- If any blocker is NOT work-complete (Done, Canceled, or the pre-merge status — a blocker whose work is delivered and awaiting a merge does not block), stop and report:
    "Blocked — {blocker-id} is {status}. Resolve it first."

### 6. Mark In Progress

First save which files are already uncommitted (shared steps, part 6), so the later phases can tell them from the ticket's work.

If the ticket's current status is Todo or Backlog, call `save_issue` to set `state` to "In Progress".
If it is already In Progress, leave it alone (user is resuming).
Never write to `.tld/campaign.md` at any point — this skill does not touch the campaign file.

### 7. Load pattern references

Read any files explicitly referenced in the ticket description (pattern refs, existing tests, source files being ported). Use the Test Commands and Stack sections of the campaign file for test-command hints — these values come from campaign, not the ticket.

### 7a. Before pictures (visible changes only)

Matt's bot builds the team presentation from the pictures on each ticket. A ticket that changes something visible gets a before screenshot now, before any code changes. `/tld-full-auto` adds the after screenshot and the storyboard at its verified checkpoint, before the commit; `/tld-commit` or `/tld-pr` adds them right after the commit for a ticket that did not run through full-auto. All three go to the ticket through `/attach-mockups`.

**1. Is it a visible change?** Read `Frontend directory`, `Landing directory` and, when the campaign has the line, `Mobile directory` from `.tld/campaign.md` → Stack. The ticket is a visible change when any path in its "Files to Create/Modify" sits under one of those folders; a blank field matches nothing, and a file no visitor sees (a README, a changelog, `VERSION`, a test) never counts. Any other ticket is not a visible change: take no pictures and skip the rest of this step.

**2. Take them.** For a visible change, follow `~/.claude/skills/docs/TICKET_PICTURES.md` § Before pictures now, before any code changes: once the code changes, the old screen is gone. It says where the pictures go, which screens to take, and how the app is started and stopped. Never start a dev server any other way, and never skip a picture silently: say in the output what is missing and why.

### 8. Manual-QA classification (setup-time)

**Manual-QA ticket** — classify as this if ANY of:
- Ticket description or notes contain "manual QA", "no code changes", "walk through", "validate end-to-end", "manual verification"
- "Files to Create/Modify" is "None", empty, or missing from the ticket
- All AC items describe user actions (e.g., "Navigate to...", "Click...", "Verify that...", "Run seed then check...")

**Code ticket** — everything else (the default).

Record the classification. Use it in step 10 to pick the right options block.

### 9. Recommendation hint (CODE tickets only)

Skip for manual-QA tickets. For code tickets, pick which option to mark **(Recommended)** in the output block.

**Default:** mark `/tld-full-auto` as Recommended.

**Flip to `/tld-build`** if ANY of these are true:
- Ticket has a `no-tests` or `build-only` label
- All files in "Files to Create/Modify" fall under the campaign's `Stack.Landing directory`

**Flip to `/tld-write-tests`** if ANY of these are true:
- Ticket description or AC mentions any of: `endpoint`, `route`, `RLS`, `policy`, `migration`, `auth`, `permission`, `secret`, `credentials`
- "Files to Create/Modify" lists 5 or more files

Evaluate `/tld-build` first, then `/tld-write-tests`. If no flip rule matches, the default stays `/tld-full-auto`. Only one option gets the marker. A docs ticket has its own options block, where `/tld-docs` is always the recommended one. Do not add a "Why recommended" line. The existing "Best for:" lines already explain the tradeoff.

`/tld-audit` is recommended at build-time (see `/tld-build`'s post-implementation hint), not at setup-time — it only has signal once a diff exists. Do not include it as a setup-time flip target.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 10. Output

Present the full ticket context directly in the conversation. Structure your output as:

```
## Active Ticket: {TICKET-ID}

**Title:** {ticket title}
**Milestone:** {milestone name}
**Labels:** {comma-separated backticked labels, e.g. `effort:low`, `model:sonnet` — or `_none_` if the ticket has no labels}

### Description
{full ticket description from the tracker}

### Acceptance Criteria
{extracted AC items as a checklist}

### Test Command
{from campaign.md Test Commands section, matched to the ticket's stack/scope}

### Files to Create/Modify
{extracted from ticket description}

### Pattern References
{files loaded as context, with brief note on why each matters}

### Dependencies
{list with status — all should be work-complete: Done, Canceled, or pre-merge}

### Notes
{any gotchas or special instructions from the ticket description}

### Before pictures
{"Not a visible change — no pictures." or, for a visible change, each saved file's path; or why none was taken (`with-app.py`'s message, files already changed, no `pictures:sign-in` script in the named folder, no Playwright) and the exact command that fixes it}
```

Then tell the user:
- Which ticket was selected and why (position in milestone Order, or "you specified it" for Mode A)
- Summary of what it involves
- Dependencies confirmed clear
- For a visible change with a before picture missing: that it is missing, why, and that it has to be taken before `/tld-write-tests` starts, since the old code is gone after that
- Render a compact recommendation block from the ticket's `labels` array. Extract the value after `model:` from any `model:*` label (expected: `opus`, `sonnet`, `haiku`) and the value after `effort:` from any `effort:*` label (expected: `low`, `medium`, `high`). Then:
  - Output a single line in the form **Recommended:** model `{model}` · effort `{effort}` — using `·` as the separator. Omit the `model `{model}`` portion if there is no `model:*` label; omit the `effort `{effort}`` portion if there is no `effort:*` label; if neither label is present, omit the entire line (and the warning line below) — do NOT render a placeholder.
  - Directly below that line, ONLY if a `model:*` label is present AND the currently running Claude Code model's family does not match the recommendation, add a warning line in the form: ⚠️ Current model is `{current}` — run `/model {recommended}` to match. Determine the current family by reading the environment preamble (which names the model like "Opus 4.8", "Sonnet 4.6", or "Haiku 4.5") and mapping that family to `opus` / `sonnet` / `haiku` (lowercase) for comparison. If the current family matches the `model:*` value, omit the warning line entirely. If there is no `model:*` label, omit the warning line entirely (never compare effort — effort is display-only and has no Claude Code runtime setting).
  - Directly below the recommendation line (and the warning line, if shown), add a **tailored hint line** that nudges the user toward manual stepping or `/tld-full-auto` based on the model+effort combination. The line starts with `Consider:` and is a single sentence. Use this mapping, evaluated in order — the first matching rule wins:
    1. `model:haiku` (any effort) → `Consider: Haiku-scoped work is mechanical — /tld-full-auto is fine.`
    2. `model:opus` + `effort:high` → `Consider: Opus + high suggests pattern-setting / architectural work — manual stepping may give more control than /tld-full-auto.`
    3. `model:sonnet` + `effort:high` → `Consider: Sonnet + high is meaningful design — either manual stepping or /tld-full-auto with a careful manual check works.`
    4. `effort:high` (any other model, e.g. model label missing) → `Consider: effort:high — lean toward manual stepping.`
    5. `model:sonnet` + `effort:low` → `Consider: Sonnet + low is mechanical — /tld-full-auto is fine.`
    6. `model:sonnet` + `effort:medium` → omit the hint line entirely (this is the default case, no nudge needed).
    7. Any other combination (including a ticket with only one of the two labels that doesn't match a rule above) → omit the hint line entirely.
    Skip the hint line entirely if neither label is present (the recommendation line itself is already omitted in that case).

### 9a. Docs or code ticket

**Decide whether this is a docs ticket or a code ticket.** Go by the files, never by the label or the title.

**Docs ticket** — only words change, and every file is one of these:
1. A file people read: `.md`, `.mdx`, `.txt`, a changelog, or the `VERSION` file that goes with it. A file Claude or a program follows (a `SKILL.md`, a `CLAUDE.md`, a prompt, `.tld/campaign.md`) is code, whatever its ending.
2. A file that holds text people see (a locale catalog, a page, a component, an email), where only the visible words change. The code, markup, keys and settings around them stay as they are.
3. A test that checks that exact text.

**Code ticket** — everything else, any ticket that names no files, and any ticket where you are not sure.

A docs ticket is a docs ticket even when step 8 called it manual-QA: docs tickets often say "no code changes". Say which one this is in the output, then present the matching options block.

**If it is a CODE ticket, present:** (apply the `(Recommended)` marker from step 9 to exactly one of options 1, 2, or 3 — never more than one)

---

**What's next?**

> **1.** /tld-write-tests — step-by-step flow
>    Best for: complex tickets, new patterns, unfamiliar territory
>    Flow: write-tests → build → (audit) → run-test → next

> **2.** /tld-full-auto {TICKET-ID} — the whole pipeline, hands off
>    Best for: most code tickets
>    Stops: only when something is wrong, then at the verified checkpoint before the commit

> **3.** /tld-build — skip tests, build directly
>    Best for: landing pages, marketing UI, frontend-only work where tests add no value
>    Flow: build → run-test (manual QA only) → next

Type **1**, **2**, or **3** to proceed.

**If it is a DOCS ticket, present:**

---

**What's next?**

> **1.** /tld-docs — edit, run only the tests that read those files, show the diff, commit on your approval (Recommended)
>    Best for: docs, changelogs, help text, labels and copy

> **2.** /tld-full-auto {TICKET-ID} — the same edit and tests, stopping before the commit
>    Best for: running it alongside other tickets

Type **1** or **2** to proceed.

**If it is a MANUAL-QA ticket and not a docs ticket, present:**

---

**What's next?**

> **1.** /tld-run-test — step-by-step manual walkthrough
>    Best for: first-time QA, tickets with many verification steps
>    Flow: checklist → approve each → mark Done

> **2.** /tld-skip — put the ticket back for later
>    Best for: not the right moment for a walkthrough

Type **1** or **2** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT write tests, do NOT write implementation code, do NOT invoke any other TLD skill. Wait for the user to pick an option or type a command. Your only job was setup.**
