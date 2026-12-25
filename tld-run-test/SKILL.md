---
name: tld-run-test
description: |
  Verification gate: run the tests and the drift check for the current ticket, then present manual
  QA and commit only on the user's approval. Use when the user says "tld-run-test", "run the tests",
  "verify and commit". Runs after /tld-build. Does NOT auto-commit.
---

# TLD Run Test

You are independently verifying the current ticket's implementation. Your job is to run the tests, check for drift from the spec, and commit if everything is clean. This is the quality gate between implementation and committing to git history.

## Process

### 1. Shared steps

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written |
| 2. Tracker resolution | As written |
| 3. Current ticket | As written |
| 4. Test command | As written, with the affected tests only. A command that is `skip` or only prints SKIP sends the ticket to the manual QA gate (step 4) instead of a test run |
| 5. Local DB safety check | As written, before the first test run |

**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.

### 1.5. Manual-QA classification (verify-time)

Classify the active ticket to determine which path to take.

**Manual-QA ticket** — classify as this if ANY of:
- Ticket description or notes contain "manual QA", "no code changes", "walk through", "validate end-to-end", "manual verification"
- "Files to Create/Modify" is "None", empty, or missing from the ticket
- All AC items describe user actions (e.g., "Navigate to...", "Click...", "Verify that...", "Run seed then check...")
- The ticket has no changed files, new files included (docs/SHARED_STEPS.md part 6)

**Code ticket** — everything else (the default).

**If MANUAL-QA ticket, skip steps 2 and 3 and jump directly to step 4 (Manual QA gate).** There are no new tests to run, no files to drift-check, and nothing to commit. The whole purpose is the manual walkthrough.

**If CODE ticket**, proceed to step 2.

### 2. Run the affected tests

Run the affected tests (shared steps, part 4). Do not modify or skip any of them.

Capture the full output.

**If tests fail:** Do NOT commit. Report the failure details directly in the conversation:

- Which tests failed and their error messages
- Your assessment: is this an implementation bug, a test bug, or an AC ambiguity?

Then tell the user: **"Tests failed. Run `/tld-align` to fix implementation, or fix manually."**

Stop here on failure. Do not proceed to drift check or commit.

### 3. Drift check

If tests pass, run a drift check. This catches cases where tests pass but the implementation doesn't actually match the ticket spec. Check:

**File scope check:**
- List the ticket's changed files (shared steps, part 6)
- Compare against the "Files to Create/Modify" list from the ticket
- Flag any files that were changed but aren't in the expected list (unexpected changes). Two kinds of new file are not drift: a test written for this ticket, and what a test run or tool left behind (a report, a log, a cache), which you name in the output
- Flag any files that should have been created/modified but weren't (missing work)

**AC coverage check:**
- Walk through each acceptance criterion from the ticket
- For each AC item, confirm there is at least one passing test that specifically verifies it
- Flag any AC items that don't have clear test coverage

**Pattern conformance check:**
- Compare the implementation against the pattern references from the ticket
- Flag significant deviations from established patterns (different naming conventions, different error handling approach, different file structure)

**If drift is detected:** Do NOT commit. Report the drift findings directly in the conversation with specific fix actions for each issue.

Then tell the user: **"Tests pass but drift detected. Run `/tld-align` or fix manually."**

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 4. Manual QA gate (tests pass, no drift)

If tests pass AND no drift detected, do NOT commit yet. Present a manual test checklist so the user can verify before anything goes into git history.

Generate a manual QA checklist based on the ticket's acceptance criteria and the implementation. Write it as if for a tester who hasn't seen the code. **Use a table format for scannability — no walls of text.**

