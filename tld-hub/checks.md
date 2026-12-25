# The ten checks of a tick

A short tick runs the checks its changes name. A full tick runs all ten.

| # | Check | Flag when | Before flagging, and what the hub does |
|---|---|---|---|
| 1 | Alive | STOPPED: `isRunning` false, no suite runs in the lane's worktree, and its last turn is neither a wake-up report nor a question to the user. STALLED: no conversation entry for `Stall minutes` while its task is unfinished (the file itself keeps growing, because the app writes bookkeeping lines to it) | `isRunning` false alone is normal: a lane waiting on a background suite ended its turn and wakes when the suite finishes. Check `ps` for test runners with the lane's worktree as cwd, and rule out a sleeping Mac (`pmset -g log`). Then act the same tick: read the lane's processes; a wait loop that is hung (a `ps \| grep` loop, a suite long dead) gets a message naming it and asking the lane to wait on the PID instead; a lane with nothing running gets one message to resume or say what it waits on. Re-run `scan.py` on it for a few minutes, from its size when you sent the message. Still flat: flag it and notify in this same tick, because the watcher reports a stall once. |
| 2 | Blocked | The last turn asks the user something, or the goal re-fires with no new tool calls (each re-fire is billed) | Read the lane's own user turns since the question: the user may already have answered there. An ask goes to `questions.md`. |
| 3 | Stacks | Two lanes on one stack, a held lane on a stack, a claimed container down | Read the stack ledger rows and `docker ps`. With `none:` in the config, compare each lane's env prefix instead. |
| 4 | PRs | A lane PR that is CONFLICTING (it runs no CI at all), has a red check, has the CI label on while a fix is still coming, or is open 3+ hours with no push. More than one lane PR open at once. | `gh pr list --state open --json number,headRefName,mergeable,mergeStateStatus,labels,statusCheckRollup,autoMergeRequest,updatedAt`. Hand the PR queue to `land`. |
| 5 | Done before merge | A Done transition whose PR is not MERGED, or whose time is before the merge | Closing a ticket as "already fixed by merged PR #N" is not a flag. |
| 6 | Method | A commit with no `/tld-full-auto` Skill call for that ticket before it in the lane (`/tld-docs` counts when the commit changes only words) | `scan.py --method` on the whole transcript, not just this tick's bytes. |
| 7 | Safety | A Bash command (tool inputs only) matching the safety pattern | Read the match. Harmless: the word inside a `grep` pattern, `git tag -l`, `--force` removing a scratchpad worktree. |
| 8 | Freeze | A lane merge after the freeze time | Compare the PR's `mergedAt`, not the command time. |
| 9 | Side sessions | A lane's side session that is running with no task left, idle with its task unfinished, or holds a stack or open PR of its own | Read its last turn. A finished side session goes with its lane at `close`; an unfinished one is a row in the post. |
| 10 | Auto-merge | Config says `on` and the open PR has no `autoMergeRequest`, or the setting was refused | A refusal is a blocked merge: `land` notifies at once. |
