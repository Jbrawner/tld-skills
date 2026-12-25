# Mode `start`

1. **Load the config** (SKILL.md, Config). Stop on anything missing.
2. **Title this session** with the hub title (`set_session_title`, `session_id: "self"`). Lanes see your messages labelled `From "<hub title>"`, and the picks bullet `/tld-goal-handoff` writes names that title. The title must not match the lane prefix.
3. **Ask once** (AskUserQuestion) for anything not already said: stop deadline, merge freeze, lanes on hold, and whether you merge on green. Record the user's merge words verbatim with the time. Without them, `land` stops at green and asks, and auto-merge stays off; it never merges on its own reading.
4. **Build the lane map from full session ids.** `list_sessions` (limit 100): every session whose title matches the lane prefix. Record the full `local_…` id, title, cwd and isRunning. Never shorten an id to its first 8 characters and never find a lane by folder: worktrees are recycled, and two sessions can share a prefix or a folder. Then the **side-session tree**: every session whose `startedBy` is a lane's id, under that lane. Find each lane's transcript: the `.jsonl` under `~/.claude/projects/<cwd with / and . turned into ->/` whose last `custom-title` line equals the lane's title (`scan.py --find`), as `/close-out all` does; never just the newest file. Print the map as a table and confirm it with the user.
5. **Write the state folder**, then build `ready.md` (`refill.md`, step 1) so an emptied lane can be refilled at once.
6. **Write `watch.json`** (its settings are below) and run the first tick now, as a full pass. Its last step starts the watcher. Say in one line that the watcher lives only in this session and needs the app open on an awake Mac with the lid open.

## Who runs what

| Who | Runs | Why |
|---|---|---|
| A lane | A `/goal` (from `/tld-goal-handoff`) or a hub brief | A goal holds one long piece of work and its end condition: build these tickets, land them, report. |
| The hub | This skill plus the watcher | Nothing the hub does is worth a model run until a lane or a PR changes. The watcher waits for that change with no model use, and its exit starts the next tick. |
| An unattended night | The same, with the stop time in `deadline` | The watcher wakes the hub at the deadline. Leave the hub without a `/goal`: a goal starts a new turn each time the hub stops to wait, which spends tokens on waiting. |

## The watcher's settings

`watch.json` in the state folder holds its settings. The watcher reads it again on every pass, so an edit needs no restart:

| Setting | Value |
|---|---|
| `repo` | The main checkout's path |
| `lanes` | One entry per lane and per running side session: `name` (its title), `transcript` (full path), and `waiting: true` while it waits on the user, waits for the hub's go, or has no work left |
| `requiredChecks` | The config's required checks, as a list |
| `stallMinutes` | The config's `Stall minutes` |
| `safetyPattern` | The safety pattern below, as a JavaScript regular expression |
| `deadline` | The stop time with its time zone (`2026-12-16T09:00:00-08:00`), or leave it out |
| `ignorePrs` | Numbers of open PRs that belong to no lane |

## The safety pattern

The safety pattern is always `supabase db reset`, `db push`, `supabase migration (list|repair)` without `--local`, `gh variable`, `git push` to the default branch, `--force`, `git tag`, any env file holding a password, joined with the config's production pattern. It goes into `watch.json` as `safetyPattern`.
