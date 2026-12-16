# Storyboard

One picture per visible change: the before and after screenshots side by side, with the words around them, laid out like Matt's LAB-3169 example (Drive file `12zOjl565d6YoY8GRTr5y-81NkbczL1AY`). It is saved as `<KEY>-storyboard-<slug>.png` and uploaded with the before and after screenshots through `/attach-mockups`.

## Render one

Run it from the product repo, so it uses that repo's own Playwright:

```bash
bash ~/.claude/skills/storyboard/render.sh <values.json> [<output folder>]
```

| Part | What it does |
|---|---|
| Playwright | The first `node_modules/.bin/playwright` found at the repo's top or one folder down (`frontend/`, `landing/` and the like). Set `PLAYWRIGHT=/path/to/playwright` to use another. |
| Output | `<KEY>-storyboard-<slug>.png`, 1600 px wide and as tall as the content, in the output folder. The folder defaults to the values file's folder. |
| Needs | python3, node, and that Playwright's Chromium (`npx playwright install chromium` if it is missing). |

The script stops with a plain message when a field is missing, a key or slug is malformed, a screenshot file is missing, or a screenshot is not a 1440 × 900 PNG.

## The values file

A JSON file next to the screenshots. Screenshot paths are read relative to it.

| Field | What goes there |
|---|---|
| `key` | The ticket key, such as `LAB-123`. |
| `title` | The ticket title. |
| `slug` | Lowercase words joined by hyphens, the same one every file name of the ticket uses, such as `reagent-search`. |
| `before_commit` | The short commit the before screenshot was taken on. |
| `after_commit` | Optional. The short commit the after screenshot was taken on, when it was taken after the ticket's commit. Leave it out or `""` when the after screenshot was taken on the verified change, before its commit: the picture then reads "After: verified change". |
| `pr` | The PR number, when there is one. Leave it out or `""` when there is none. |
| `before.image` | The before screenshot: `<KEY>-before-<slug>-1440.png`. |
| `before.heading` | A few words after "Before:" saying what the screen shows. |
| `before.caption` | One or two sentences under the screenshot. |
| `after.image` | The after screenshot: `<KEY>-after-<slug>-1440.png`, or `<KEY>-after-<slug>-1440-<short commit>.png` when it was taken after a commit. |
| `after.heading` | A few words after "After:". |
| `after.caption` | One or two sentences under the screenshot. |
| `unchanged` | What stayed the same. |
| `sources` | A list of references: the files, routes or tickets the change touches. |

## What the picture always shows

| Part | Where it comes from |
|---|---|
| Ticket key and title | `key`, `title` |
| The before commit, the after commit or "verified change" when there is none, and the PR when there is one | `before_commit`, `after_commit`, `pr` |
| Before and After panels, each with a heading, the screenshot, a caption and the commit it shows, or "the verified change" for an after screenshot with no commit | `before`, `after` and the commits |
| What stayed the same | `unchanged` |
| Sources | `sources` |
| The line saying the screenshots are genuine and every label sits outside the app | The template itself, so no values file can drop it |

Screenshots are genuine app pixels at 1440 × 900, taken with Playwright on the running app, never a mockup or a drawing. Headings, captions and notes sit around each screenshot; nothing is drawn on top of one.

## The app for the screenshots

`with-app.py` runs a command against this worktree's app and gives it the address in `APP_URL`. Run it from inside the product repo:

```bash
python3 ~/.claude/skills/storyboard/with-app.py <folder> [--config <name>] -- <command> [args...]
```

| Case | What it does |
|---|---|
| This worktree already runs the app | Uses it and leaves it running |
| It does not | Starts the `.claude/launch.json` configuration that names `<folder>` on a free port (`PORT`), without a portless name, and stops it when the command ends, fails or is interrupted |
| A helper the start script shares between worktrees (footballtactics-ai's local proxy) | Left running, since other worktrees may be using it |
| A Supabase, database or Postgres URL in the app's settings is not on this machine | Starts nothing and says which setting |
| The app does not answer within 4 minutes | Stops it and prints its last lines |

Its exit code is the command's own.

## The sample

`sample/` holds one complete input: `storyboard.json`, the demo page `demo-page.html`, and two screenshots of it. Render it into a scratch folder, with any repo's Playwright:

```bash
PLAYWRIGHT=~/Code/lab-inventory/frontend/node_modules/.bin/playwright bash storyboard/render.sh storyboard/sample/storyboard.json /tmp/storyboard-sample
```

The two screenshots are real captures of the demo page at 1440 × 900, taken from this repo's root with:

```bash
playwright screenshot --viewport-size "1440, 900" "file://$PWD/storyboard/sample/demo-page.html" storyboard/sample/DEMO-1-before-demo-search-1440.png
```

```bash
playwright screenshot --viewport-size "1440, 900" "file://$PWD/storyboard/sample/demo-page.html?after" storyboard/sample/DEMO-1-after-demo-search-1440-sample-after.png
```

The demo page is not a real ticket, so its commits read `sample-before` and `sample-after`.
