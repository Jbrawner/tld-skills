# Mode `refill`

Gives an emptied lane its next work in the same turn, so no lane sits idle while questions wait.

1. **Build or refresh `ready.md`**: open tickets in the campaign's project, ordered by the current week plan when one exists (`docs/plans/weeks/`), else by Jira priority. A ticket is ready only when it is decision-free: no `needs-decision` label, no `[Unconfirmed]` title, no open questions in its description, and nothing on pricing, billing, sign-in, credentials or production. A ticket that needs a migration or a few files outside its list is still ready: the lane widens it and says so in a comment.
2. **Pick check** before handing out a ticket: `git fetch -q && git log --all --oneline --grep "<KEY>\b"` finds nothing, and Jira does not show it In Progress or later. Lanes that pick for themselves build the same ticket twice.
3. **Group** the tickets per lane, keeping tickets that share files in one lane.
4. **Send the brief** with SendMessage to the lane's full id. The brief carries, in these words where the lane's goal lacks them:
   - Run `/tld-full-auto <KEY>` as one Skill call per ticket. Never build a ticket by hand.
   - Mark each ticket In Progress when you pick it.
   - Commit and hold. Push and open the PR only when the hub says go; then merge `origin/main`, take the next version, push once and open the PR.
   - End your turn between groups, so the hub's messages reach you.
   - Wait on a background suite by its PID (`while kill -0 <pid>`), never a `ps | grep` loop.
   - The paid-call budget from the config, in its words.
   - The stack this lane uses, from the stack ledger.
5. **Decisions go to the user.** A ticket that needs a decision is not refilled: it becomes a row in the post, its own question. Skipping or parking work is a decision too: SKILL.md, Output, says how to ask.
