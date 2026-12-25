---
name: tld-docs
description: |
  Docs and wording changes only: docs, a changelog, help text, labels, copy, and the tests that check
  that exact text. Makes the edit, runs only the tests that read the changed files, shows the diff and
  stops for approval, then commits and pushes. No frontend, backend or browser run. Use when the user
  says "tld-docs", "docs update", "docs ticket", "just a wording change", "copy change", "fix the help
  text". Optional argument: a ticket key, or the change in plain words. Refuses a change to code.
---

# TLD Docs

You are changing words, not behavior. Make the edit, run the few tests that read those files, show the diff, and stop for approval. The one hard stop sits where it matters: on the uncommitted diff.

## Inputs

| The user gives | What it means |
|---|---|
| Nothing | The current In-Progress ticket |
| A ticket key | That ticket. If this session has not set it up yet, invoke `/tld-setup {key}` first, then carry on here |
| The change in plain words | No ticket. Skip every step that reads or writes the tracker |

## Process

### 1. Shared steps

Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.

| Part | Here |
|---|---|
| 1. Load project config | As written |
| 2. Tracker resolution | As written. Without a ticket, skip it |
| 3. Current ticket | As written. Without a ticket, skip it |
| 5. Local DB safety check | As written, in step 4, and only when a test reads the changed files |

**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.

### 2. Check that only words change

**Decide whether this is a docs ticket or a code ticket.** Go by the files, never by the label or the title.

**Docs ticket** — only words change, and every file is one of these:
1. A file people read: `.md`, `.mdx`, `.txt`, a changelog, or the `VERSION` file that goes with it. A file Claude or a program follows (a `SKILL.md`, a `CLAUDE.md`, a prompt, `.tld/campaign.md`) is code, whatever its ending.
2. A file that holds text people see (a locale catalog, a page, a component, an email), where only the visible words change. The code, markup, keys and settings around them stay as they are.
3. A test that checks that exact text.

**Code ticket** — everything else, any ticket that names no files, and any ticket where you are not sure.

**A code ticket → STOP before editing anything:**

  "{TICKET-ID} changes code that runs: {file} ({what changes in it}). /tld-docs is for words only. Run /tld-full-auto {TICKET-ID}."

There is no override. Without a ticket, make the same check on the files the change needs, and offer `/tld-ticket` in place of `/tld-full-auto`.

### 3. Make the edit

- Read each file first, then change only what the ticket asks for, in the voice the file already has.
- Check every fact you write against the code: a path, command, setting or number in the new text must exist as written. When the ticket and the code disagree, STOP and ask which is right.
- When text people see changes, search the repo for the old words. Every copy of the same sentence changes together, along with the tests that check it.
- **Changelog:** when a changed file sits in a codebase that has a changelog (`Changelog path` in `.tld/campaign.md`), add the entry. Docs outside every codebase need one only when the repo's PR doc asks for it.

Then read `git diff`, and each new file you added (`git diff` leaves those out), against step 2's list once more. A line that changes code, markup, a key or a setting does not belong here: take it out, or STOP as in step 2.

### 4. Run only the tests that read these files

**Find them.** Search the test files for each changed file's name, and for the old words when visible text changed:

```bash
git grep --untracked -lF -e '<file name>' -e '<its folder>' -e '<old words>' -- '*.test.*' '*.spec.*' '*/__tests__/*' '*/tests/*'
```

| Detail | Rule |
|---|---|
| A name many files share (`README.md`, `VERSION`) | Search its path from the repo root instead |
| The folder | Only a folder of docs below the top level (`docs/release-qa`; never `docs` itself, never a code folder like `backend/supabase`). It finds tests that read a whole folder |
| The repo's docs name a check for these paths (a table in `CLAUDE.md` or the PR doc) | Run that check too, when it takes a few minutes or less. Otherwise name it in step 5 |
| The campaign's command is `skip` | Run nothing, and say so |
| A changed file also holds code (a component, a locale catalog) | Run that codebase's lint and type check too |

**No test reads them:** say so and go to step 5. That is a normal result, not a failure.

**Tests found:** first pass the Local DB safety check (shared steps, part 5). Then run those files with the campaign's command for the codebase they sit in: keep its prefix (`. <file> &&`) and its worker limit, leave out a build step, and pass the file paths to the test runner. Never run the whole suite here.

**A red test:** a test that checks the exact words you changed is updated to the new words. Any other failure is real: fix the text if the text is wrong, otherwise STOP and show the output.

This search does not see a test that reads everything under a top-level folder. CI still runs those.

### 5. HARD STOP: show the diff

```
## Ready to commit: {TICKET-ID or the change} — {title}

| File | Before | After |
|---|---|---|
| {path} | {old words, shortened} | {new words, shortened} |

**Tests:** {n} files that read these docs, all passing / no test reads these files
**Not run:** the frontend and backend suites: no code changed{; and {check}, which the repo runs for these paths}
**Commit message:** {subject}
```

Show the full `git diff` and the text of each new file below it when they are under about 100 lines together; otherwise give the command and the new files' paths.

> **1.** Commit, push and close the ticket out (Recommended)
>    Best for: the words read right

> **2.** Tell me what to change
>    Best for: anything that reads wrong

Type **1** or **2** to proceed.

Wait for `1` or an approval keyword (see STANDARDS.md § Approval keyword set). Silence is not approval. Questions are not approval. After a change, run step 4 again and show this block again.

**Invoked by `/tld-full-auto`:** this gate is its checkpoint. Show the block, leave the diff uncommitted, and hand back.

### 6. Commit and close out

1. **On the default branch,** cut a branch first, named the way the repo names its branches.
2. **Commit and push** the way `/tld-commit` step 6 does, with ` — docs` in place of ` — TLD verified`: only this change's files, never `--amend`, and no push when a PR is already open for the branch. Without a ticket, write the subject in the style `git log` shows.
3. **Pictures** (ticket only): `/tld-commit` step 6a, which does nothing unless a visible page changed.
4. **Close the ticket out** (ticket only): `/tld-commit` step 7. It moves the ticket to the pre-merge status, never Done, and works out what is next.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

## Output

```
## Docs change committed: {TICKET-ID or the change}

- Commit: {short-sha} {subject}, pushed to {branch}
- Ticket: {pre-merge status} (not Done: nothing has merged)
- Tests: {the line from step 5}
```

**What's next?**

> **1.** /tld-pr — open the PR
>    Best for: a ticket on its own, or the last ticket of its Story. Only the docs tests run again, not the suite

> **2.** Start the next ticket with clean context
>    Best for: mid-Story — `/clear`, then run `/tld-setup {next-id}`

Type **1** or **2** to proceed. Substitute the actual `{next-id}`; with no next ticket, leave option 2 out. Without a ticket, option 1 reads "Open the PR", and you open it yourself on that pick.

**HARD STOP: After outputting the above, you are DONE. Do NOT open a PR, start another ticket or invoke any other skill. Wait for the user to pick an option or type a command.**
