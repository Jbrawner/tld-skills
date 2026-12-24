# Standards

Reusable text blocks that appear verbatim across multiple SKILL.md files. If you change a block here, run `scripts/verify-block-alignment.py` and update every embed it flags. The verification script reads this file as the source of truth.

For the rules around editing these blocks (the "no-drift rule"), see [CONTRIBUTING.md](CONTRIBUTING.md).

**Variant naming:** When a block has more than one valid version (e.g., a setup-time and a verify-time form), the variant name is part of the heading itself — e.g., `### Manual-QA classification (setup-time)` and `### Manual-QA classification (verify-time)`. Skill embeds must use the exact heading they intend to follow. The verifier matches embed → canonical by heading text, so a wrong-variant paste shows up as "no canonical block found matching this heading."

---

## Canonical shared blocks

### Numbered shortcut recognition

**When to use:** Any skill that ends with a "What's next?" options block. A skill that maps numbers to per-block-type behavior should use a different heading (e.g., `### Per-option number handling`) so the verifier doesn't mistake them for this canonical.

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### Milestone completion check

**When to use:** End-of-ticket skills (`/tld-run-test`) that need to decide whether the next option block should include a "run the milestone gate" choice. (`/tld-commit` and `/tld-pr` determine "what's next" with their own inline milestone walk rather than embedding this block, because they write the ticket's status themselves.)

Before presenting options, check if this was the last ticket in its milestone:
1. Read the current ticket and note its milestone (the tracker's current-ticket + milestone lookup — see docs/ADAPTERS.md for Linear, docs/JIRA.md for Jira)
2. Read that milestone's ordered ticket list (Jira: the milestone Story's child tickets by rank; Linear: the `## Order` section of the milestone description)
3. Look up each ticket's status
4. Treat the ticket just committed as work-complete (the skill that committed it moves it to the pre-merge status — see docs/DONE_MEANS_MERGED.md; a commit is not a merge, so it is not marked Done)
5. If every ticket in the milestone is work-complete (Done, Canceled, or the pre-merge status), show the milestone-gate option below. Otherwise leave it out.

### Recommendation hint

**When to use:** Setup-style skills (`/tld-setup`) that need to mark one option as **(Recommended)** in the "What's next?" block.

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

### Manual-QA classification (setup-time)

**When to use:** Setup-time skills (`/tld-setup`) that need to classify a ticket before deciding which flow to run. Uses 3 trigger bullets — no git-state check (a fresh ticket has no diff yet).

**Manual-QA ticket** — classify as this if ANY of:
- Ticket description or notes contain "manual QA", "no code changes", "walk through", "validate end-to-end", "manual verification"
- "Files to Create/Modify" is "None", empty, or missing from the ticket
- All AC items describe user actions (e.g., "Navigate to...", "Click...", "Verify that...", "Run seed then check...")

**Code ticket** — everything else (the default).

### Manual-QA classification (verify-time)

**When to use:** Verify-time skills (`/tld-run-test`) classifying a ticket *after* implementation, where the absence of uncommitted changes is itself a strong signal. Adds a 4th git-diff bullet to the setup-time form.

**Manual-QA ticket** — classify as this if ANY of:
- Ticket description or notes contain "manual QA", "no code changes", "walk through", "validate end-to-end", "manual verification"
- "Files to Create/Modify" is "None", empty, or missing from the ticket
- All AC items describe user actions (e.g., "Navigate to...", "Click...", "Verify that...", "Run seed then check...")
- `git diff` and `git diff --cached` show no uncommitted changes

**Code ticket** — everything else (the default).

### Approval keyword set

**When to use:** This is the source-of-truth definition. Skills that gate on user approval (`/tld-run-test`, `/tld-commit`, `/tld-pr`, `/tld-docs`) reference this section by name in their own prose — they do NOT re-embed the full definition. They cite it inline (e.g., "see STANDARDS.md § Approval keyword set for the full definition") and list the keywords in passing as part of their own gate language.

Every gate skill that waits for explicit user approval (`/tld-run-test`, `/tld-commit`, `/tld-pr`, `/tld-docs`) accepts this canonical set of affirmative responses. Any of these — and only these — advance the gate:

- `approve`
- `commit`
- `lgtm`
- `looks good`
- `ship it`
- `go`
- `proceed`
- `1` (the bare option number for the approve choice in the "What's next?" block)

**Matching rules:**
- Case-insensitive.
- Leading/trailing whitespace ignored.
- Substring does NOT count — the response must match one of these keywords exactly (modulo case and whitespace).
- Synonyms and variants ("approved", "done", "yes", "continue", etc.) are NOT accepted. To add a new keyword, update this canonical block first; do not special-case a single skill.

Silence, questions, partial responses, and off-list words are not approval.

**A pick is the approval.** When the message that invoked the skill was itself a pick of an option that names the gated action (a numbered option or a phrase such as "do the PR", "push and PR"), the gate is already satisfied: print the gate summary so the user can see what is about to happen, then continue without waiting. Waiting again asks for the same go twice. The user's global rules say what a picked option authorizes; the skill's gate exists for the case where nothing was picked yet.

---

## Canonical paste-blocks

### Canonical paste-block: Load project config

**When to use:** Every skill that touches project state opens with this block verbatim. The hard-stop on missing fields is intentional — skills that *display or repair* the campaign file (`/campaign-edit`) handle missing fields differently and embed only the opener (no fingerprint match against this block).

Every skill that touches project state opens with this block verbatim. It lives here so all copies stay byte-identical.

```
Read `.tld/campaign.md` from the current repo root.
If the file does not exist, stop and output:
  "No campaign found in this repo. Run /campaign-init to scaffold one."
  Do not proceed. Do not attempt to resolve project config from any other source.
Parse the four sections: Project, Test Commands, Stack, Commit format.
If any required field in Project (Issue tracker, Project name, Team, Ticket prefix) is missing, stop and output:
  "Campaign file is missing required Project field: {field}. Run /campaign-edit to fix."
The tracker, team, prefix, and project name from this block are the only ones the skill uses for the rest of this run.
```

### Canonical paste-block: Tracker resolution

**When to use:** Every skill that reads or writes ticket or milestone state embeds this block verbatim immediately after Load project config. It routes the skill's tracker operations to the right adapter and hard-stops on unsupported trackers. Skills that only touch the local campaign file (`/campaign-portless`, `/campaign-edit`, `/tld-recenter`, `/skills-release`) do not embed it.

```
This skill's ticket and milestone operations are written using neutral adapter names (`get_issue`, `save_issue`, `list_milestones`, and so on). Resolve every such operation against the tracker named in `.tld/campaign.md` → Project → Issue tracker:

- **Jira** (default) — perform each operation per docs/JIRA.md (milestone = Story, ticket = Sub-task, order = rank, status by category, status changes via workflow transitions). docs/JIRA.md § Tool-name map is the 1:1 lookup.
- **Linear** — call the Linear MCP tools directly; they match the adapter names used in this skill. Contract: docs/ADAPTERS.md.
- **Any other tracker** — stop and output:
    "Issue tracker '{tracker}' is not supported by the TLD skills. Supported: Jira, Linear. See LIMITATIONS.md."
  Do not invent an adapter.
```

### Canonical paste-block: Require current ticket (strict)

**When to use:** Action-mode skills (`/tld-align`, `/tld-build`, `/tld-commit`, `/tld-pr`, `/tld-run-test`, `/tld-skip`, `/tld-write-tests`, `/tld-docs`) that should refuse to auto-discover. Zero In-Progress = STOP and tell the user to run `/tld-setup`, the one skill that picks a ticket.

```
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
```

### Canonical paste-block: Docs or code ticket

**When to use:** Skills that choose between the docs path and the code path (`/tld-setup`, which renders the options for it, and `/tld-docs`, which refuses a code ticket). Embed verbatim, so both draw the line in the same place.

```
**Decide whether this is a docs ticket or a code ticket.** Go by the files, never by the label or the title.

**Docs ticket** — only words change, and every file is one of these:
1. A file people read: `.md`, `.mdx`, `.txt`, a changelog, or the `VERSION` file that goes with it. A file Claude or a program follows (a `SKILL.md`, a `CLAUDE.md`, a prompt, `.tld/campaign.md`) is code, whatever its ending.
2. A file that holds text people see (a locale catalog, a page, a component, an email), where only the visible words change. The code, markup, keys and settings around them stay as they are.
3. A test that checks that exact text.

**Code ticket** — everything else, any ticket that names no files, and any ticket where you are not sure.
```

### Canonical paste-block: Affected tests only

**When to use:** Per-ticket skills that run tests (`/tld-build`, `/tld-align`, `/tld-run-test`, `/tld-commit`). Embed verbatim right after the skill resolves its test command. `/tld-pr` and `/tld-gate` do not embed it: they own the one whole run.

```
**Run only the affected tests.** The whole suite runs once, before the PR (`/tld-gate` or `/tld-pr`), not on every ticket.

1. **Find them.** The test files this ticket adds or changes, plus every test file that imports or names a changed file (`git grep -lF '<name>' -- '*.test.*' '*.spec.*'`; Vitest's `related` and Jest's `--findRelatedTests` follow imports for you).
2. **Narrow the resolved command to those files.** Keep its prefix (`. <file> &&`), its build step and its worker limit, and pass the paths to the test runner.
3. **Run the whole resolved command instead** when the change touches a migration, code many features share (a hook, a helper, a common component), test setup, config or a dependency; when step 1 finds nothing; or when the runner cannot take file paths.

A docs ticket runs the tests `/tld-docs` step 4 finds, and no others. In the output, say which tests ran: "affected tests, {n} files" or "whole suite, because {reason}".
```

### Canonical paste-block: Required workspace labels

**When to use:** Skills that read or create the seven required workspace labels (`/campaign-init`'s bootstrap step). Embed the table verbatim — it is the source of truth for label names, hex colors, and descriptions. The label list is referenced by name elsewhere (recommendation hints) so any rename requires updating every reader at the same time. **On the Jira path the color and description columns do not apply** (Jira labels are bare strings) and there is no create step — labels exist implicitly when first used, so the bootstrap is a no-op. See docs/JIRA.md. The seven label *names* are identical on both trackers.

```
| Name | Color | Description |
|---|---|---|
| `model:sonnet` | `#5E6AD2` | Recommended model for this ticket: Claude Sonnet. Default. |
| `model:opus` | `#7B68EE` | Recommended model for this ticket: Claude Opus. Use for high-risk or pattern-setting work. |
| `model:haiku` | `#9B59B6` | Recommended model for this ticket: Claude Haiku. Use for cheap, mechanical work. |
| `effort:low` | `#26B87A` | Recommended reasoning effort: low. Mechanical edits, grep-replace, short additions. |
| `effort:medium` | `#F2994A` | Recommended reasoning effort: medium. Normal skill authoring, structured writing. |
| `effort:high` | `#EB5757` | Recommended reasoning effort: high. Architectural design, pattern-setting work, contracts. |
| `no-tests` | `#6B7280` | Ticket has no automatable test harness. `/tld-full-auto` skips the RED phase and verifies as a regression gate instead; `/tld-setup` recommends `/tld-build`. `build-only` is accepted as a synonym by every skill that reads this label, but `no-tests` is the one the bootstrap creates. |
```

### Canonical paste-block: Local DB safety check

**When to use:** Every skill that runs test commands or destructive database operations embeds this block verbatim after Load project config (and, where relevant, after Resolve current ticket / Resolve test command).

Every skill that runs test commands or destructive database operations embeds this block verbatim after Load project config (and, where relevant, after Resolve current ticket / Resolve test command). It aborts the skill if the configured database URL is not a loopback address. The block body must be byte-identical across every embedder — if you change the wording here, update every SKILL.md that embeds it.

````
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
````