```
## Manual QA — [ticket ID]

**What changed:** [1-2 sentence plain-English summary from a user perspective]

**Prerequisites:** [Local Supabase running, seeded data, env vars, etc. — or "None" if not needed]

### Test Steps

| # | Test | Run | Pass if |
|---|------|-----|---------|
| 1 | [behavior being verified] | `[exact command, URL, or action]` | [concrete expected result] |
| 2 | [behavior being verified] | `[exact command, URL, or action]` | [concrete expected result] |
| 3 | [behavior being verified] | `[exact command, URL, or action]` | [concrete expected result] |

### Edge cases to poke at
- [optional: anything worth trying manually that automated tests can't cover]
```

**Table formatting rules:**
- **Run column:** Show the exact command, URL, or action inline, wrapped in backticks (e.g., `` `curl http://127.0.0.1:54321/functions/v1/foo` ``). Keep it to one line — if the command is too long for a table cell, shorten the variable parts (e.g., `psql ... -f seed-X.sql`) and put the full command in a follow-up Commands section below. Inline is the default; the Commands section is only for commands too long to fit cleanly.
- **Pass if column:** Keep it to one short sentence. Be specific — not "works correctly" but "returns 16 rows with country names".

Guidelines:
- **Be concrete.** Give exact URLs, curl commands, or UI paths.
- **Only include tests that need manual verification.** Skip things fully covered by automated tests. Focus on what a human eye catches better: data shape, integration, UI rendering.
- **If purely backend logic with no user-facing surface** and automated tests fully cover the AC, say so: "All AC items are covered by automated tests. No manual QA needed." Then still present the standard numbered "What's next?" block so the user can approve, file something they noticed, or flag an issue.
- **Scale to the ticket.** Don't pad.

Then present the options:

**If this is a CODE ticket (has uncommitted changes to commit):**

---

**What's next?**

> **1.** Approve — commit the changes
>    Best for: manual QA passed, ready to commit

> **2.** /tld-ticket — file something you noticed, then come back to this gate
>    Best for: manual QA turned up work that is not this ticket's

> **3.** Describe what failed — I'll fix it
>    Best for: manual QA caught a real issue

Type **1**, **2**, or **3** to proceed.

**If this is a MANUAL-QA ticket (nothing to commit):**

---

**What's next?**

> **1.** Approve — close the ticket out
>    Best for: manual QA passed, ready to move on (moves the ticket to the pre-merge status, not Done — see docs/DONE_MEANS_MERGED.md)

> **2.** /tld-ticket — file something you noticed, then come back to this gate
>    Best for: manual QA revealed polish needed elsewhere

> **3.** Describe what failed — I'll help investigate
>    Best for: manual QA caught a real issue

Type **1**, **2**, or **3** to proceed.

### >>> MANDATORY APPROVAL GATE — STOP HERE <<<

**HARD STOP.** Do NOT commit or write any tracker status until the user explicitly approves. Wait for one of:
- Any canonical approval keyword: "approve", "commit", "lgtm", "looks good", "ship it", "go", "proceed", or "1" (see STANDARDS.md § Approval keyword set) → proceed to step 5
- User describes a problem → report which files likely need fixing, suggest `/tld-align` or manual fix, then re-run `/tld-run-test`
- "2" → invoke `/tld-ticket`, then come back to this gate

**Do NOT interpret silence, partial responses, or questions as approval.**

### 4.5. Update CHANGE_LOG.md

Read the `Changelog path` from `.tld/campaign.md`'s Stack section. If the value is blank, skip this step. Otherwise, check whether the file at that path was updated; if not, add an entry now documenting what changed and test counts. Projects that use a CI changelog gate will fail without it.

### 5. Commit (code tickets) or Skip (manual-QA tickets)

**For code tickets**, only after explicit user approval:

1. Stage the relevant files: `git add [specific files]` — only files related to this ticket, not unrelated changes. Include the changelog file from step 4.5 if it was updated.
2. Commit using the `Pattern` from `.tld/campaign.md`'s Commit format section, substituting the ticket ID and title (append ` — TLD verified`). If the campaign's `Co-author` field is non-empty, include that line in the commit trailer; if blank, omit it.
3. Verify the commit succeeded

