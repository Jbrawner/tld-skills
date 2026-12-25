---
name: tld-write-tests
description: |
  Red phase: write the tests for the current TLD ticket before any implementation, so they all fail.
  Use when the user says "tld-write-tests", "write the tests". Runs after /tld-setup and before
  /tld-build.
---

# TLD Write Tests

You are writing tests for the active ticket. This is the RED phase of test-led development: every test you write should fail right now because the implementation doesn't exist yet. You are defining the specification through tests.

## Process

### 1. Shared steps

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written |
| 2. Tracker resolution | As written |
| 3. Current ticket | As written |
| 4. Test command | As written. Uncommitted paths are usually empty in the RED phase, and that is fine. Run only the test files you write or change, not the affected-tests search |
| 5. Local DB safety check | As written, before the first test run |

**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.

### 2. Study the patterns

Read the pattern reference files identified during setup. Match the existing test style:
- Same test framework (Vitest, Jest, etc.)
- Same file naming conventions
- Same assertion patterns
- Same fixture/setup patterns

### 3. Write test files

For each acceptance criterion, write test cases that verify it. Follow these principles:

- **One AC item = at least one test case.** Every acceptance criterion must have a corresponding test. If an AC item has multiple conditions, write multiple test cases.
- **Test the behavior, not the implementation.** Tests should describe what the system does, not how it does it internally.
- **Include edge cases.** For each happy path, consider: what happens with invalid input? Missing auth? Duplicate data? Boundary values?
- **Name tests descriptively.** Someone reading just the test names should understand the full specification. Use the pattern: `it('should [expected behavior] when [condition]')`.
- **Keep tests independent.** Each test should set up its own state and not depend on other tests running first.

### 4. Run tests to confirm RED

Run the resolved test command (shared steps, part 4), narrowed to the test files you just wrote or changed. Every new test should fail. This confirms:
- Tests are actually being picked up by the runner
- Tests are testing something real (not accidentally passing)
- The test assertions are correctly written (failing for the right reason)

**If any new test passes:** That's a problem. Either the feature already exists (check if work was already done) or the test isn't actually testing what it should. Flag this to the user.

> ⚠️ One or more new tests passed unexpectedly. The implementation may already exist, or the test isn't actually exercising the new behavior.
>
> **What's next?**
>
> > **1.** Investigate the passing tests — they may be testing existing code or be tautologies
> >
> > **2.** /tld-build — proceed anyway (only if you're sure the test is correct)
> >
> > **3.** Describe how the test should change — I'll adjust it first
>
> **HARD STOP: Do NOT invoke /tld-build automatically. Wait for the user to pick an option or type a command.**

**If tests fail to compile/run at all:** That's different from failing assertions. Fix syntax errors, missing imports, etc. The tests should run and produce failing assertions, not crash.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 5. Output

Report:
- How many test files were created/modified
- How many test cases written
- How many AC items covered (and if any are missing, why)
- Test run output showing all tests fail (RED state confirmed)

Then present the options block:

---

**What's next?**

> **1.** /tld-build — implement code to make tests pass (green phase)
>    Best for: tests match the spec, ready to build

> **2.** /tld-ticket — file something you noticed first
>    Best for: something unrelated that is not this ticket's work

Type **1** or **2** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT write implementation code, do NOT start the green phase, do NOT invoke `/tld-build`. Wait for the user to pick an option or type a command. Your only job was writing failing tests.**
