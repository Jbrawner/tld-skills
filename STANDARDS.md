# Standards

Reusable text blocks that appear verbatim across multiple SKILL.md files. If you change a block here, run `scripts/verify-block-alignment.py` and update every embed it flags. The verification script reads this file as the source of truth.

**Steps that several skills run the same way live in one place instead:** [docs/SHARED_STEPS.md](docs/SHARED_STEPS.md) holds loading the project config, finding the current ticket, picking the test command, the affected-tests rule, the local DB safety check and the list of files a ticket changed. A skill reads that file once per conversation, so there is one copy to edit and nothing to keep in step. Add a step there, not here, when a skill would only need to read it once.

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

**When to use:** Verify-time skills (`/tld-run-test`) classifying a ticket *after* implementation, where a ticket with no changed files is itself a strong signal. Adds a 4th bullet on the changed files to the setup-time form.

**Manual-QA ticket** — classify as this if ANY of:
- Ticket description or notes contain "manual QA", "no code changes", "walk through", "validate end-to-end", "manual verification"
- "Files to Create/Modify" is "None", empty, or missing from the ticket
- All AC items describe user actions (e.g., "Navigate to...", "Click...", "Verify that...", "Run seed then check...")
- The ticket has no changed files, new files included (docs/SHARED_STEPS.md part 6)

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

### Canonical paste-block: Shared steps pointer

**When to use:** The first step of every skill that uses [docs/SHARED_STEPS.md](docs/SHARED_STEPS.md). Follow it with a table naming the parts this skill needs and what differs here. The read is skipped only when the full text is in the conversation, because a compaction can remove it.

```
Read `~/.claude/skills/docs/SHARED_STEPS.md` now, then do the parts in the table below, in order. Skip the read only when the file's full text is already in this conversation from an earlier phase; a summary that mentions it does not count. If it cannot be read, stop and say so: these parts keep the skill on the right ticket and the right database.
```

### Canonical paste-block: Database guard

**When to use:** Every skill that runs tests or database commands and gets the Local DB safety check from [docs/SHARED_STEPS.md](docs/SHARED_STEPS.md). Embed it right after the parts table, so the hard stop is in the skill itself even when the file was not read.

```
**Database guard.** Run no test and no database command until the Local DB safety check (part 5) has passed for this run of the skill. A database that is not on `127.0.0.1` or `localhost`, or that `Stack.Database` in `.tld/campaign.md` does not name, is a HARD ABORT: run nothing and stop.
```

### Canonical paste-block: Tracker resolution

**When to use:** [docs/SHARED_STEPS.md](docs/SHARED_STEPS.md) part 2 holds this block for the skills that read that file. A skill that needs only the tracker (`/tld-audit`, `/tld-ticket` and the recurring audits) embeds it verbatim instead. It routes the skill's tracker operations to the right adapter and hard-stops on unsupported trackers. Skills that only touch the local campaign file (`/campaign-portless`, `/campaign-edit`, `/tld-recenter`, `/skills-release`) do not embed it.

```
This skill's ticket and milestone operations are written using neutral adapter names (`get_issue`, `save_issue`, `list_milestones`, and so on). Resolve every such operation against the tracker named in `.tld/campaign.md` → Project → Issue tracker:

- **Jira** (default) — perform each operation per docs/JIRA.md (milestone = Story, ticket = Sub-task, order = rank, status by category, status changes via workflow transitions). docs/JIRA.md § Tool-name map is the 1:1 lookup.
- **Linear** — call the Linear MCP tools directly; they match the adapter names used in this skill. Contract: docs/ADAPTERS.md.
- **Any other tracker** — stop and output:
    "Issue tracker '{tracker}' is not supported by the TLD skills. Supported: Jira, Linear. See LIMITATIONS.md."
  Do not invent an adapter.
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