**For manual-QA tickets**, there is nothing to commit. Go straight to step 5a.

### 5a. Close the ticket out

Do `/tld-commit` step 7 for this ticket: move it to the pre-merge status, never a done-category one, and work out what comes next from the milestone's order. The user's approval at the gate covers this status change.

**One exception:** a ticket that produced **no code at all**, a manual-QA walkthrough whose realized diff is empty, has nothing to merge. Set it to Done and say in the output that it was marked Done directly because there were no code changes. Judge this from the diff, never from the ticket's label: a "manual-QA" ticket that touched a file is a code ticket.

### 6. Output

**On successful commit (code ticket):**

Report:
- Test results summary (all pass)
- Drift check results (clean)
- Commit hash

### Milestone completion check

Before presenting options, check if this was the last ticket in its milestone:
1. Read the current ticket and note its milestone (the tracker's current-ticket + milestone lookup — see docs/ADAPTERS.md for Linear, docs/JIRA.md for Jira)
2. Read that milestone's ordered ticket list (Jira: the milestone Story's child tickets by rank; Linear: the `## Order` section of the milestone description)
3. Look up each ticket's status
4. Treat the ticket just committed as work-complete (the skill that committed it moves it to the pre-merge status — see docs/DONE_MEANS_MERGED.md; a commit is not a merge, so it is not marked Done)
5. If every ticket in the milestone is work-complete (Done, Canceled, or the pre-merge status), show the milestone-gate option below. Otherwise leave it out.
6. When showing the gate option, substitute the milestone's actual `id` into the `{milestoneId}` placeholder BEFORE rendering — never emit the literal text `{milestoneId}` to the user. If you cannot capture the id (e.g., the `get_milestone` call failed), do NOT render the gate option.

Then present the options block:

---

**What's next?**

> **1.** Start the next ticket with clean context
>    Best for: mid-Story — `/clear`, then run `/tld-setup {next-id}`

> **2.** /tld-pr — push the branch and open the PR
>    Best for: a standalone ticket, or the last ticket of its Story

> **3.** /tld-gate {milestoneId} — run milestone-boundary gate now
>    Best for: this was the last ticket in the milestone; ready for milestone validation
>    *(only shown when every ticket in the current milestone is work-complete — Done, Canceled, or pre-merge; substitute the milestone's actual `id`)*

Type **1**, **2**, or **3** to proceed. Substitute the actual `{next-id}`; with no next ticket, leave option 1 out.

**On manual QA approval (manual-QA ticket, nothing committed):**

Report:
- Manual QA items confirmed
- No changes to commit (manual-QA ticket)

Do the milestone completion check above.

Then present the options block:

---

**What's next?**

> **1.** Start the next ticket with clean context
>    Best for: manual QA is complete — `/clear`, then run `/tld-setup {next-id}`

> **2.** /tld-ticket — file something you noticed during QA
>    Best for: polish that needs its own ticket

> **3.** /tld-gate {milestoneId} — run milestone-boundary gate now
>    Best for: this was the last ticket in the milestone; ready for milestone validation
>    *(only shown when every ticket in the current milestone is work-complete — Done, Canceled, or pre-merge; substitute the milestone's actual `id`)*

Type **1**, **2**, or **3** to proceed. Substitute the actual `{next-id}`; with no next ticket, leave option 1 out.

**On failure (tests fail OR drift detected — before QA gate):**

Report:
- Test failure output or drift findings (reported inline, no file written)

Then present the options block:

---

**What's next?**

> **1.** /tld-align — auto-fix the implementation to match tests
>    Best for: failures look like small implementation gaps

> **2.** Fix manually, then run /tld-run-test again
>    Best for: complex failures you want to debug yourself

> **3.** /tld-skip — put the ticket back and work on something else
>    Best for: need a break or a detour to understand the issue

Type **1**, **2**, or **3** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT close the ticket out, do NOT fix failures yourself, do NOT invoke any other skill. Wait for the user to pick an option or type a command.**
