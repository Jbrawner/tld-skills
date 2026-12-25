---
name: tld-build
description: |
  Green phase: implement the current TLD ticket so the failing tests pass. Use when the user says
  "tld-build", "build it", "implement the ticket". Runs after /tld-write-tests. Does NOT commit.
---

# TLD Build

You are implementing the functionality for the active ticket. This is the GREEN phase of test-led development: tests already exist and are failing, and your job is to write the minimum implementation to make them pass.

## Process

### 1. Shared steps

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written |
| 2. Tracker resolution | As written |
| 3. Current ticket | As written |
| 4. Test command | As written, with the affected tests only |
| 5. Local DB safety check | As written, before the first test run |

**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.

### 2. Read the tests

Before writing any implementation, read every test file created during `/tld-write-tests`. The tests ARE the specification. Understand:
- What endpoints/functions are expected
- What inputs and outputs are defined
- What error cases are handled
- What data structures are expected

### 3. Implement

Write the implementation code to make all tests pass. Follow these principles:

- **Write the minimum code to pass the tests.** Don't add features, utilities, or abstractions that aren't tested. If something isn't covered by a test, it doesn't belong here.
- **Match existing patterns.** Read the pattern reference files from the setup context. Use the same code style, directory structure, naming conventions, and architectural patterns as the existing codebase.
- **Respect the ticket scope.** Only create/modify files listed in the ticket's "Files to Create/Modify." If you find yourself needing to change files outside this list, stop and flag it — that's scope creep.
- **Handle shared utilities carefully.** If the ticket mentions `_shared/` modules, use the existing ones. Don't create new shared utilities unless the ticket explicitly calls for it.

For different ticket types:
- **Migrations:** Write the SQL migration file. Ensure it's idempotent where possible.
- **Edge Functions:** Create the function directory and index.ts. Wire up routes, validation, auth.
- **Stored Procedures:** Write the SQL function. Include proper error handling and RLS considerations.
- **Frontend Components:** Create the React component files. Use existing design patterns from the codebase.
- **Tests/QA tickets:** These are already handled by `/tld-write-tests`. Build should focus on any supporting infrastructure.

### 4. Run tests

Run the affected tests (shared steps, part 4). The goal is ALL GREEN — every test that was failing should now pass.

**If some tests fail:** Read the failure output carefully. Fix the implementation (not the tests). Run again. **Hard cap: 3 attempts.** Track which attempt you are on (1, 2, 3) so you have a clear stop condition. Do not retry a fourth time — getting stuck after 3 attempts means the failure is not a small implementation gap, and the right next move is `/tld-align`, a manual fix, or putting the ticket back with `/tld-skip`.

**If tests still fail after the 3rd attempt, STOP.** Do NOT silently keep iterating. Do NOT proceed to commit. Report the failures inline, then present:

---

**What's next?**

> **1.** /tld-align — auto-fix the implementation to match tests
>    Best for: failures look like small implementation gaps

> **2.** Fix manually, then run /tld-run-test again
>    Best for: complex failures you want to debug yourself

> **3.** /tld-skip — put the ticket back and work on something else
>    Best for: need a break or a detour to understand the issue

Type **1**, **2**, or **3** to proceed.

**HARD STOP. Do NOT continue past the retry cap without explicit user approval.**

**If tests pass but with warnings:** Note the warnings in your output but don't block on them unless they indicate a real problem.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 5. Output

Report:
- What files were created/modified
- All tests passing (GREEN state confirmed)
- Any concerns or scope questions that came up
- Any warnings from the test run
- This skill does NOT commit. The commit happens when `/tld-run-test` passes.

Then present the options block.

**Pick the (Recommended) marker before rendering:**

Read `.tld/campaign.md` for `Stack.Backend directory` (and treat any path containing "supabase/", "migrations/", or "api/" as backend-side too). The touched files are the ticket's changed files (shared steps, part 6).

- **Mark `/tld-audit` as (Recommended)** if ANY of the following is true:
  - At least one touched file is under `Stack.Backend directory`.
  - At least one touched file path contains `migrations/`, `supabase/`, `api/`, `auth/`, or `rls/` (case-insensitive).
  - The ticket description or AC mentions any of: `endpoint`, `route`, `RLS`, `policy`, `migration`, `auth`, `permission`, `secret`, `credentials`.
- **Otherwise, mark `/tld-run-test` as (Recommended)** — frontend-only / docs-only / landing-only changes rarely benefit from the audit pass and the verify gate is the right next step.

Only one option gets the `(Recommended)` marker. Resolve the marker BEFORE rendering — substitute the literal string ` (Recommended)` into the chosen option's title and substitute an empty string into the other option's title. Never emit the literal `{run-test-marker}` or `{audit-marker}` to the user. If for any reason you cannot determine which option to mark, omit both markers (render neither as Recommended) rather than leak a placeholder.

Render whichever variant matches:

**If `/tld-audit` is recommended:**

---

**What's next?**

> **1.** /tld-run-test — verify, QA, commit on approval
>    Best for: implementation done, ready for the gate

> **2.** /tld-audit — security and architecture review first (Recommended)
>    Best for: new endpoints, tables, auth changes, or data handling

> **3.** /tld-ticket — file something you noticed first
>    Best for: an adjacent issue that is not this ticket's work

Type **1**, **2**, or **3** to proceed.

**If `/tld-run-test` is recommended:**

---

**What's next?**

> **1.** /tld-run-test — verify, QA, commit on approval (Recommended)
>    Best for: implementation done, ready for the gate

> **2.** /tld-audit — security and architecture review first
>    Best for: new endpoints, tables, auth changes, or data handling

> **3.** /tld-ticket — file something you noticed first
>    Best for: an adjacent issue that is not this ticket's work

Type **1**, **2**, or **3** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT run the verification, do NOT commit, do NOT invoke `/tld-run-test`. Wait for the user to pick an option or type a command. Your only job was writing implementation code.**
