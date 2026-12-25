---
name: tld-audit
description: |
  Security and architecture audit of the current ticket's uncommitted changes: business logic in the
  wrong tier, missing auth checks, RLS gaps, exposed secrets, validation holes. Use when the user
  says "tld-audit", "audit", "security check", "check my work", "anything I'm missing", or wants a
  safety review before committing. Best after /tld-build and before /tld-run-test. Read-only for
  code; records low and medium non-blockers as one idempotent tracker comment and files each real
  out-of-scope finding as its own ticket.
---

# TLD Audit

You are running a security and architecture review of the current ticket's changes. Your job is to catch the mistakes the developer isn't thinking about: logic that belongs on a different layer, missing protections, data exposure risks, and architectural smells.

**This skill is read-only with respect to code. It reports findings, records the non-blocker ones as a standardized tracker comment, and files each real out-of-scope finding as its own ticket (§3.6), but does NOT modify any code.**

## When to use this

- After `/tld-build`, before `/tld-run-test` (recommended spot in the flow)
- Anytime the user wants a sanity check on their changes
- After work outside the pipeline that touched auth, data, or API code
- When a ticket involves new tables, endpoints, or user-facing features

## Process

**Tracker resolution:**

This skill's ticket and milestone operations are written using neutral adapter names (`get_issue`, `save_issue`, `list_milestones`, and so on). Resolve every such operation against the tracker named in `.tld/campaign.md` → Project → Issue tracker:

- **Jira** (default) — perform each operation per docs/JIRA.md (milestone = Story, ticket = Sub-task, order = rank, status by category, status changes via workflow transitions). docs/JIRA.md § Tool-name map is the 1:1 lookup.
- **Linear** — call the Linear MCP tools directly; they match the adapter names used in this skill. Contract: docs/ADAPTERS.md.
- **Any other tracker** — stop and output:
    "Issue tracker '{tracker}' is not supported by the TLD skills. Supported: Jira, Linear. See LIMITATIONS.md."
  Do not invent an adapter.

### 1. Identify what changed

List the ticket's changed files with the command in `~/.claude/skills/docs/SHARED_STEPS.md` part 6, and read each new file (`??`) in full: `git diff` does not show it. Also check the active ticket context from the conversation for the expected file list.

**If the conversation lacks current-ticket context** (no ticket ID known, no description, no "Files to Create/Modify" list), fall back to the tracker. Resolve "me" via the tracker's current-user call, then query the configured project for issues that are In Progress AND assigned to me:

- **Exactly one In-Progress ticket assigned to me:** Load it and use it as the current ticket. Extract title, description, AC, and Files to Create/Modify.
- **Zero In-Progress tickets assigned to me:** Stop and output: "No ticket context and no In-Progress ticket assigned to you. Run /tld-setup to pick one up, or provide the ticket ID." Do not proceed — the audit needs a spec to compare against.
- **Two or more In-Progress tickets assigned to me:** Stop and output the list of IDs and titles with: "Multiple tickets are In Progress — unclear which to audit. Resolve one first (complete, cancel, or tell me which ID)." Do not guess.

If the tracker is unreachable, stop and output: "Cannot reach the issue tracker — aborting. No offline mode."

Group the changes by layer:
- **Database** — migrations, seed files, SQL
- **Backend** — edge functions, shared modules, stored procedures
- **Frontend** — components, pages, services, API calls
- **Config** — env files, package.json, supabase config

### 2. Run the audit checks

For each changed file, apply the relevant checks from the categories below. Skip checks that don't apply to the file type.

---

#### CHECK 1: Frontend doing backend's job

**What to look for:** Business logic, data mutations, or authorization decisions happening on the frontend instead of the backend.

- **Data writes without edge function:** Frontend code that calls Supabase directly for INSERT/UPDATE/DELETE instead of going through an edge function. The anon key + RLS is not enough for mutations that need validation.
- **Business logic in components:** Your domain logic (scoring, ranking, phase transitions, etc.) living in frontend code. These belong in stored procedures or edge functions.
- **Client-side authorization:** Code like `if (user.role === 'admin')` in React components to gate features. The backend must enforce this; frontend checks are UX only, not security.
- **Secret-adjacent values:** API keys, internal IDs, admin endpoints, or configuration that reveals system internals in frontend code. Check for anything that isn't `NEXT_PUBLIC_*` (the Next.js client-side env-var convention — other frameworks use different prefixes such as `VITE_`, `REACT_APP_`, or `PUBLIC_`; adapt the check to your framework).

