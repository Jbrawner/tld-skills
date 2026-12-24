# Jira Adapter — Issue Tracker Mapping

This document is the Jira counterpart to [ADAPTERS.md](ADAPTERS.md). The TLD skills are written against neutral operations ("fetch the ticket assigned to me that is in progress", "get the next-ranked unfinished ticket under this milestone"). This file says how each neutral operation resolves to Jira, what Jira concept each Linear concept maps to, and where Jira genuinely cannot mirror Linear.

A skill takes the Jira path when `.tld/campaign.md` → Project → `Issue tracker` is `Jira`. On Linear it follows [ADAPTERS.md](ADAPTERS.md) instead.

**Access:** Jira Cloud via the "Atlassian MCP" connector (`https://mcp.atlassian.com/v2/mcp`). The older "Atlassian Rovo" connector used other tool names and Atlassian removes its address on 2027-03-01. The connector must be authenticated in the session before any Jira skill runs (`mcp__…__authenticate` → user authorizes → tools appear). Every Jira tool takes a **`cloudId`**. Resolve it once per session: `getAccessibleAtlassianResources` returns the site `id` (the cloudId) and `url`. For example, a workspace `your-workspace.atlassian.net` resolves to some cloudId like `<your-cloudId>` — but always resolve it live rather than hard-coding, since every workspace differs.

---

## Concept mapping (Linear → Jira)

