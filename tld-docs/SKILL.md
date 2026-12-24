---
name: tld-docs
description: |
  The short path for a change that is only words: docs, a changelog, help text, labels, copy, and
  the tests that check that exact text. Makes the edit, runs only the tests that read the changed
  files, shows the diff and stops for approval, then commits, pushes and moves the ticket to the
  pre-merge status. No frontend, backend or browser run. Use when the user says "tld-docs", "docs
  update", "docs ticket", "just a wording change", "copy change", "fix the help text". Optional
  argument: a ticket key, or the change in plain words when there is no ticket. Refuses a change to
  code that runs and points to /tld-full-auto.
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

### 1. Load the project and the ticket

Read `.tld/campaign.md` from the current repo root.
If the file does not exist, stop and output:
  "No campaign found in this repo. Run /campaign-init to scaffold one."
  Do not proceed. Do not attempt to resolve project config from any other source.
Parse the four sections: Project, Test Commands, Stack, Commit format.
If any required field in Project (Issue tracker, Project name, Team, Ticket prefix) is missing, stop and output:
  "Campaign file is missing required Project field: {field}. Run /campaign-edit to fix."
The tracker, team, prefix, and project name from this block are the only ones the skill uses for the rest of this run.

This skill's ticket and milestone operations are written using neutral adapter names (`get_issue`, `save_issue`, `list_milestones`, and so on). Resolve every such operation against the tracker named in `.tld/campaign.md` → Project → Issue tracker:

- **Jira** (default) — perform each operation per docs/JIRA.md (milestone = Story, ticket = Sub-task, order = rank, status by category, status changes via workflow transitions). docs/JIRA.md § Tool-name map is the 1:1 lookup.
- **Linear** — call the Linear MCP tools directly; they match the adapter names used in this skill. Contract: docs/ADAPTERS.md.
- **Any other tracker** — stop and output:
    "Issue tracker '{tracker}' is not supported by the TLD skills. Supported: Jira, Linear. See LIMITATIONS.md."
  Do not invent an adapter.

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

Then read `git diff` against step 2's list once more. A line that changes code, markup, a key or a setting does not belong here: take it out, or STOP as in step 2.

### 4. Run only the tests that read these files

**Find them.** Search the test files for each changed file's name, and for the old words when visible text changed:

```bash
git grep -lF -e '<file name>' -e '<its folder>' -e '<old words>' -- '*.test.*' '*.spec.*' '*/__tests__/*' '*/tests/*'
```

| Detail | Rule |
|---|---|
| A name many files share (`README.md`, `VERSION`) | Search its path from the repo root instead |
| The folder | Only a folder of docs below the top level (`docs/release-qa`; never `docs` itself, never a code folder like `backend/supabase`). It finds tests that read a whole folder |
| The repo's docs name a check for these paths (a table in `CLAUDE.md` or the PR doc) | Run that check too, when it takes a few minutes or less. Otherwise name it in step 5 |
| The campaign's command is `skip` | Run nothing, and say so |
| A changed file also holds code (a component, a locale catalog) | Run that codebase's lint and type check too |

**No test reads them:** say so and go to step 5. That is a normal result, not a failure.

**Tests found:** first,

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

Then run those files with the campaign's command for the codebase they sit in: keep its prefix (`. <file> &&`) and its worker limit, leave out a build step, and pass the file paths to the test runner. Never run the whole suite here.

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

Show the full `git diff` below it when it is under about 100 lines; otherwise give the command.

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