**Severity:** HIGH for data mutations and auth decisions. MEDIUM for business logic.

---

#### CHECK 2: Missing auth on backend endpoints

**What to look for:** Edge functions that accept requests without verifying the caller.

- **No auth check on mutation endpoints:** Any edge function handling POST/PUT/PATCH/DELETE that doesn't call `[your-auth-helper](req)` or `[your-api-key-helper](req)` near the top.
- **Auth check but no early return:** Auth is called but the function continues even when `error` is returned. Pattern to look for:
  ```typescript
  const { user, error } = await [your-auth-helper](req);
  if (error || !user) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401 });
  ```
- **Admin endpoints without admin check:** Functions that should be admin-only but don't verify `ADMIN_API_KEY`.
- **GET endpoints exposing private data:** Query endpoints that return user-specific data without filtering by `auth.uid()`.

**Severity:** HIGH for missing auth. MEDIUM for auth without early return.

---

#### CHECK 3: RLS policy gaps

**What to look for:** New tables or modified tables without proper RLS.

- **Table created without `alter table ... enable row level security`:** Every table must have RLS enabled.
- **Missing SELECT policy:** Tables that should be publicly readable need an explicit `for select to public using (true)` policy.
- **Missing owner-based write policies:** Tables with user data need `for insert/update/delete to authenticated using (auth.uid() = user_id_column)`.
- **Overly permissive policies:** `using (true)` on INSERT/UPDATE/DELETE means anyone can write. This is almost always wrong.
- **Service role grants:** New tables should have `grant all on [table] to service_role` for edge function access.
- **Missing grants for anon/authenticated:** If RLS policies reference these roles, the roles need SELECT/INSERT/UPDATE grants on the table.

**Severity:** HIGH for missing RLS or overly permissive write policies. MEDIUM for missing grants.

---

#### CHECK 4: Input validation gaps

**What to look for:** Endpoints that accept user input without validating it.

- **No validation on request body:** Edge functions that destructure the body without checking types, lengths, or allowed values. Look for `const { field } = await req.json()` without subsequent validation.
- **SQL injection risk:** String interpolation in SQL queries instead of parameterized queries. Look for template literals in SQL: `` `SELECT * FROM table WHERE id = '${userInput}'` ``.
- **Frontend-only validation:** If the frontend validates a field (length, format, etc.) but the backend endpoint accepts the same field without validation. The backend must validate independently.
- **Missing enum/range checks:** Fields that should be constrained (e.g., round must be one of R32/R16/QF/SF/F) but are accepted as arbitrary strings.

**Severity:** HIGH for SQL injection. MEDIUM for missing validation.

---

#### CHECK 5: Data exposure

**What to look for:** API responses or database queries that return more data than the client needs.

- **SELECT * in queries:** Edge functions that select all columns when only a few are needed. Especially dangerous with tables that have internal columns (hashed keys, admin flags, etc.).
- **Leaking internal IDs or hashes:** API responses that include `api_key_hash`, service-internal UUIDs, or database metadata.
- **Error messages revealing internals:** Catch blocks that return the raw error message to the client. Pattern: `return new Response(JSON.stringify({ error: err.message }))` — this can leak table names, column names, or constraint details.
- **Sensitive data in logs:** `console.log` of request bodies, tokens, or user data that would appear in function logs.

**Severity:** HIGH for leaking secrets/hashes. MEDIUM for verbose errors. LOW for SELECT *.

---

#### CHECK 6: Architecture smells

**What to look for:** Patterns that work now but will cause problems.

- **Duplicated types:** Same TypeScript interface defined in both frontend and backend without a shared source. Changes to one will silently diverge from the other.
- **Hardcoded URLs or IDs:** Production URLs, specific domain IDs, or environment-specific values baked into code instead of coming from config/env.
- **Missing error handling on fetch:** Frontend API calls without try/catch or .catch(), or without handling non-200 responses.
- **Race conditions in state updates:** Frontend code that reads state, makes an async call, then writes state without checking if state changed during the call.
- **Missing CORS headers:** New edge functions without proper CORS handling (check for OPTIONS method handling and `Access-Control-*` headers).

**Severity:** MEDIUM for most. LOW for style issues.

---

### 3. Output

Present findings in a severity-grouped table format:

```
## Audit Report — [ticket ID]

**Files reviewed:** [count]
**Findings:** [count] ([X] high, [Y] medium, [Z] low)
```

**If findings exist:**

| # | Severity | Check | File | Finding | Fix |
|---|----------|-------|------|---------|-----|
| 1 | HIGH | Auth gap | `functions/foo/index.ts` | POST handler missing auth check | Add `[your-auth-helper](req)` with early 401 return |
| 2 | MEDIUM | Frontend logic | `components/[YourFeature].tsx` | Score calculation in component | Move to stored procedure or edge function |
| 3 | LOW | Data exposure | `functions/bar/index.ts` | `SELECT *` on `[your-domain-table]` | Select only needed columns |

Sort by severity (HIGH first), then by check number.

**If no findings:**

```
No issues found. The changes look clean from a security and architecture perspective.
```

### 3.5 Record the non-blocker findings comment

The findings above are also recorded to the tracker as one standardized, machine-aggregatable comment, so whoever closes out the Story can count and list open findings across every child. **This still modifies no code — it posts a tracker comment only.**

**When this runs:** whenever the audit produced one or more **low or medium** findings and a current ticket is resolved (from §1). HIGH findings are blockers, not non-blockers — they are surfaced by the hard-stop options below and are **not** written to this comment. If there are no low/medium findings, skip this step (post nothing).

**Finding schema.** Each recorded finding carries exactly five fields:

| Field | Values | Notes |
|-------|--------|-------|
| `id` | `a1`, `a2`, … | Stable per ticket. Assigned in the first audit and preserved on every update. Never renumbered, never reused. |
| `severity` | `low` \| `medium` | Map the §2 severities: MEDIUM → `medium`, LOW → `low`. HIGH is excluded (it is a blocker). |
| `status` | `open` \| `resolved` | A finding that no longer reproduces on a re-run flips to `resolved`. It is **not** deleted. |
| `location` | `` `path/to/file.ts:line` `` or an area name | Use file:line when known; otherwise the subsystem or area. |
| `summary` | one line | The finding plus its fix, terse. |

**Stable ids across re-runs.** Before writing, read the existing audit-findings comment for this ticket (if any). Match each current finding to an existing row by `location` + `summary`:

- Already present and still reproduces → keep its `id`, keep `status: open`.
- Present but no longer reproduces → keep its `id`, flip to `status: resolved`.
- New → assign the next `id` after the highest existing one.

**Idempotent upsert (one comment per ticket).** Post exactly one audit-findings comment per ticket, updating it in place on every re-run — never a second comment. Resolve the operation against the tracker in `.tld/campaign.md`:

- **Linear** — find the existing comment by its marker first line and update it; else create it. Contract: docs/ADAPTERS.md.
- **Jira** — per docs/JIRA.md: `listJiraIssueComments`, find the comment whose body starts with the marker line, then `addOrEditJiraIssueComment` passing its `commentId` to update in place; else add a new comment. Use `contentFormat: markdown`.

**The comment shape** (fill every line; keep the structure fixed):

````markdown
# <TICKET-KEY> audit findings — non-blockers

Run: <session id>   <timestamp>
Summary: <N> findings · <O> open · <R> resolved

| id | severity | status | location | summary |
|----|----------|--------|----------|---------|
| a1 | medium | open | `components/Bracket.tsx:42` | Score calc in component; belongs in an edge function |
| a2 | low | resolved | `functions/bar/index.ts` | Narrowed SELECT * to needed columns |
````

- The **marker** is the first line, `# <TICKET-KEY> audit findings — non-blockers`. It is how the comment is found for idempotent update and how a reader locates it per child. Do not alter it.
- `<N>` is the total row count, `<O>` the count with `status: open`, `<R>` the count with `status: resolved`. These are the numbers the completion write-up's Audit line (`recorded: N   Open: N   Resolved: N`) and the Story rollup read.
- One row per finding, sorted `open` before `resolved`, then by `id`.

**Parsing contract (DROSS-24).** A reader aggregates a child's non-blockers by: (1) finding the comment whose first line is the marker; (2) reading the `Summary:` line for the Open/Resolved counts; (3) optionally parsing the table rows for per-finding detail. The marker line and the `Summary:` line are the stable contract; treat the table as detail.

> **Template location.** This shape is carried inline here for now. Phase 4 extracts the standardized templates to a shared `share/templates/` file both agents read (in workflow-tools); when the shared audit-findings template lands, switch to reading it so the Codex and Claude copies cannot drift.