| Linear concept | Jira (Cloud) mapping | Notes |
|---|---|---|
| Project (`Project name`) | Jira **project**, display name | `Project name` is a human label and may differ from the key (e.g. `Acme`). The **Jira project key comes from `Ticket prefix`**, not this field. |
| Team | The Jira **project** | Jira's company-managed model has no separate sub-project team object; reuse the project. |
| Milestone | **Story** | A milestone is a Story (issue type, hierarchy level 0) that groups one phase of work. |
| Ticket | **Sub-task** under the Story | Each unit of work is a Sub-task (hierarchy level -1) whose `parent` is the milestone Story. |
| Order of tickets | **Jira native rank** of the sub-tasks | `ORDER BY Rank ASC`. No hand-kept `## Order` list. |
| Ticket prefix | **Jira project key** (e.g. `WEB`, `API`, `APP`) | The key used for `acli --project`, JQL `project = <KEY>`, board URLs, and branch names. Issue keys are `PREFIX-NNN`, same shape as Linear, so the `({prefix}-\d+)` parser is unchanged. |
| Status: Todo / In Progress / Done / Canceled | Jira **status category** (`To Do` / `In Progress` / `Done`) | "Canceled" is a Done-category status matched by name (see [statuses](#statuses)). |
| `model:*` / `effort:*` / `side-quest` labels | Plain Jira **labels** | Free text, no color, no description (see [labels](#labels)). |
| "Me" (current user) | `atlassianUserInfo` → `accountId`, or JQL `currentUser()` | Needed for the multi-person concurrency fix. |

**Why Story + Sub-task and not Epic.** This workspace uses the standard Jira hierarchy: Epic (level 1) → Story/Task/Bug (level 0) → Sub-task (level -1). A Story cannot parent a Task or Bug — those are siblings. The chosen model is **milestone = Story, ticket = Sub-task**, because a Story *can* parent Sub-tasks, which gives the "container with ordered tickets inside it" shape. (An Epic-as-milestone model is also viable but was not chosen.)

---

## Milestone and ordering: how "next ticket" works on Jira

On Linear the order is a `## Order` text list inside the milestone description, walked top to bottom. **On Jira there is no text list** — order is the sub-tasks' native rank.

Resolve "the next ticket" on Jira:

1. Identify the active milestone Story.
2. List that Story's Sub-tasks, ordered by rank ascending:
   `parent = "<storyKey>" AND issuetype = Sub-task ORDER BY Rank ASC`
3. Pick the first sub-task that is **not** work-complete (not Done, not Canceled, and not in the project's pre-merge status — see [DONE_MEANS_MERGED.md](DONE_MEANS_MERGED.md) § Two questions, two tests), **not** already In Progress by someone other than the current user (see [concurrency](#concurrency-multiple-assignees)), **and** whose blockers are all resolved (every `is blocked by` link points at a work-complete issue). A still-blocked sub-task is **skipped**: take the next ready sub-task by rank. If every remaining unfinished sub-task in the Story is blocked, this Story has no ready ticket: surface the outstanding blockers (the blocker likely lives in another milestone Story) and let the caller's Story walk continue to the next Story by rank, rather than returning a blocked ticket.

"Are all tickets in this milestone resolved?" (milestone completion check) = every Sub-task of the Story is in the Done status category.

**Authoring (`/campaign-plan`, `/milestone-create`):** create the milestone Story, then create the child Sub-tasks in the intended order (pass `parent` = the Story key; newly created sub-tasks rank at the bottom by default, so create them in sequence). There is no Order text to write. Humans reorder by dragging in the backlog; the drag-rank is authoritative.

**`/milestone-sync` is essentially retired on the Jira path.** Its entire job on Linear was authoring or repairing the `## Order` text. With no text list to repair, the Jira branch is a no-op aside from an optional check that the Story has child sub-tasks and they are ranked.

### Confirmed against the live instance

- **Rank ordering works.** `searchJiraIssuesUsingJql` with `ORDER BY Rank ASC` returns issues in board order. (No fallback to issue-key order is needed.)
- **Parent / grouping.** Sub-tasks carry a `parent` field (`fields.parent.key`), returned only with `view: "full"` (see [reading tickets](#reading-tickets-ask-for-the-full-view)). Query a Story's tickets with `parent = "<storyKey>"`. Verify a returned ticket's `issuetype.name == "Sub-task"` when you need to exclude other child types.
- **Sub-task ranking caveat.** Sub-tasks participate in rank, but a project that has never reordered sub-tasks may return them in creation order — which is the intended order anyway. If a team needs to resequence, they drag in the backlog/board.

### JQL gotchas

- **Reserved words must be quoted.** Some project keys are JQL reserved words — e.g. `AS`. Always quote the project key: `project = "AS"`, not `project = AS`.
- **Large results.** Always pass `searchJiraIssuesUsingJql` a tight `fields` list (e.g. `["summary","status","issuetype","parent","assignee","labels","issuelinks"]`) with `view: "full"`, and a small `maxResults` to avoid oversized responses.

---

## Statuses

Linear exposes a five-value `statusType` (`backlog` / `unstarted` / `started` / `completed` / `cancelled`). Jira exposes a three-value **status category** on every status: `fields.status.statusCategory.key` is one of `new` (To Do) / `indeterminate` (In Progress) / `done` (Done), and `.name` is the human label. The key comes back from a ticket read or search only with `view: "full"`; the default view returns the name alone (see [reading tickets](#reading-tickets-ask-for-the-full-view)). Map on category:

| Neutral status the skills need | Jira resolution |
|---|---|
| "not started" (Todo/Backlog) | `statusCategory.key == "new"` |
| "in progress" / "started" | `statusCategory.key == "indeterminate"` |
| "done" | `statusCategory.key == "done"` and the status name is **not** the cancel status |
| "canceled" | `statusCategory.key == "done"` and the status name matches the cancel status |

Because Jira folds five Linear classes into three categories, "Done" and "Canceled" share the `done` category and are told apart by **status name**. This workspace's projects expose `Backlog` (→ `new` category) among others; confirm the exact cancel and skip status names per project from `listJiraIssueTransitions` / the project workflow. _Cancel status name:_ confirm per project (no dedicated "Canceled" seen yet — may be "Done" only). _Skip status name:_ falls back to a `new`-category status such as `Backlog`.

**Transitions are not direct field writes.** Jira changes status via a workflow transition, not by setting a status field. To move a ticket: call `listJiraIssueTransitions` (through `executeRead`) to find the transition whose target status (`to.statusCategory.key`) is in the desired category, then `transitionJiraIssue` with that id: `transition: {"id": "<id>"}`.

### Pre-merge status

The framework has a fourth neutral status between "in progress" and "done": the **pre-merge status**, meaning *work complete, awaiting merge*. It exists because `Done` is reserved for code that is confirmed on the default branch, and almost every TLD skill stops before the merge. The full rule, and the incident it was written from, are in [DONE_MEANS_MERGED.md](DONE_MEANS_MERGED.md).

On Jira it resolves as: `listJiraIssueTransitions` on the ticket → the first transition whose target status is in the **`indeterminate`** category and whose name matches, case-insensitively, `In PR`, `In Review`, `In Merge`, `Code Review`, `Review`, `Ready to Merge`, `Awaiting Merge`, or `Pending Merge`.

Two guard rails:

- **Category beats name.** A project that named a `done`-category status "In Review" does not satisfy this lookup. Check `statusCategory.key` before the name, always.
- **No match means no transition.** If the project's workflow exposes no such status, leave the ticket In Progress and say so. Never fall back to the Done transition — that is the exact substitution the rule exists to prevent.

A ticket in the pre-merge status is **work-complete but not done**. Order walks and "what's next" lookups must skip it (it has nothing left to build); rollups and release claims must not count it (its code is not on the default branch).

---

## Hierarchy rollup (closing out parents on gate PASS)

Jira is hierarchical: **Epic (level 1) → Story (level 0, = milestone) → Sub-task (level -1, = ticket)**. The TLD pipeline transitions **Sub-tasks** (tickets) as work proceeds, but nothing transitions the parent Story or the Epic above it — left alone they sit `In Progress` forever even after every child is `done`. `/tld-gate` runs at the milestone (Story) boundary, so it is where parent completion rolls **up** the hierarchy. **Rollup happens only on a PASS verdict** (every Sub-task resolved, tests green, no consistency issues, no drift); a FAIL transitions nothing.

Close out from the gated Story upward:

1. **Close the milestone Story.** Once every Sub-task of the Story is in the `done` category, transition the **Story** itself to a `done`-category status (the real Done status, not the cancel status). Sub-tasks sitting in the **pre-merge status** do not satisfy this: they are work-complete but unmerged, so the rollup is deferred until they close out (see [DONE_MEANS_MERGED.md](DONE_MEANS_MERGED.md) § Rollup under this rule). `listJiraIssueTransitions` on the Story key → pick the transition whose target status category is `done` → `transitionJiraIssue`. If the Story is already `done`, skip.
2. **Close the parent Epic when its last Story finishes.** Read the gated Story's parent via `getJiraIssue` with `view: "full"`, `fields.parent` (only when the parent is an Epic — `fields.parent.fields.issuetype.name == "Epic"`). List that Epic's child Stories with `searchJiraIssuesUsingJql`: `parent = "<epicKey>" AND issuetype = Story` (tight `fields` list, e.g. `["status","issuetype"]`, with `view: "full"`). If **every** child Story is now in the `done` category, transition the **Epic** to `done` the same way. If any child Story is still unresolved, leave the Epic as-is.

Guard rails:

- **Only ascend; never touch siblings' open work.** Transition only the gated Story and, conditionally, its Epic. Never transition a sibling Story, the Sub-tasks under another Story, or any issue that still has unresolved children.
- **No parent → stop cleanly.** If the Story has no parent Epic (`fields.parent` absent, or the milestone is a bare Story), do the Story close and skip the Epic step. Projects with no Story/Epic parentage yet (e.g. a flat-`Task` layout imported from another tracker, per the data note below) have nothing above to roll into — the rollup is then a no-op above the level that exists.
- **Cancel ≠ done as a target.** A Sub-task or Story sitting in a cancel-named `done`-category status still counts as resolved when deciding "are all children finished," but a parent you transition should land in the real Done status, never the cancel status.
- **Idempotent.** Re-running the gate after a successful rollup finds the parents already `done` and transitions nothing.

---

## Labels

The nine required TLD labels (`model:sonnet`, `model:opus`, `model:haiku`, `effort:low`, `effort:medium`, `effort:high`, `side-quest`, `no-tests`, `auto-land`) map to plain Jira labels — the same strings. Jira labels differ from Linear labels:

- **No color, no description.** The color/description columns from the canonical labels table do not apply on the Jira path; only the eight names matter.
- **No create step.** Any string becomes a valid label the moment it is first applied. There is no label registry to bootstrap, so `/campaign-init`'s "create the nine labels" step is a **no-op** on Jira.
- **Weaker safety net.** A mistyped label (`modle:opus`) does not error the way a missing Linear label does. `/campaign-test`'s label audit can only report which of the eight are currently in use, not which are "defined."
- **Routing labels matter more than the rest.** `no-tests` (and its accepted synonym `build-only`) is not cosmetic: `/tld-full-auto` reads it to skip the RED phase, and `/tld-goal-handoff` reads it to tag a ticket's flow. A typo here does not fail loudly — the ticket just silently takes the normal test-verified path and stops when it cannot write tests. `auto-land` is the other routing label: it is the sole eligibility gate for `/tld-autoland`, and a typo fails **safe** — the ticket is skipped with "not labeled `auto-land`" rather than merged. There is no synonym for it, deliberately; a flow that merges into the default branch should match one exact string and nothing else.

---

## Story Points (point estimates)

Linear's point estimate is a first-class issue field (`estimate`). Jira's is a **custom field**, which changes three things for any skill that writes a size:

- **The field id is per-instance.** There is no fixed name to hard-code — `Story Points` is `customfield_10016` on many Jira Cloud sites but not all, and a site can carry both `Story Points` and a legacy `Story point estimate`. Resolve it at call time with `getJiraIssueTypeMetaWithFields` (through `executeRead`) for the project + issue type and match on the field's human name; do not assume an id. Pass `requiredFieldsOnly: false`: the default lists required fields only, so an optional Story Points field looks missing. Then set it with `fields: [{"id": "<fieldId>", "value": <points>}]`.
- **It is screen-scoped, and Sub-task screens commonly omit it.** Jira only accepts a field that is on the create/edit screen for that project *and that issue type*. Since TLD creates work as Sub-tasks, the usual failure is not "wrong id" but "Story Points is configured for Story and Epic, not Sub-task" — the write is rejected even though the field exists. Adding it is a Jira project-configuration change (screens, not code), so a skill cannot fix it at runtime.
- **A rejected size must not fail the operation.** The point value is metadata; the ticket's AC, files, labels, and parent link are the payload. Skills that set a size report that the size was not applied and continue, rather than aborting a ticket creation that otherwise fully succeeded.

`/tld-ticket` step 6 is the current writer. If the size silently matters to your reporting, check once that the field is on the Sub-task screen rather than trusting per-ticket output.

---

## Concurrency (multiple assignees)

Jira is multi-person, so "the one ticket that is In Progress" is project-wide ambiguous. Every neutral "current ticket" operation scopes to **the current user**:

- Resolve "me" via `atlassianUserInfo` (returns `accountId`), or use JQL `currentUser()` directly.
- "My current ticket" = the issue that is In-Progress-category **and** assigned to me:
  `project = "<key>" AND statusCategory = "In Progress" AND assignee = currentUser()`.
  Exactly one is the normal case; zero means "run /tld-setup"; two or more means ask which one.
- Discovery (`/tld-setup`) skips sub-tasks that are In Progress and assigned to **someone else** — they are claimed.

This same scoping is applied on the Linear path too (you were always the only assignee there), so it lives in the neutral canonical blocks rather than as a Jira-only branch.

---

## Tool-name map

Concrete Atlassian MCP tools for each neutral operation. All take `cloudId`.

The connector has two kinds of operation. The table marks the second kind with the tool that runs it.

| Kind | How to call it |
|---|---|
| In the tool list | Call it by name |
| Marked `executeRead` or `executeWrite` | Call that tool with `name`, `cloudId` and `inputs`, for example `executeRead({ name: "listJiraIssueTransitions", cloudId, inputs: { issueIdOrKey: "WEB-12" } })`. `cloudId` sits beside `inputs`, not inside it |

For an operation this table does not list, call `discover` with the goal in plain words. It returns the exact name and inputs.

| Neutral operation | Linear call (ADAPTERS.md) | Jira (Atlassian MCP) |
|---|---|---|
| Get current user | viewer/`me` | `atlassianUserInfo` |
| Resolve cloudId / verify project exists | `get_project` | `getAccessibleAtlassianResources`, then `listJiraProjects` via `executeRead` (`query` = the key, then match `key` exactly) |
| List my in-progress ticket | `list_issues` + assignee filter | `searchJiraIssuesUsingJql`: `project = "<key>" AND statusCategory = "In Progress" AND assignee = currentUser()` |
| List a milestone's tickets in order | `list_milestones` + `get_milestone` + `## Order` | `searchJiraIssuesUsingJql`: `parent = "<storyKey>" ORDER BY Rank ASC`, with `view: "full"` |
| Get one ticket | `get_issue` | `getJiraIssue` (`view: "full"` for parent, sub-tasks, links or category key) |
| Read a ticket's comments | list comments | `listJiraIssueComments` |
| Create a ticket | `save_issue` (create) | `createJiraIssue` (`issueType: "Sub-task"`, `parent` = Story key; `labels` and `priority` are inputs of their own) |
| Transition a ticket's status | `save_issue` (state) | `listJiraIssueTransitions` via `executeRead` → `transitionJiraIssue` |
| Edit a ticket (labels, assignee, fields) | `save_issue` | `editJiraIssue`: `assignee: {"id": "<accountId>"}`, and everything else in the `fields` list (see [setting fields](#setting-fields-pass-a-list)) |
| Link two tickets | `save_issue` (related) | `acli jira workitem link create --out <key> --in <key> --type Relates --yes`. With `--type Blocks`, the `--in` ticket blocks the `--out` ticket. The connector's own `createJiraIssueLink` runs through `executeWrite`, and a permission rule for that tool allows every write the connector can look up, so use `acli` |
| List a ticket's web links | (n/a) | `listJiraIssueRemoteIssueLinks` via `executeRead` |
| Post or update a ticket comment | comment-create / comment-update | `addOrEditJiraIssueComment` (`commentBody`; pass `commentId` to update in place, which replaces the whole body) |
| Create the milestone Story | `save_milestone` | `createJiraIssue` (`issueType: "Story"`) |
| List issue types / hierarchy | (n/a) | `listJiraProjectIssueTypesMetadata` via `executeRead` |
| Resolve a username → account id | (n/a) | `lookupJiraAccountId` via `executeRead` (`query` = name or email) |
| List labels in use | `list_issue_labels` | `searchJiraIssuesUsingJql` with `labels in (...)` and read each issue's `labels` |
| Reachability probe | `list_teams` (with retry) | `atlassianUserInfo` (with one retry) |

`create_issue_label` from the Linear contract has **no Jira equivalent** — labels are not created, only used (see [labels](#labels)).

### Reading tickets: ask for the full view

`getJiraIssue` and `searchJiraIssuesUsingJql` return a short default view, and it leaves fields out **without an error, even when `fields` names them**. Pass `view: "full"` with a tight `fields` list whenever a step reads one of these:

| Needed | Default view | `view: "full"` |
|---|---|---|
| Summary, description, labels, status name | Returned | Returned |
| `parent`, `subtasks`, `issuelinks` (blockers) | Left out | Returned |
| `issuetype` | Returned by a search, left out by `getJiraIssue` | Returned |
| `status.statusCategory.key` | Left out, name only | Returned |
| `assignee.accountId` | Left out, name only | Returned |
| Comments | Left out | Left out: use `listJiraIssueComments` |

A missing `issuelinks` field in the default view is not proof that a ticket has no blockers, and a missing `comment` field is not proof that it has no comments.

### Setting fields: pass a list

`createJiraIssue`, `editJiraIssue` and `transitionJiraIssue` take `fields` as a **list**, one entry per field, each with one selector (`id`, `key` or `name`) and a `value`: `fields: [{"id": "fixVersions", "value": [{"name": "<release>"}]}, {"id": "priority", "value": {"id": "2"}}]`. The input is a list, so the older `{"fixVersions": [...]}` object shape does not fit it. Each entry replaces the field's whole value, so send the full list for labels and other multi-value fields.

---

## Completion comment + handoff (tld-writeup)

`tld-writeup` posts the standardized completion comment and writes the machine-readable handoff. On Jira:

- **Post/update the comment idempotently.** Use `addOrEditJiraIssueComment` with `contentFormat: markdown`. The
  comment's first line is the marker `# <KEY> complete — <title>` and its Handoff block carries
  `Run: <session id>`. To avoid duplicates, read existing comments first
  (`listJiraIssueComments`; page with `startAt` until `isLast` is true), find the one bearing this ticket's
  marker **and** the same `Run:` id, and if present pass its `id` as `commentId` to update in place;
  otherwise add a new comment. Exactly one completion comment per ticket +
  run.
- **Write the handoff into the shared checklist.** The Handoff field names are the existing checklist keys
  (`handoff_state`, `handoff_validation_summary`, `handoff_changed_files_summary`, `handoff_token_usage`,
  `handoff_blocker`) written via `agent-checklist set --field <name> --value <value>`, then
  `agent-checklist check --key handoff_state_recorded`. This is tracker-independent — the same keys are used
  on Linear — but it is the signal the orchestrator reads to know the ticket is done, so it must be written
  even though the comment already carries the same block in prose.

## Audit-findings comment (tld-audit)

`tld-audit` records its **low/medium non-blocker** findings as one standardized, machine-aggregatable
comment per ticket. On Jira:

- **Post/update idempotently.** Use `addOrEditJiraIssueComment` with `contentFormat: markdown`. The comment's
  first line is the marker `# <KEY> audit findings — non-blockers`. To avoid duplicates, read existing
  comments first (`listJiraIssueComments`; page with `startAt` until `isLast` is true), find the one bearing
  this marker, and if present pass its `id` as `commentId` to update in place; otherwise add a new comment. Exactly one audit-findings comment
  per ticket, updated on every re-run (not one per run, not one per finding).
- **The shape** carries a `Summary: <N> findings · <O> open · <R> resolved` line and a fixed-column table
  (`id | severity | status | location | summary`). The marker line and the `Summary:` line are the stable
  contract `tld-story-review` parses to roll up Open/Resolved counts per child; the table is per-finding
  detail. Stable per-ticket `id`s let a finding flip `open → resolved` across re-runs without renumbering.
- **HIGH findings are not written here** — they are blockers surfaced by the audit's hard-stop, not
  non-blockers. Only `low` and `medium` land in this comment.

## What Jira cannot mirror (residual risks)

| Linear behavior | Jira reality | Consequence |
|---|---|---|
| `## Order` text list as source of truth | Order is drag-rank; no canonical text | Declare Jira rank authoritative. A future reconcile is out of scope. |
| Label create + "fail on unknown label" | Free-text labels, no registry | Typo labels do not error; bootstrap is a no-op. |
| Five status classes | Three status categories | Done vs Canceled told apart by name, not category. |
| Direct status field write | Status changes go through workflow transitions | Use `listJiraIssueTransitions` → `transitionJiraIssue`, not a field set. |
| Flat Milestone → Ticket model | Story → Sub-task here | Tickets are Sub-tasks; only a Story's sub-tasks are TLD tickets. Sibling Tasks/Bugs/Stories are not picked up by the pipeline unless modeled as the milestone Story itself. |
| Milestone `sortOrder` | Story rank / backlog order | Milestone order = Story rank; reorder by dragging in the backlog. |

> **Data note:** a project whose tickets were imported from another tracker (e.g. Linear) as flat **Task** issues with no parent Story will need those tickets reorganized into milestone Stories with Sub-task children to use the Story/Sub-task model (a one-time data migration, separate from the skill changes).
