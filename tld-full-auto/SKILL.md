---
name: tld-full-auto
description: |
  Run ONE code ticket hands-off through the whole TLD pipeline (/tld-setup, /tld-write-tests,
  /tld-build, /tld-audit, /tld-run-test), stopping only when something is wrong, then at the verified,
  uncommitted checkpoint. Use when the user says "tld-full-auto", "full auto", "run the whole ticket
  hands off", "only flag me if something breaks". Optional argument: a ticket key; with none it takes
  the next ticket. Handles docs, `no-tests` and migration tickets too. Never commits, pushes, opens a
  PR or marks Done: /tld-commit or /tld-pr lands it.
---

# TLD Full-auto

Drive one code ticket through the whole TLD pipeline with no routine pauses, then **stop at the verified, uncommitted checkpoint: the user lands it.** Full-auto calls the phase skills and re-implements none of them.

The rules and stop conditions come first in this file on purpose: after a long run is compacted, only the start of a skill is kept.

## Rules for the whole run

1. **Call every phase through the Skill tool, in this order:** `/tld-setup`, `/tld-write-tests`, `/tld-build`, `/tld-audit`, `/tld-run-test`. Show every output. Never do a phase's work inline, reorder, or skip silently: a phase with nothing to do still runs and says so. Two ticket paths change the list, and each is announced and reported: docs and no-tests.
2. **A clean "What's next?" is pre-approved.** Clean means RED confirmed, a GREEN build, or an audit with nothing in stop 9; an audit with only MEDIUM or LOW findings is clean even though its slot 1 says to fix them. Take the option that moves the flow forward, by **meaning, not by number**: several skills put a repair in slot 1, and anywhere but that audit a repair there means the result was not clean, so stop. The one exception is a red or drifted `/tld-run-test`: step 5 gives it one repair cycle first. Each phase ends with its own "HARD STOP, you are DONE, wait for the user"; that is written for a person running it alone. On a clean result, acknowledge it and go on to the next phase. A phase's detours (`/tld-ticket`, `/tld-skip`) are never taken. An `AskUserQuestion` from a phase is a stop, never a routine gate.
3. **The commit gate is the hand-off.** `/tld-run-test` ends at a manual QA and commit gate. Full-auto never approves it.
4. **Never commit, push, open a PR, merge, mark the ticket Done, run `/tld-gate` or start another ticket.** The only things it sends out are comments and pictures on this ticket.
5. **Never reset, drop or re-seed a database, and never touch a production host or credential.** Anything ambiguous is a stop.
6. **A stop condition beats rule 2 every time.** Stop the whole run and leave the worktree exactly as it is: no reset, no revert, no clean-up. Post the reason as a comment when a ticket is loaded, print the stop block, and end the turn.
7. **Findings that do not block are recorded, not raised:** one comment on the ticket and a line in the report.

## Stop conditions

| # | Stop when | Where |
|---|---|---|
| 1 | The campaign is missing or invalid, or the tracker is unsupported or unreachable | Any phase |
| 2 | The database is not local, is not named by `Stack.Database`, or stays unreachable after one start attempt | Preflight |
| 3 | The campaign's Backend test command is `skip` | Preflight |
| 4 | A file that was already dirty is in the ticket's file list, or the changelog was already dirty | Preflight, setup |
| 5 | `/tld-docs` stops on a docs ticket; the ticket is a real manual-QA walkthrough; or it is assigned to someone else | Setup |
| 6 | `/tld-setup` asks a question, such as "already Done, proceed anyway?" | Setup |
| 7 | An AC item cannot be written as a test, a new test passes during RED, or the tests will not run after `/tld-write-tests`' one fix pass | Write-tests |
| 8 | The build is not green within `/tld-build`'s 3 attempts (its "What's next?" block is a stop, and `/tld-align` is not run here), or it needs files outside the ticket's list | Build |
| 9 | Any **HIGH** finding, or a finding of any severity that would change a seed row, a migration or validator semantics, or expose data or credentials | Audit |
| 10 | `/tld-run-test` finds no changed files for the ticket: the build did nothing | Run-test |
| 11 | Still red or still drifted after the one `/tld-align` cycle, or align wants to change a test | Run-test |
| 12 | The work would touch a migration, seed data, schema, auth or validator semantics the ticket does not list | Any phase |
| 13 | A Skill call fails, errors or returns no output. That is never "nothing to do" | Any phase |
| 14 | A result the verdict depends on cannot be positively confirmed | Any phase |

Exceptions are in Ticket paths. When one fires, print this and nothing after it:

