---
name: week-plan
description: |
  A weekly plan file under docs/plans/ as the source of truth for what gets built and in what order;
  the tracker holds status. `/week-plan status` prints the current plan with live status;
  `/week-plan next` drafts next week's file from unfinished work plus the dev queue and stops for a
  ruling. Use when the user says "week plan", "what's next this week", "plan next week", "what did
  we not finish".
---

# Week plan

This skill is project-agnostic. It knows nothing about the product except what the contract
in `docs/plans/README.md` tells it. The plan file holds the order and the reasons, which are
decisions. It never holds status, which is a fact the tracker already knows: a status written
into a file is stale the moment a ticket moves, and two copies of a fact drift.

## Inputs

- `status` (default when no argument is given), or `next`.
- Optional after `status`: a plan file path. Defaults to the newest `<date>-week.md` under
  `docs/plans/`, at any depth, symlinked folders included.

## Process

### 1. Load the contract

Read `docs/plans/README.md` from the current repo root. If it does not exist, stop and output:

  "No week-plan contract found. Create `docs/plans/` with `README.md` and `TEMPLATE.md`
  (see the tld-skills README for the shape)."

Parse the **Project config** table. Every key is required: `Tracker`, `Project key`,
`Ticket link`, `Plan folder`, `Dev queue`, `Needs a ruling`, `Build workflow`, `Cut ticket`,
`Cadence`. If one is missing, stop and name it.

One key is optional: `Week release`, the name of the Jira release (fix version) that holds a
week's work, with `<monday>` standing for the date in the plan file's name, for example
`Week of <monday>`. With it, the plan file holds the order and the reasons and the release holds
which tickets are in the week, and the status script checks the two against each other. Without
it, the skill behaves exactly as it did before releases existed.

`Tracker` must be Jira for now: the status script uses `acli` and Jira's three status
categories (To Do, In Progress, Done). On any other tracker stop and output:

  "The week-plan skill supports Jira only today. See LIMITATIONS.md."

### 2. `status`

1. Run `~/.claude/skills/week-plan/plan-status.sh` from the repo root, passing the plan file
   if one was given. It finds the newest week file, takes every linked ticket in the order the
   plan gives, asks the tracker once, and prints one table per section with the live status,
   the counts by category, and "Next up": the first ticket in the first work table that is
   still in the To Do category. With a `Week release` key it also asks which tickets carry
   this week's release: every table gains a `Release` column (`yes` or `no`), and a release
   check follows "Next up" with how many plan tickets carry the release and every ticket in the
   release that the plan does not link. If the release does not exist yet, the script prints
   one line naming it and where to create it, and everything else as usual.
2. Show the output as it is: the tables, the counts, the "Next up" line, and the release check
   when there is one.
3. If "Next up" names a ticket, say it and stop. Do not start it: starting a ticket is a
   separate ask, and it runs through the `Build workflow` the contract names.

### 3. `next`

Drafts, shows, and waits. Runs on the planning day the `Cadence` key names, or when asked.

1. **Carry-over.** Run the status script on the current plan. Every ticket whose category is
   not Done goes into the draft, in the same section and the same order. A ticket in the In
   Progress category stays at the top of its section so it finishes first. Nothing is dropped:
   removing a row is the user's call, and the draft says which rows they would be dropping.
2. **Feature focus.** If the current plan's first work table is fully Done, ask for the
   week's one feature focus. If rows remain, the focus carries over and the question is not
   asked.
3. **Stability picks.** With a `Week release` key, start from every ticket already in next
   week's release (`fixVersion = "<release>"`) that is not in the draft yet: someone put it in
   the week on purpose. Then query the `Dev queue` status ordered by priority:

   ```bash
   acli jira workitem search --jql 'project = <Project key> AND status = "<Dev queue>" ORDER BY priority DESC, key ASC' --fields key,summary,priority,labels --paginate --json
   ```

   Keep every ticket that meets the bar in the contract (the `What goes in a plan` table's
   stability rule) and is not already in the draft. Group by theme, in the theme order the
   current plan uses. No cap: the bar is the only filter.
4. **The cut.** The cut day from `Cadence`, the step table from `TEMPLATE.md`, and a
   placeholder key until the user approves filing the cut ticket. The ticket's type,
   priority, label and summary shape are the `Cut ticket` key. It is linked as blocked by
   the last feature ticket.
5. **Waiting on a ruling.** Every ticket in the `Needs a ruling` status that the draft's
   feature work depends on.
6. **Write the draft** as `<Plan folder>/<next planning day>-week.md` from `TEMPLATE.md`.
   Whether that file is tracked is the repo's call and the contract says which: an untracked
   plan folder (in `.gitignore`) means saving the file is the whole step; a tracked one means
   the draft goes on a branch cut from the default branch. Every ticket in the work tables is
   a link in the `Ticket link` format. No status column and no
   progress notes: the file holds order and reasons only.
7. **Show it and stop.** Print the day-by-day table and the feature table, then numbered
   options: approve as is, reorder, change the focus, file the cut ticket. The cut ticket,
   and on a tracked folder the commit and the push, each need the user's explicit word.
   Never open a pull request unless asked.
8. **Set the release** (only with a `Week release` key, and only after the user approves the
   draft). Every ticket in the approved work tables, and the cut ticket once filed, that does
   not carry next week's release yet gets it, through the Jira MCP `editJiraIssue` with
   `fields: [{"id": "fixVersions", "value": [{"name": "<release>"}]}]`, one ticket per call (acli has no flag for fix
   versions). On a carried-over ticket this replaces last week's release, so each ticket sits
   in the one week it will be built in. Rows in the rules and waiting-on-a-ruling tables never
   get it. The release must already exist. Creating it is the user's step,
   so if it is missing, name the menu path (Jira, Releases, Create version, with the Monday as
   start date and the cut day as release date) and wait for the user. Then run the status
   script on the new plan to show the release check.

## What this skill does NOT do

- It never writes status into a plan file. Status lives in the tracker and is read live.
- It never starts a ticket. Ticketed work runs through the `Build workflow` the contract names.
- It never commits, pushes, opens a PR, or files the cut ticket on its own.
- It never drops an unfinished ticket from the carry-over.
- It never creates a Jira release and never marks one released. Creating next week's release
  and releasing the finished one on the cut day are the user's steps in Jira.
- It does not support Linear yet. The status script is `acli` and Jira status categories.
