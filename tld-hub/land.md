# Mode `land`

Lands the lanes' PRs, one open at a time, and merges each on green.

**One open PR at a time.** Main requires branches to be up to date, so a second PR opened while the first is in CI pays for a run it throws away. `queue.md` orders the waiting work: blockers first, then whatever is ready. A lane briefed by `refill` commits and holds; when the open PR merges, `land` tells the next lane to go, and the lane does the round itself: merge `origin/main`, take the next version above main's, run its checks, push once, open the PR. A lane whose goal lands its own PRs (a `/tld-goal-handoff` Story mark) is in the queue too; when two such PRs are open at once, flag it and say which one should wait.

**Before any merge, the method check.** For every ticket the PR carries (its title, branch and commits), run `scan.py --method <transcript> <KEY>` on the owning lane's transcript. Each ticket needs a `tld-full-auto` call, or a `tld-docs` call when its commits change only words. A ticket with neither is not merged: tell the lane to run `/tld-audit <KEY>` and `/tld-run-test <KEY>` (coverage of every AC, missing tests written) and wait for that.

**Green** means every required check from the config reads SUCCESS on the PR's head commit, `mergeable` is MERGEABLE and `mergeStateStatus` is CLEAN. A required check missing from the PR is not green, and neither is "cannot tell".

| PR state | The hub does |
|---|---|
| Open, auto-merge `on` | Set auto-merge (squash) on it as soon as it is the open PR. |
| Green, method check passed, user's merge words recorded | Run the config's merge command, then confirm `MERGED` with `gh pr view`. Only then move each ticket to Done, update `queue.md`, and give the next lane its go. |
| Green, no merge words from the user | Stop and ask in one line; notify if the user is away. |
| Behind main, no conflict | `gh pr update-branch <n>` (a GitHub button, so it is the hub's), then wait for CI. |
| Conflicting, or a red check | Send it back to the lane that owns it. A conflict in `VERSION` or a changelog is the lane's work too. |
| Green but cannot merge (the permission system refuses the merge or the auto-merge call, a rule needs the user's word, the queue is frozen) | Send a PushNotification in this same turn: what is blocked, the exact words that unblock it (for example `say "merge 289"`, or an allow rule for the refused tool), and what waits behind it. Then keep everything else moving. Never route around a refusal with another command, and never make "merge it?" the closing question instead of the notification. |

The CI label, when the config names one, goes on the open PR only, and comes off before a fix push. Merged to the default branch means **not deployed**, in those words.