```
## 🛑 Full-auto stopped — {phase}

| Phase | Skill | Result |
|---|---|---|
| {completed phases} | … | ✅ |
| {stopping phase} | {skill} | ⛔ {one-line reason} |
| {remaining phases} | … | ⏭ not reached |

**Why:** {the finding or failure, verbatim from the phase's output}
**Worktree:** {uncommitted files left in place — nothing was committed or reverted}
**Ticket:** {"still In Progress; stop reason posted as a comment", or that the post failed; before setup ran: "no ticket loaded yet, no comment posted"}
**Resume:** {the exact command to run once it is fixed, e.g. fix X, then /tld-run-test}
```

**HARD STOP after the stop block.** Do not fix the cause, do not retry, do not call another skill. Wait for the user.

## Ticket paths

Settle the path once, right after `/tld-setup`, from the first row that fits. Say it in one line and keep it for the whole run.

| Path | The ticket is on it when | What changes |
|---|---|---|
| **Docs** | `/tld-setup` says docs ticket. Wins over every label | When step 1 is finished, call `/tld-docs {TICKET-ID}` in place of steps 2 to 5. Its approval gate is the checkpoint: do not approve it, go to step 6 |
| **Migration** | Both are true. (a) `/tld-setup` called it manual-QA, or it carries the `no-tests` or `build-only` label. (b) Its description mentions `migration`, `schema`, a column, constraint or CHECK change, or `supabase migration(s)`, or its files are `*.sql` in the migrations folder. A ticket with only (b) stays on the code path | Write tests for any part that can have them (a paired edge function). An AC item about the migration itself that cannot be a test is noted "no automated harness, verified by local apply" and is not stop 7; the rest of stop 7 still fires. The build writes the SQL: green means that is done and any tests that can exist pass, before the migration is applied. Step 5 applies it to the local database. Stop 12 does not fire for the schema work the ticket lists, and stop 10 does not fire |
| **Manual QA** | `/tld-setup` called it manual-QA and it is not on the migration path, whatever its labels | Stop 5. Recommend `/tld-run-test`, which walks the manual checks |
| **No-tests** | It carries the `no-tests` or `build-only` label | Skip step 2 and say "no-tests label: RED phase skipped by design". Green means the code is written and the existing tests still pass. Step 5 is a regression check. Stop 7 does not fire; stop 10 still does |
| **Code** | Everything else | Nothing |

## Steps

The user may give a ticket key; pass it to `/tld-setup` exactly as typed. With none, `/tld-setup` finds the next ticket.

### 0. Preflight

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written. If the Backend test command is `skip` (any case), stop 3 now: recommend `/tld-docs` for a ticket that changes only words, `/tld-build` for any other |
| 2. Tracker resolution | As written. Comments: `addOrEditJiraIssueComment` on Jira, the comment-create call on Linear. Every comment is best effort: if one fails, say so in the report and go on |
| 5. Local DB safety check | As written |

**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.

Then, before calling any phase:

1. **Is the database up?** For local Supabase run `supabase status`, with the lane's command prefix in front when the test commands carry one. Not running: `supabase start` once, the same way, and check again. Still down → stop 2.
2. **What was dirty before?** Look at `git status --porcelain`. Those paths are not this run's work, and `/tld-pr` must keep them out of the commit; `/tld-setup` saves the full list for the later phases (shared steps, part 6). The campaign's `Changelog path` among them → stop 4.

### 1. /tld-setup

1. If it stops on its own error, or asks a question, the run stops with it.
2. Settle the ticket path.
3. **Claim the ticket.** Setup marks it In Progress but does not assign it, and every later phase looks for a ticket that is In Progress **and assigned to me**. Assign it to the current user now if it is not already: Jira, `editJiraIssue` with `assignee: {"id": "<accountId>"}` from `atlassianUserInfo`; Linear, `save_issue`. Assigned to someone else → stop 5; never take it.
4. Compare its "Files to Create/Modify" with `git status --porcelain -uall`; nothing has been written yet, so every path there is older than this run. Any overlap → stop 4.
5. Ignore the next step setup recommends. The order here is fixed.

### 2. /tld-write-tests

Show the test count, the AC coverage and the RED confirmation. Nobody reviews the tests in this run, so stop 7 is the safety net.

### 3. /tld-build

Go on only when the build is green.

### 4. /tld-audit

Show the findings table. Anything in stop 9 stops the run. Record every other MEDIUM and LOW finding in one comment on the ticket ("Full-auto audit notes — MEDIUM/LOW: …") and go on.

### 5. /tld-run-test

It runs the affected tests and the drift check and writes the manual QA plan. Do not approve its commit gate.

