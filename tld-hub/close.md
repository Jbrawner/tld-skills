# Mode `close`

Ends the wave. Run it when the tick routes here or the user says close.

**On a deadline, run only the stop steps, 1 and 7.** The lanes, their worktrees and their open work stay as they are.

1. **Stop the watcher** (TaskStop with the task id in `state.json`, when it still runs), and delete any heartbeat an older run left (CronList, CronDelete). On a deadline, also:
   - Take auto-merge off the open PR when it is on (`gh pr merge <n> --disable-auto`), then read the PR again with `gh pr view`. If it has merged in the meantime, do the steps after a merge from `land.md` for it (no lane gets its go). If auto-merge is still on, the notification says this PR can still merge by itself.
   - Do those same steps for any other PR that merged since the last tick and whose tickets are not Done.
   - In `state.json`, write the time to `stopped`, and move the merge words to `notes.md`, marked as ended.
2. **Sort every lane and side session.** A session is finished when all four hold: its PRs have merged; it has no uncommitted files; its branch adds nothing to main (`git merge-tree --write-tree origin/main HEAD` equals main's tree, or differs only in older changelog or `VERSION` text); it holds no parked branch, open PR or unfinished task. Anything else has open work.
3. **Hand on open work** to a session that stays open: a lane that is still working, or a new session. Send it with SendMessage, quoting the user's words that started or shaped that work, and naming the branch, the PR and what is left. Never leave open work in a session about to be archived.
4. **Leftover files.** For each untracked file in a finished lane's worktree: what the code needs goes into the repo (the lane commits it), what a ticket needs goes onto the ticket, the rest is dropped with the worktree. Check the repo and the tracker first; a file already there needs nothing. Never copy leftovers to a side folder.
5. **Archive** each finished lane and its finished side sessions, one `archive_session` call per full id, with a reason naming what finished. The app's hook adds a `session` label to the call, so the first call usually comes back refused, quoting an input that holds that label. That refusal is expected and not an error: issue the call again with exactly the input the refusal quotes. A second refusal is real: report it.
6. **Run `/close-out all`**, which sweeps every other session and frees the stacks the archived worktrees held.
7. **Notify** with the outcome, then print the final report. It lists every PR still waiting, with what it needs and the exact words that merge it (`merge 12`), and every held commit, which needs the hub started again (`start the hub again until 22:00`). Its last line, above the What's next block:
   - Nothing is open: the hub archives itself from the sidebar, or by `/close-out` in this session.
   - Something is open: keep this session, because it is the one that merges a listed PR, or starts again, when you say the words.