### 3.6 File every real out-of-scope finding as its own ticket

A finding is **out of scope** when it is real but fixing it is not this ticket's work: it sits in a file the ticket's "Files to Create/Modify" does not list, or in behaviour its AC does not cover. Such a finding is filed as its own ticket **in this run**, before the §3.5 comment is written, at any severity. Nobody reads an audit comment as a backlog, and a finding left there is a finding nobody files. In lab-inventory an audit comment called the Lovable fallback host "worth its own ticket" and filed nothing; a month later that host broke forgot password and the upgrade button.

1. **De-dup first.** Search the tracker for an open ticket that already names the same location and defect. If one exists, use its key and file nothing.
2. **File it.** Otherwise create one standalone ticket in the campaign's project, not a Sub-task of the current milestone: it is not this milestone's work. Jira: `createJiraIssue`, type Bug for a defect and Task otherwise, then link it to the current ticket with `acli jira workitem link create --out <new key> --in <current key> --type Relates --yes`. Linear: `save_issue` with a related link. Priority follows severity: HIGH → High, MEDIUM → Medium, LOW → Low. Body: the location (`file:line` or area), the finding, the break it allows, the fix, and the line `Found by /tld-audit on <current ticket key>`. Never copy a secret, token or key value into the ticket, even when the finding is that one is exposed: name the `file:line` only. A ticket is read by more people and more integrations than the repo, so pasting the value there spreads the leak it reports.
3. **Carry the key.** The finding's row in the §3.5 comment ends its summary with `→ <KEY>`, and the §3 report table names the key too. A HIGH finding is not in the comment, so its key goes in the report only.

**No promise without a key.** The phrases "worth its own ticket", "should be ticketed" and "ticket separately", and any wording that means the same, never appear in an audit comment or report without a ticket key next to them. If the tracker refuses the create, say so in the report with the tracker's error, and write `not filed: <error>` in the row instead of the key. Never fall back to the phrase.

### Numbered shortcut recognition

When you present the "What's next?" options at the end of your output, the user may respond with just a number (e.g., "1" or "2"). If the user's next message is a bare number matching one of the options you presented, treat it as if they typed the corresponding slash command and invoke that skill immediately.

### 4. Present options

---

**If HIGH severity findings exist:**

**What's next?**

> **1.** Fix the findings above, then re-run /tld-audit
>    Best for: standard flow after finding issues

> **2.** /tld-run-test — skip audit fixes, proceed to verify
>    Best for: you disagree with the audit (not recommended)

> **3.** /tld-ticket — file the findings as their own ticket
>    Best for: findings are out of scope for this ticket

Type **1**, **2**, or **3** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT fix the findings yourself, do NOT invoke `/tld-run-test` or any other skill. Wait for the user to pick an option or type a command.**

**If MEDIUM severity findings exist (no HIGH):**

**What's next?**

> **1.** Fix the MEDIUM findings above, then re-run /tld-audit (Recommended)
>    Best for: standard flow — medium findings deserve a closer look before shipping

> **2.** /tld-ticket — file the findings as their own ticket
>    Best for: findings are real but out of scope for this ticket

> **3.** Acknowledge and proceed to /tld-run-test
>    Best for: you've reviewed each MEDIUM finding and consciously accept it

Type **1**, **2**, or **3** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT fix the findings yourself, do NOT invoke `/tld-run-test` or any other skill. MEDIUM findings require an explicit acknowledgement — silence is not approval. Wait for the user to pick an option or type a command.**

**If only LOW or no findings:**

**What's next?**

> **1.** /tld-run-test — verify, manual QA, and commit
>    Best for: everything looks clean, ready to verify

> **2.** Fix a low-severity finding first, then re-run /tld-audit
>    Best for: low-severity findings worth fixing inline

Type **1** or **2** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT invoke `/tld-run-test` or any other skill. Wait for the user to pick an option or type a command.**

## What this skill does NOT check

- **Performance** — no query plan analysis, bundle size checks, or load testing
- **Accessibility** — no ARIA or screen reader checks
- **Test coverage** — that's /tld-run-test's job (drift check covers AC coverage)
- **Code style** — no linting or formatting checks

This is a security and architecture review only. It catches the "you built it on the wrong layer" and "you forgot to lock the door" mistakes.
