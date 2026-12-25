# The full post

The full post opens with a single horizontal rule and a time heading, and nothing else in the post uses a rule. Sections inside the post get bold labels.

```
---

**HH:MM: hub**

| Lane | Now | Done this wave | Left | Last activity |
|---|---|---|---|---|
| Web lane | Unit 5, PR #N, waiting on CI | 4 PRs merged (#a, #b, #c, #d), 25 tickets Done | 4 tickets | 9 min ago |
| Cost lane | Holding a commit, second in the queue | 3 PRs merged | 1 PR to land | 2 min ago |
| Lists lane | Refilled with 3 tickets at HH:MM | 2 PRs merged | 3 tickets | just now |

**Queue:** #N open (auto-merge on) → Cost lane → Lists lane

{All clear: one line, "HH:MM: N lanes OK", plus anything that merged, "merged, not deployed"}

**Flags** (only new or changed ones)

| Lane | Flag | Evidence | What the hub did or you should do |
|---|---|---|---|

**Asks waiting for you** (one row per ticket, one table per group, only the groups that have rows)

**Rule (n)**

| Ticket | Do | Note |
|---|---|---|

**Give input (n)**

| Item | Do | Note |
|---|---|---|

**Glance (n)**

| Item | Note |
|---|---|

{the What's next block below}
```

- The lane table in a full post has every lane; what changed since the last post goes in the Now cell. On a short tick, fill the row of a lane this tick did not read from `queue.md` and `notes.md`, with "not read this tick" under Last activity.
- When the tick has its own step for the user (answer an ask here and the hub relays it, say the words that unblock a merge), put it first in the What's next block as option 1, marked Recommended, and renumber the standard options after it. An option for a merge names the PR and says merge (`Merge PR 12 once SHOP-12 passes its audit`), so the user's bare number is their merge words for that PR. An option for the whole wave says so and says until when (`Merge on green until 22:00`), and its number counts the same way. When both are on offer, the one PR comes first. Write the option's number and text to `notes.md` when you print it, so the number keeps its meaning after a compaction. When the user picks it, record it and run `land`.
- After the hub has stopped, the third standard option reads: Nothing — the hub stays stopped until you write here.

## What's next

---

**What's next?**

> **1.** `/tld-hub tick` — run one full pass now
>    Best for: you just came back and want the current state

> **2.** `/tld-hub close` — hand on open work, archive finished lanes and run /close-out all
>    Best for: the wave is done

> **3.** Nothing — the watcher wakes the hub when something changes
>    Best for: the lanes are healthy and you are stepping away

Type **1**, **2**, or **3** to proceed.

**HARD STOP: After outputting the above, you are DONE. Do NOT invoke any other skill. Wait for the user to pick an option or type a command.**