| Path | What counts as a pass |
|---|---|
| Code | Tests green, no drift |
| No-tests | The affected tests stay green (it runs the whole codebase command when it finds none) and the file check clean both ways: nothing outside the ticket's list changed, and nothing on it is missing. Missing new tests are not a failure and not drift: the user's manual check is the spec check. Label it **regression clean** |
| Migration | Tests green for any part that has them, and the file check clean both ways, as for no-tests (a ticket that lists no files: only the migration and the files paired with it changed); a migration with no unit test is not a failure or drift. Then apply the migration to the **local** database (never `db reset`) and run the check the ticket implies, such as a query showing the new constraint accepts good values and refuses bad ones. Keep the output as evidence. An error or a failed check is a stop. Label it **locally verified** |

**Red or drifted: one repair cycle, once per run.** Call `/tld-align`, then `/tld-run-test` again. Clean → step 6, and the report says align was used. Otherwise → stop 11. Never run align twice: a loop that keeps fixing is how code drifts away from its spec.

### 6. Pictures and report

**Pictures first, for a visible change only** (a file the ticket lists, or one in a commit it already has, sits under the campaign's `Frontend`, `Landing` or `Mobile directory`): follow `~/.claude/skills/docs/TICKET_PICTURES.md` § At full-auto's checkpoint. It takes the after screenshots and storyboards and uploads them. Missing pictures never stop the run.

Then print the report:

```
## 🛫 Full-auto — {prefix}-{N} verified, ready to land

| Phase | Skill | Result |
|---|---|---|
| Setup | /tld-setup | ✅ {ticket} loaded, In Progress |
| Red | /tld-write-tests | ✅ {N} tests, all failing, {M}/{M} AC covered |
| Green | /tld-build | ✅ {files} files, all tests passing |
| Audit | /tld-audit | ✅ 0 blocking ({k} MEDIUM/LOW recorded) |
| Verify | /tld-run-test | ✅ {affected tests, n files, or whole suite and why} + drift clean — NOT committed (yours to land) |
| Pictures | step 6 | {the after screenshots and storyboards in `ticket-pictures/<KEY>/`, or why none: not a visible change; `with-app.py`'s message; a screen with no before picture} |

**Recorded findings:** {LOW list + "commented on ticket", or "none"}
**Align cycle used:** {yes — what it fixed / no}
**Commit suffix:** {` — TLD verified`; ` — docs` for a docs ticket; ` — unverified` for a no-tests ticket}
**Whole suite:** not run here. It runs once before the PR, in `/tld-gate` or `/tld-pr`.
**Pictures on the ticket:** {the upload's `Done:` line; or, when it failed, its message and the upload command from `/tld-commit` step 6a part 5 with the pictures folder written out in full; or "nothing to upload" with the reason}

**Your manual check — run these before landing:**
{the manual QA table from /tld-run-test, or "All AC covered by automated tests — no manual QA needed."}

**Nothing has been committed, pushed, or marked Done — that is yours to trigger.**
```

| Path | Rows that read differently |
|---|---|
| Docs | One row, `Docs \| /tld-docs \| ✅ words only — {n} tests that read these files passed, or no test reads them — NOT committed`, replaces Red, Green, Audit and Verify |
| No-tests | Red: `⏭ skipped — no-tests label (RED skipped by design)`. Verify: `✅ regression clean — built, NOT spec-verified (no-tests ticket), NOT committed` |
| Migration | Verify: `✅ migration applied to local DB + confirmation check passed — **locally verified** (no automated harness), NOT committed` |

## If the run was interrupted

The ticket stays In Progress and the work stays in the worktree. Do not run `/tld-full-auto` again to resume: with no key it takes the next ticket, and with the same key it writes the tests and the code again over half-finished work. Look at `git status` and run the next phase:

| The ticket's uncommitted files | Next |
|---|---|
| None | `/tld-write-tests` (`/tld-build` for a no-tests ticket) |
| Tests only | `/tld-build` |
| Tests and code | `/tld-audit`, then `/tld-run-test` |

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

## Output

After the report, present:

---

**What's next?**

> **1.** /tld-commit — commit this ticket (Recommended mid-story)
>    Best for: one of many tickets in the story. Pick "commit and progress" to move it to the pre-merge status and go on; the PR comes at the story's end

> **2.** /tld-pr — land the whole branch: commit → push → open PR
>    Best for: this was the last ticket of the story, or a standalone ticket (stops before merge)

> **3.** Describe what your manual check caught — I'll help fix it
>    Best for: the manual QA found a real issue before anything landed

Type **1**, **2**, or **3** to proceed. Neither marks the ticket Done: Done means merged ([docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md)).

**HARD STOP: After outputting the above, you are DONE. Do NOT commit, push, open a PR, mark the ticket Done, or invoke any other skill. Wait for the user to do their manual check and pick an option.**
