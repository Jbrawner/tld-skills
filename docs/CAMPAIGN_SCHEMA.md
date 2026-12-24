# Campaign schema (`.tld/campaign.md`)

This is the canonical schema reference for the per-repo `.tld/campaign.md` file. The
`campaign-init` and `campaign-edit` skills follow it. When either skill and this document
disagree, this document is the source of truth.

The file lives at `{repo}/.tld/campaign.md`, one per repo, gitignored. There is no global or
active campaign.

## Versions

| Version | Sections |
|---|---|
| v0.1 | The four required sections: `Project`, `Test Commands`, `Stack`, `Commit format`. |
| v0.2 | v0.1 plus one **optional** section: `Allowed statuses`. (`Pipelines`, the other v0.2 section, is retired: nothing reads it, and a file that still has one stays valid.) |
| v0.3 | v0.2 plus one **optional** field in `Stack`: `Reset command`. |

v0.2 is a strict superset. **A file with only the four v0.1 sections is a valid v0.2 file and
behaves exactly as it did under v0.1** — the new section is opt-in, and every consumer
treats its absence as "use the built-in default." There is no version marker line in the
file; a file is v0.2 simply if it uses the v0.2 section. v0.3 adds one optional field the same way,
`Stack.Reset command`: absent means the built-in default, and a file is v0.3 simply if it carries
the field.

## Required sections (v0.1)

These four must be present. Their fields and validation rules are unchanged from v0.1.

```markdown
## Project
- Issue tracker: {Jira | Linear | ...}
- Project name: {display name}
- Team: {team / workspace}
- Ticket prefix: {e.g. DROSS}

## Test Commands
- Backend: {command or blank}
- Frontend: {command or blank}
- Landing: {command or blank}
- Full: {command or blank}

## Stack
- Backend directory: {dir or blank}
- Frontend directory: {dir or blank}
- Landing directory: {dir or blank}
- Database: {the local database(s), e.g. Supabase local at 127.0.0.1:54321; stack 2 at 127.0.0.1:54621}
- Changelog path: {path or blank}

## Commit format
- Pattern: {e.g. feat/(DROSS-XXX): title}
- Co-author: {trailer or blank}
```

Required non-empty fields: `Project name`, `Ticket prefix`, `Commit format.Pattern`.

`Stack.Database` names every local database the project may use, one or more, each by address
and, where two projects can share a port, by container. A lane picks one with the prefix its
test commands carry (`. <file> && <command>`); the local DB safety check refuses any database
the line does not name.

## Optional section (v0.2)

### `## Allowed statuses`

The working statuses the pipeline is allowed to move a ticket through. A simple list. Its absence
means "use the built-in defaults" (`In Progress`, `In PR`, `In Release`, `Done`), so a file without
this section behaves exactly as today.

`In PR` in that default list is the **pre-merge status** — where a ticket sits once its work is
finished but its code has not reached the default branch. Every TLD skill that stops before a merge
writes this status rather than `Done`; see [DONE_MEANS_MERGED.md](DONE_MEANS_MERGED.md). A project
whose tracker has no such status is supported: its finished tickets stay `In Progress` until a merge
is confirmed, and no skill substitutes `Done`.

```markdown
## Allowed statuses
- In Progress
- In PR
- In Release
- Done
```

Consumer of record: the workflow status guard (DROSS-26 moves the previously-hardcoded
`SAFE_JIRA_STATUSES` set to read this section, defaulting to the four names above so a default run
is unchanged).

## Optional field (v0.3)

### `Stack.Reset command`

One optional line inside the required `Stack` section, anywhere after `Database`:

```markdown
- Reset command: {command that resets the lane's own local database from empty, e.g. bash .tld/lane-db.sh reset}
```

`/tld-gate` runs it from the repo root to prove the milestone's migrations apply from empty. It
should act on the database the current worktree's lane prefix selects and refuse the shared one,
the first database `Stack.Database` names, as lab-inventory's `.tld/lane-db.sh` does. Blank or
absent: the gate runs the platform's own reset under the lane prefix instead, and only when that
prefix selects a database other than the first one named; a project whose `Database` names a single
database resets it as before.

## Known-section allowlist

The complete set of section headings `campaign-init` and `campaign-edit` write:

`Project`, `Test Commands`, `Stack`, `Commit format`, `Allowed statuses`.

Neither skill creates a heading outside this set. `campaign-edit` keeps a retired `## Pipelines` block
byte for byte when an old file still has one.

## Backward compatibility

- A campaign.md with only the four v0.1 sections scaffolds and edits exactly as it did
  under v0.1.
- A campaign.md without `Stack.Reset command` gates exactly as it did under v0.2: `/tld-gate` uses
  the platform's reset under the lane prefix, and never on a shared stack.
- Every v0.2 consumer treats an absent section as "use the built-in default," so opting out is the
  default.
