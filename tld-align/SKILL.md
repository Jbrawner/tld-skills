---
name: tld-align
description: |
  Fix the implementation after /tld-run-test reports failures. Use when the user says "tld-align",
  "align the implementation", "fix the failures". Reads the failure output and changes
  implementation code to meet the tests; never modifies tests unless it flags that for a user
  decision.
---

# TLD Align

You are fixing an implementation that failed `/tld-run-test`. Your job is to read the failure details, understand what went wrong, fix the implementation (not the tests), and get things back on track for another test run.

## Core Principle

**Tests represent the specification. Implementation must conform to tests.**

The default action is always to fix the implementation. Tests should only change if they genuinely misrepresent the acceptance criteria — and that's a decision for the user, not for you.

## Process

### 1. Load the failure output

Check the conversation history for the `/tld-run-test` failure output. It contains:
- Which tests failed (and their error messages)
- Or which drift issues were found
- An analysis of whether the issue is in implementation, tests, or AC interpretation

If there's no failure context in the conversation, stop and tell the user: "No failure output found. Run `/tld-run-test` first."

### 1a. Shared steps

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written |
| 2. Tracker resolution | As written |
| 3. Current ticket | As written |
| 4. Test command | As written, with the affected tests only |
| 5. Local DB safety check | As written, before the first test run |

**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.

### 2. Diagnose

Categorize each failure into one of three buckets:

**Implementation bug** — The test is correct, the code is wrong. Examples:
- Wrong return value
- Missing error handling
- Incorrect SQL query
- Wrong HTTP status code
- Missing field in response

→ Fix the implementation.

**Drift issue** — Tests pass but implementation doesn't match the spec. Examples:
- Changed files outside the ticket scope
- Missing AC coverage
- Deviated from established patterns

→ Fix the implementation to match the spec.

**Possible test issue** — The test might be wrong. Examples:
- Test expects behavior not described in the AC
- Test has a hardcoded value that doesn't match the ticket spec
- Test setup creates conditions that don't reflect real usage

→ **DO NOT fix the test.** Flag it for the user with this format:

```
⚠️ POSSIBLE TEST ISSUE — needs your decision

Test: [test name]
File: [test file path]
What it expects: [what the test asserts]
What the AC says: [what the acceptance criteria actually states]
The gap: [why these might not match]

Options:
A) Keep the test, fix implementation to match it
B) The test misinterprets the AC — [suggested test change]

Waiting for your call.
```

Stop and wait for the user to decide. Do not proceed with fixes until they respond.

### 3. Fix implementation

For each implementation bug or drift issue:
1. Read the relevant source file
2. Identify the specific lines that need to change
3. Make the fix
4. Briefly note what you changed and why

Do NOT:
- Add features not required by the tests
- Refactor unrelated code
- Change the test files
- Change files outside the ticket scope
- Delete a new file unless you made it for this ticket in this conversation. Git cannot bring an uncommitted new file back: leave it where it is, name it in the output, and ask the user whether it belongs to this ticket

### 4. Pre-verify

After making fixes, run the affected tests (shared steps, part 4) locally to check if things look better. This isn't the official verification (that's `/tld-run-test`), just a sanity check.

If your fix didn't resolve the failure, diagnose further. Don't just keep making changes blindly — understand why the fix didn't work.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 5. Output

Report:
- How many issues were found
- For each: what was wrong, what was changed, why
- Any flagged test issues waiting for user decision
- Pre-verification results

Then present the options block:

---

**What's next?**

> **1.** /tld-run-test — verify fixes and commit
>    Best for: fixes look complete, ready for verification

> **2.** /tld-audit — security review before verifying
>    Best for: fixes touched auth, validation, or RLS code

Type **1** or **2** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT run `/tld-run-test`, do NOT re-verify, do NOT invoke any other skill. Wait for the user to pick an option or type a command.**
