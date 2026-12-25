# Ticket pictures

Matt's bot builds the team presentation from the pictures on each ticket. A ticket that changes something visible gets a before screenshot, an after screenshot and a storyboard, and all three go to the ticket.

| When | Who takes them | Where the steps are |
|---|---|---|
| Before any code changes | `/tld-setup` step 7a | Before pictures, below |
| At the verified checkpoint, before the commit | `/tld-full-auto` step 6 | At full-auto's checkpoint, below |
| Right after the commit, for a ticket full-auto did not build | `/tld-commit` step 6a or `/tld-pr` | `/tld-commit` step 6a |

## Before pictures

Part 1, "Is it a visible change?", is in `/tld-setup` step 7a. These parts run only when the answer is yes.

**2. The pictures folder.** `$(git rev-parse --git-common-dir)/ticket-pictures/<KEY>/`. It sits inside git, so nothing in it is ever committed, and every worktree of the repo shares it, so the later steps find it wherever they run. If it already holds this ticket's before pictures (a resumed ticket), keep them, take none, and go on to `/tld-setup` step 8.

**3. The old code must still be in place.** If any file the ticket lists already has uncommitted changes (`git status --porcelain -uall`), the running app no longer shows the old behavior. Take no picture and say so in the output: a before picture taken now would not be genuine.

**4. Which screens.** One screenshot per screen the ticket changes, read from its description, AC and files (the page a changed file renders, the screen an AC names); usually one. Give each screen a slug, lowercase words joined by hyphens that name the screen or feature, such as `reagent-search`. The slug is fixed here: the after screenshot and the storyboard reuse it. Write one line per screen to `screens.tsv` in the pictures folder: the slug, a tab, and the page path, such as `/inventory/search`, so the after screenshot is taken on the same page.

**5. The running app.** Every command in part 6 runs through `python3 ~/.claude/skills/storyboard/with-app.py <folder> -- <command>`, from the top of this worktree; `<folder>` is the campaign folder the ticket touches, and the command finds the app's address in `$APP_URL`. The script uses the app this worktree already runs and leaves it running. When none runs, it starts the worktree's own `.claude/launch.json` configuration on a free port and stops it when the command ends, so no dev server has to be up and the user's own servers are never touched. It refuses an app whose database is not on this machine. Run it with the same lane environment prefix the test commands use, when this worktree's lane has one. Give the call a 10-minute timeout: a first start can take a few minutes. Never start a dev server any other way. When the script stops with a message, take no pictures and put that message in the output; never skip this silently.

**6. Take the pictures** with the product repo's own Playwright (`node_modules/.bin/playwright` at the top or in the folder the ticket touches), at 1440 × 900, every screen in one call so the app starts once:

```bash
P="$(git rev-parse --git-common-dir)/ticket-pictures/<KEY>"; mkdir -p "$P"
python3 ~/.claude/skills/storyboard/with-app.py <folder> -- bash -c '
<folder>/node_modules/.bin/playwright screenshot --viewport-size "1440, 900" --wait-for-timeout 3000 "$APP_URL<page path>" "$0/<KEY>-before-<slug>-1440.png"
' "$P"
```

A screen that needs a signed-in user is captured with the sign-in file `e2e/.auth/pictures.json` inside the folder whose Playwright takes the picture (lab-inventory: `frontend/e2e/.auth/pictures.json`), added to the screenshot command as `--load-storage <folder>/e2e/.auth/pictures.json`. That folder's own `pictures:sign-in` script saves the file, signed in as the project's seeded local test user, so the skill never types a password:

| What you find | What to do |
|---|---|
| The screen needs a signed-in user | Run the script every time, in that folder, inside the same `with-app.py` call and before the screenshots: `(cd <folder> && npm run pictures:sign-in -- "$APP_URL") &&`. A saved sign-in works only on the address it was made on, and an app started for the pictures gets a new port each time. |
| The folder's `package.json` has no `pictures:sign-in` script | Take no picture of that screen. Say in the output that the project needs a `pictures:sign-in` script in `<folder>/package.json` that saves `e2e/.auth/pictures.json`. |
| The picture still shows the sign-in page after the script ran | Delete it and report it, with the script's last lines of output. |

With no Playwright in the repo, take none and say why. Then open each PNG and look at it: it must be 1440 × 900 and show the named screen, not an error page or a sign-in form. A picture that shows anything else is deleted and reported, never kept.

Every picture is real app pixels from the running app; never a mockup, a drawing or an edited image.

## At full-auto's checkpoint

A `/goal` run or a hub lane lands each ticket with its own commit step and never calls `/tld-commit` or `/tld-pr`, so full-auto, the one step every path runs, takes the after pictures at its checkpoint. Only a clean checkpoint takes them: pictures from a stopped run would show code that did not pass.

Follow `/tld-commit` step 6a parts 1 to 5: the visible-change test, the pictures folder and its `screens.tsv`, the after screenshots, the storyboard for each screen that has a before picture, and the upload. These parts differ here:

| Part | At full-auto's checkpoint |
|---|---|
| After screenshot | Named `<KEY>-after-<slug>-1440.png`. The code is verified but not committed, so the name carries no commit. |
| Storyboard | `after_commit` is left out, so the picture reads "After: verified change". `before_commit` is the parent of the ticket's first commit when it has one (found the way `/tld-commit` step 6a part 4 finds it), otherwise `git rev-parse --short HEAD`: with nothing of the ticket committed yet, HEAD is the code the before picture shows. |
| A later clean run of the same ticket | Replaces the after screenshots and storyboards, so they show the latest verified code. Before pictures are never replaced. Part 2's "Already taken by `/tld-full-auto`?" check is for `/tld-commit` and `/tld-pr`; it does not apply here. |
| Upload | The real upload runs here, with nobody asked: a `/goal` run or a hub lane has no later step that would do it. A later clean run whose pictures changed adds them next to the earlier ones. |

Missing pictures never stop the run. A ticket with no visible change, an app that would not start, or a screen with no before picture gets none for that case, and the report's Pictures row says why. No dev server running is never a reason: `with-app.py` starts the app and stops it again.
