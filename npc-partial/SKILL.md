---
name: npc-partial
description: |
  No-preview-check flow for content and doc tickets whose campaign test command is "skip":
  /tld-build, then a hard stop for a manual look at the uncommitted diff, then commit and close out.
  Use when the user says "npc-partial", "build then pause then commit". Skips /tld-run-test by
  design.
---

# NPC Partial

Run the content-ticket loop as a near-one-liner: implement the ticket, pause for a manual diff review on the *uncommitted* changes, then on approval commit and immediately close the ticket out (to the pre-merge status, never Done — a commit is not a merge). Intentionally skips `/tld-run-test` because test commands on content/doc tickets are `skip` — the gate adds no signal. The single hard stop sits at the moment that matters: between build and commit.

## When to use this

- The active ticket is a doc, guide, content, or markup change where the campaign Test Commands are `skip`
- You've already run `/tld-setup` and exactly one In-Progress ticket is loaded
- You want the build → review → commit → next loop without per-step prompting, but with a single QA pause on the uncommitted diff before anything lands

Trigger phrases: `npc-partial`, `npc partial`, `npc partial flow`, "partial flow", "build pause commit next", "build then qa then commit".

## Inputs

What the user provides:
- Nothing — the active In-Progress ticket is the implicit input

What you read on your own:
- The In-Progress ticket from the issue tracker (the same resolution `/tld-build` uses)
- `.tld/campaign.md` for the commit format (Pattern + Co-author trailer)

## Process

### 1. Verify the active ticket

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

### 1a. Runnable-suite guard (refuse real-suite campaigns)

NPC exists for campaigns with no test signal — it must not land untested commits where a real suite is available. Before invoking `/tld-build`, resolve the test command exactly as `tld-build/SKILL.md` step 1b does: collect the affected scope (the ticket's "Files to Create/Modify" plus uncommitted paths), classify it against the campaign Stack paths to pick the Backend / Frontend / Landing / Full command, and fall back to the Full command when the chosen one is empty.

If the resolved command is **runnable** — not blank, not the literal `skip` (case-insensitive), and not an `echo`-style SKIP placeholder (a command that merely prints "SKIP…" instead of running anything) — STOP and output:

"This campaign has a runnable test command ({command}). NPC skips testing — use /tld-run-test, or a no-tests-labeled ticket via /tld-full-auto instead."

There is no override keyword. Campaigns whose commands are blank, the literal `skip`, or echo-SKIP placeholders behave exactly as before — the guard passes silently and the flow continues.

### 2. Invoke /tld-build

Run the `/tld-build` skill end-to-end. It writes the implementation; it does not commit. If `/tld-build` reports a failure (build error, scope creep flag, retry-cap hit), stop and surface the failure — do not proceed to step 3.

When `/tld-build` finishes cleanly, the working tree has the new changes uncommitted and ready for review.

### 3. HARD STOP for manual QA on the uncommitted diff

Pause and tell the user:

> Build complete. The diff is uncommitted — review it now (`git diff`, browser preview, your eyes) before I commit and close the ticket out.
>
> Type `approve`, `commit`, `lgtm`, `looks good`, `ship it`, `go`, `proceed`, or `1` to commit and close the ticket out. Anything else stops here so you can amend the working tree manually.

Wait for an approval keyword (see `STANDARDS.md § Approval keyword set` for the canonical list — `approve`, `commit`, `lgtm`, `looks good`, `ship it`, `go`, `proceed`, or the bare `1`). Silence is not approval. Questions are not approval. If the user asks for changes, abort the npc flow — they edit the working tree manually, then run `/tld-commit` themselves.

### 4. Stage and commit

After approval, stage only the files modified by `/tld-build` (do NOT use `git add -A` or `git add .`). Build the commit subject from the campaign's Commit format `Pattern` field with the active ticket ID and title substituted. Use `feat({prefix}-{N}): {ticket title} — NPC` if the campaign Pattern is the default `feat({prefix}-XXX): title`, otherwise follow the campaign Pattern as-written and append ` — NPC` to the title. The `— NPC` suffix marks the commit as an NPC-flow landing (no test verification was run); do NOT use `— TLD verified` since the verify phase was deliberately skipped. Append the campaign's `Co-author` trailer if one is configured. Never use `--amend`.

Show the user the commit short SHA and subject before continuing.

### 5. Close the ticket out

Immediately after the commit, do `/tld-commit` step 7 for this ticket: move it to the project's pre-merge status (not Done — a commit is not a merge; see [docs/DONE_MEANS_MERGED.md](../docs/DONE_MEANS_MERGED.md)) and resolve what's next from the milestone's ticket order, either the next ticket or the milestone gate.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

## Output

```
## NPC Partial — Done

**Ticket:** {prefix}-{N} — {title}
**Commit:** {short-sha} — {subject}
**Next:** /tld-setup {next-id}   (or /tld-gate {milestoneId} if the milestone just completed)

Run `/clear` then paste the command above to start the next ticket.
```

**Never emit the literal text `{milestoneId}` or `{next-id}` to the user** — substitute the actual values BEFORE rendering. If the milestone id could not be captured, fall back to a no-arg `/tld-gate` and warn the user explicitly.

---

**What's next?**

> **1.** Start next ticket with clean context (Recommended)
>    Best for: standard flow — `/clear`, then run the `/tld-setup {next-id}` command shown above (or `/tld-gate {milestoneId}` if the milestone just completed)

> **2.** /tld-pr — open a PR for the work so far
>    Best for: a standalone ticket, or the last ticket of its Story

Type **1** or **2** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT invoke /tld-setup or any other skill. Wait for the user to pick an option or type a command.**
