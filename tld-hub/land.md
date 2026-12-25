# Mode `land`

Lands the lanes' PRs, one open at a time, and merges each on green.

**One open PR at a time.** Main requires branches to be up to date, so a second PR opened while the first is in CI pays for a run it throws away. `queue.md` orders the waiting work: blockers first, then whatever is ready. A lane briefed by `refill` commits and holds; when the open PR merges, `land` tells the next lane to go, and the lane does the round itself: merge `origin/main`, take the next version above main's, run its checks, push once, open the PR. A lane whose goal lands its own PRs (a `/tld-goal-handoff` Story mark) is in the queue too; when two such PRs are open at once, flag it and say which one should wait.

**The method check comes before any merge, and before auto-merge goes on.** For every ticket the PR carries (its title, branch and commits), run `scan.py --method <transcript> <KEY>` on the owning lane's transcript. Each ticket needs a `tld-full-auto` call, or a `tld-docs` call when its commits change only words. A ticket with neither passes once the lane has run both `/tld-audit <KEY>` and `/tld-run-test <KEY>` on it (coverage of every AC, missing tests written) and both came back clean on the PR's head commit: a fix or a test those runs added is pushed first. `scan.py` shows only that a run started: read the lane's report after it. A run still going, a failed test, or an audit finding that blocks is not a pass.

**Merge words** are the user's own words that say merge: "merge on green" for the whole wave, or "merge 12" for one PR. A bare number counts when the option it picks says merge and says what it covers: one PR by its number, or the whole wave (`Merge on green until 22:00`). Record the words in `state.json` with the time, and for a number the option's text too. Words for one PR cover that PR only. All merge words end at the stop time.

**Green** means every required check from the config reads SUCCESS on the PR's head commit, `mergeable` is MERGEABLE and `mergeStateStatus` is CLEAN. A required check missing from the PR is not green, and neither is "cannot tell".

**Frozen** means the freeze time has passed, or the user froze merges with no time. A freeze ends only when the user lifts it ("lift the freeze"); the earlier merge words then count again. "Merge 12" typed while the queue is frozen merges that one PR, and the freeze stays on for the rest.

Before the table: when auto-merge is on and the PR does not meet every condition of the row that sets it, take it off (`gh pr merge <n> --disable-auto`). Then the first row that fits decides:

| PR state | The hub does |
|---|---|
| The hub has stopped at the deadline and the user has not named this PR since | Nothing. The final report lists it. |
| Conflicting, or a red check | Send it back to the lane that owns it. A conflict in `VERSION` or a changelog is the lane's work too. |
| A ticket fails the method check, green or not | Do not merge. Tell the lane to run `/tld-audit <KEY>` and `/tld-run-test <KEY>` and to commit and push what they change, then re-run `scan.py` on the lane from its size when you sent that, until it replies or starts one of the two runs (a few minutes at most). When it does neither, or its turn ends without both runs clean, flag it for the user. If merge words are missing too, ask for them in the same post. |
| Behind main, no conflict | `gh pr update-branch <n>` (a GitHub button, so it is the hub's), then wait for CI. |
| Not green yet, config auto-merge `on`, method check passed, user's merge words recorded, no merge freeze set, hub not stopped | Set auto-merge: the config's merge command with `--auto` added. With a freeze set, leave it off, because GitHub does not know about the freeze: the hub merges on green itself. When a later push adds a ticket, check that ticket too. |
| Not green yet, method check passed, no merge words from the user | Leave auto-merge off and ask for the words in this tick's post, as option 1. No notification yet: that comes if it turns green without them. |
| Not green yet, method check passed, user's merge words recorded, and auto-merge has to stay off (config `off`, a freeze, or the hub has stopped) | Wait. The watcher wakes the hub when the PR turns green. |
| Green, method check passed, user's merge words recorded, queue not frozen (or the user named this PR while it was frozen) | Run the config's merge command, then confirm `MERGED` with `gh pr view`. Only then move each ticket to Done, update `queue.md`, and give the next lane its go. After the stop, no lane gets its go: the post says which one still waits. |
| Green but cannot merge (no merge words from the user, the permission system refuses the merge or the auto-merge call, a rule needs the user's word, the queue is frozen) | Send a PushNotification in this same turn: what is blocked, the exact words that unblock it (for example `say "merge 289"`, `say "lift the freeze"` for a frozen queue, or an allow rule for the refused tool), and what waits behind it. Then keep everything else moving. Never route around a refusal with another command, and never make "merge it?" the closing question instead of the notification. |

**A PR the user names after the stop** ("merge 12") goes through the same rows, that PR only. When it cannot merge in this turn, run the watcher with `--once`, start it again, and leave `stopped` as it is. Stop it when the PR has merged, or when only the user can unblock it.

A PR that GitHub merged by itself (auto-merge) gets the same steps after the merge: confirm `MERGED`, tickets to Done, `queue.md`, the next lane's go.

The CI label, when the config names one, goes on the open PR only, and comes off before a fix push. Merged to the default branch means **not deployed**, in those words.
