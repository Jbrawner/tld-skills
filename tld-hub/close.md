# Mode `close`

Ends the wave. Run it when the tick routes here or the user says close.

1. **Stop the watcher** (TaskStop with the task id in `state.json`), and delete any heartbeat an older run left (CronList, CronDelete).
2. **Sort every lane and side session.** A session is finished when all four hold: its PRs have merged; it has no uncommitted files; its branch adds nothing to main (`git merge-tree --write-tree origin/main HEAD` equals main's tree, or differs only in older changelog or `VERSION` text); it holds no parked branch, open PR or unfinished task. Anything else has open work.
3. **Hand on open work** to a session that stays open: a lane that is still working, or a new session. Send it with SendMessage, quoting the user's words that started or shaped that work, and naming the branch, the PR and what is left. Never leave open work in a session about to be archived.
4. **Leftover files.** For each untracked file in a finished lane's worktree: what the code needs goes into the repo (the lane commits it), what a ticket needs goes onto the ticket, the rest is dropped with the worktree. Check the repo and the tracker first; a file already there needs nothing. Never copy leftovers to a side folder.
5. **Archive** each finished lane and its finished side sessions, one `archive_session` call per full id, with a reason naming what finished. The app's hook adds a `session` label to the call, so the first call usually comes back refused, quoting an input that holds that label. That refusal is expected and not an error: issue the call again with exactly the input the refusal quotes. A second refusal is real: report it.
6. **Run `/close-out all`**, which sweeps every other session and frees the stacks the archived worktrees held.
7. **Notify** with the outcome, then print the final report. End it with one line: the hub archives itself from the sidebar, or by `/close-out` in this session.
