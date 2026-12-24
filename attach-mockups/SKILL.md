---
name: attach-mockups
description: |
  Attach a feature's mockup pictures to its Jira tickets: each ticket gets the PNGs its description
  names, uploaded to the ticket's Google Drive folder and linked under its Attachments → Weblinks,
  not stored in Jira. Run it right after the tickets are created, in the same session; it reads the
  Epic and the mockup folder from the conversation. Builds the list, dry-runs it and runs the real
  upload itself, through gcloud or, with no sign-in, through the Google Drive connector. Jira only. Use when the user says "attach the mockups", "add the pictures to the
  tickets".
---

# Attach mockups

A feature designed on a canvas ends with a folder of mockup PNGs and a set of Jira tickets
whose descriptions name the PNGs each one needs. This skill puts the pictures on the tickets.
Jira's file storage is nearly full, so the files go to Google Drive instead: the bundled script
uploads each one to its ticket's folder, `Jira attachments / <Jira site> / <PROJECT> / <issue
id>--<KEY>`, and adds a link to it under the ticket's Attachments → Weblinks. Nothing goes into
Jira's own file storage. The script takes any file, not only mockups: a list line can name a PDF,
a CSV or a recording as well as a PNG, and each keeps its real type in Drive. It signs in to
Google through the Google Cloud CLI when that is signed in, and to Jira with the user's own API
token from the Keychain. When gcloud cannot reach Drive (its sign-in ends within a day), you
upload through the Google Drive connector instead, and nobody signs in to anything.

The skill is built to run in the session that just created the tickets: that conversation
already holds the Epic and the folder, so the user types `/attach-mockups` and nothing else.

## Rules

- **You run the whole upload: the list, the dry run and the real upload.** The script does its
  own sign-in. Never read, print or ask for the Atlassian API token or a Google token.
- **Never ask the user to sign in to Google.** When the real upload ends with exit code 3, gcloud
  cannot reach Drive: upload through the Google Drive connector (§ "Upload through the Drive
  connector"). Only a missing Jira token in the Keychain needs the user, once per Mac.
- **A ticket gets exactly the pictures its description names.** A ticket that names none gets
  nothing. One exception: an Epic whose description names no picture gets the folder's 01
  picture, the overview board. Never pick a picture for a ticket by judgment.
- **Report a missing file or an unused picture; never invent a match.**

## One-time setup

Once on each Mac: an Atlassian API token saved in the macOS Keychain. Run the script once in a
terminal tab with no `</dev/null`; it asks for the token and offers to save it. Nothing else is
needed: gcloud is used when it happens to be signed in as contact@2ndfoundry.com, and the Google
Drive connector covers every other run.

Every real run checks gcloud's Google sign-in before it sends anything. Not signed in, no Drive
access, or another Google account stops the run with exit code 3, before anything is sent.

## 1. Find the Epic and the folder

Take each value from the first place that has it:

1. **Arguments:** `/attach-mockups <EPIC-KEY> <folder>`, either or both.
2. **This conversation:** the Epic created for the feature, and the folder its mockup PNGs were
   exported to (the folder the tickets' Attach lines point at).
3. **Neither:** ask for whichever is missing with AskUserQuestion. Never guess from the newest
   folder or the newest Epic.

If `.tld/campaign.md` exists and names a tracker other than Jira, stop and output:
"`/attach-mockups` is Jira only. See LIMITATIONS.md."

## 2. Build the list

```bash
bash ~/.claude/skills/attach-mockups/build-list.sh <EPIC-KEY> "<folder>"
```

It reads the Epic, its Stories and their Sub-tasks from Jira through `acli` in one paginated
search, writes `<folder>/jira-attachments.tsv`, and prints the report. It sends nothing. When it
stops (acli not signed in, the key is not an Epic, the Epic has no tickets yet), relay its message
and end.

## 3. Dry run

```bash
bash ~/.claude/skills/attach-mockups/attach-mockups.sh "<folder>/jira-attachments.tsv" --dry-run
```

Its first line must give the same attachment and ticket counts as the report's Totals line.
If they differ, stop and say so. Under each ticket it prints the Drive folder its files will go to.

## 4. Real upload

```bash
JIRA_SITE=<site> JIRA_EMAIL=<email> bash ~/.claude/skills/attach-mockups/attach-mockups.sh "<folder>/jira-attachments.tsv" </dev/null
```

Take the site and email from `acli jira auth status`. Its last line must read `0 failed`; a
`FAILED (500)` line is a temporary error on Jira's side, so run it again. Exit code 3: do the
upload through the Drive connector, below. If Jira refuses the sign-in, the script deletes the
saved token; ask the user to run it once in a terminal tab with a new token made at
https://id.atlassian.com/manage-profile/security/api-tokens with plain "Create API token", not
"Create API token with scopes".

## Upload through the Drive connector

The route with no Google sign-in. It needs the Google Drive connector (its `search_files` and
`create_file` tools) and the Jira token in the Keychain. Run it whenever the real upload ends with
exit code 3.

1. **Plan.** Stage the files in your scratchpad: the connector cannot read a file inside a
   repo's `.git` folder, which is where ticket pictures live.
   ```bash
   JIRA_SITE=<site> JIRA_EMAIL=<email> bash ~/.claude/skills/attach-mockups/attach-mockups.sh <list.tsv> --plan <scratchpad>/attach </dev/null
   ```
   `<scratchpad>/attach/plan.tsv` gets one line per file: key, issue id, Drive folder path,
   file name, staged path, size, SHA-256, MIME type. The output also prints the id of the
   "Jira attachments" root folder.
2. **Folders.** Walk each folder path from the root, one name at a time (site, project,
   `<issue id>--<KEY>`): `search_files` with `parentId = '<parent id>' and title = '<name>'` and
   `mimeType = 'application/vnd.google-apps.folder'`. Reuse the folder when there is one; more
   than one is a stop: report it. Create a missing one with `create_file`, `contentMimeType`
   `application/vnd.google-apps.folder` and that `parentId`.
3. **Files.** In each ticket's folder, `search_files` for the file name first. Same name and the
   plan's size: it is already there, so use its id. Same name, other size: upload it as
   `name--<first 12 of its SHA-256>.ext`. Otherwise `create_file` with `title` = the file name,
   `parentId` = the ticket's folder, `contentMimeType` = the plan's MIME type,
   `disableConversionToGoogleType: true`, and `base64Content` =
   `sha256:<SHA-256>:<staged path>`, a file reference the app fills in. The reply's `fileSize`
   must equal the plan's size.
4. **Links.** Write `<scratchpad>/attach/drive.tsv`, one line per file: key, a tab, the Drive
   file id, a tab, the file name used in Drive. Then:
   ```bash
   JIRA_SITE=<site> JIRA_EMAIL=<email> bash ~/.claude/skills/attach-mockups/attach-mockups.sh --links <scratchpad>/attach/drive.tsv </dev/null
   ```
   It adds each Weblink in the same form as a full run, skips a link already there and reads
   each new one back. Its last line must read `0 failed`.

Files uploaded this way belong to the Google account the connector is signed in to, inside the
shared "Jira attachments" folder, and take that folder's sharing.

## 5. Report

Print, in this order:

1. The report's `Epic:` and `Folder:` lines, so a wrong pick shows first.
2. The report's table (Ticket | Pictures | Count), as printed.
3. The Totals line, then the three lists under it (gets nothing, missing, unused), each as printed.
4. The upload's `Done:` line, and which route it took (gcloud or the Drive connector).

## 6. Check three tickets

Check three tickets from the
list: the Epic, the ticket with the most pictures, and the last ticket in the list. `acli` does
not list Weblinks, so read each one's links with the Atlassian MCP's
`listJiraIssueRemoteIssueLinks` (through `executeRead`, cloudId = the Jira site). Each file's link carries the file name
as its title and a `https://drive.google.com/file/d/<id>/view` address. A file whose name Drive
already held with other content is linked under `name--<first 12 of its SHA-256>.ext`.

Compare against that ticket's lines in the list: every listed picture has a link, none is linked
twice. Then confirm none of them landed in Jira's own file list:

```bash
acli jira workitem view <KEY> --fields attachment --json | jq -r '.fields.attachment[]?.filename'
```

Report once, as a table:

| Ticket | In the list | Weblinks | In Jira's files | Match |
|---|---|---|---|---|

A mismatch names the missing or doubled file. Then stop.
