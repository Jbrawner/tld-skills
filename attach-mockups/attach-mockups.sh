#!/bin/bash
# Put a ticket's files in Google Drive and link each one on the Jira ticket, one list per feature.
#
#   bash attach-mockups.sh <list.tsv>            upload every file the list names
#   bash attach-mockups.sh <list.tsv> --dry-run  show each file and its Drive folder, send nothing
#
# Each line of the list is: TICKET-KEY <tab> /full/path/to/file
# build-list.sh writes it. Each file goes to the ticket's Drive folder and gets a link under
# the ticket's Attachments → Weblinks; nothing goes into Jira's own file storage. A file
# already in the folder, or a link already on the ticket, is skipped, so the script is safe
# to run twice.
#
# The Jira site comes from JIRA_SITE, for example JIRA_SITE=https://your-team.atlassian.net.
#
# Sign-in: your own Atlassian email (JIRA_EMAIL, or asked) and API token (create one at
# https://id.atlassian.com/manage-profile/security/api-tokens). The token is read from
# JIRA_API_TOKEN if set, otherwise from your macOS Keychain item "jira-attach-mockups",
# otherwise you are asked for it (hidden) and offered a Keychain save for next time.
# The token never leaves this machine except to Jira.
#
# Google sign-in: each run gets a fresh Drive token for contact@2ndfoundry.com from the
# Google Cloud CLI (sign in once beforehand with
# gcloud auth login contact@2ndfoundry.com --enable-gdrive-access) and checks that Drive
# answers as that account before anything is sent. The token stays in memory: it is never
# printed, never saved, and reaches curl through a pipe rather than its command line.

set -u
KEYCHAIN_ITEM="jira-attach-mockups"
GOOGLE_ACCOUNT="contact@2ndfoundry.com"
GOOGLE_LOGIN="gcloud auth login $GOOGLE_ACCOUNT --enable-gdrive-access"
# Files go where Matt's migration put every earlier Jira file:
# Jira attachments / <Jira site> / <PROJECT> / <issue id>--<KEY> /
DRIVE_ROOT="1XTJkK8gMmNsatLSfulvpgNwxR9VPuxv_"
DRIVE_ROOT_NAME="Jira attachments"
DRIVE="https://www.googleapis.com/drive/v3"
FOLDER_TYPE="application/vnd.google-apps.folder"
REPLY_FILE="$(mktemp)"
HEAD_FILE="$(mktemp)"
trap 'rm -f "$REPLY_FILE" "$HEAD_FILE"' EXIT

LIST="${1:-}"
DRY_RUN="no"
[ "${2:-}" = "--dry-run" ] && DRY_RUN="yes"

if [ -z "$LIST" ] || [ ! -f "$LIST" ]; then
  echo "Usage: bash attach-mockups.sh <list.tsv> [--dry-run]"
  exit 2
fi

# Check every file exists before sending anything.
missing=0
while IFS=$'\t' read -r key file; do
  [ -z "$key" ] && continue
  if [ ! -f "$file" ]; then
    echo "Missing file for $key: $file"
    missing=$((missing + 1))
  fi
done < "$LIST"
if [ "$missing" -gt 0 ]; then
  echo "$missing file(s) missing. Nothing was sent."
  exit 1
fi

if [ "$DRY_RUN" = "yes" ]; then
  echo "Dry run: $(grep -c . "$LIST") attachment(s) across $(cut -f1 "$LIST" | sort -u | grep -c .) ticket(s)."
  # The target folder needs each ticket's issue id. The dry run reads it from acli, which the
  # skill already needs to build the list, so it asks for no token; without acli it says <issue id>.
  site_host="${JIRA_SITE:-}"
  [ -z "$site_host" ] && site_host="$(acli jira auth status 2>/dev/null </dev/null | sed -n 's/^ *Site: *//p' | head -n 1)"
  site_host="${site_host#https://}"
  site_host="${site_host%/}"
  cut -f1 "$LIST" | sort -u | while read -r key; do
    issue_id="$(acli jira workitem view "$key" --fields summary --json 2>/dev/null </dev/null | jq -r '.id // empty' 2>/dev/null)"
    echo "  $key: $(grep "^$key	" "$LIST" | cut -f2 | xargs -I{} basename {} | tr '\n' ' ')"
    echo "    to Drive: $DRIVE_ROOT_NAME / ${site_host:-<Jira site>} / ${key%-*} / ${issue_id:-<issue id>}--$key /"
  done
  exit 0
fi

# Google sign-in, before Jira and before any upload. The token is fetched with HTTP logging
# forced off and gcloud's own messages dropped, so nothing it prints can carry the token.
if ! command -v gcloud >/dev/null 2>&1; then
  echo "The Google Cloud CLI (gcloud) is not installed. Nothing was sent."
  echo "Install it (brew install --cask google-cloud-sdk), then run: $GOOGLE_LOGIN"
  exit 1
fi
GOOGLE_TOKEN="$(CLOUDSDK_CORE_LOG_HTTP=false gcloud auth print-access-token "$GOOGLE_ACCOUNT" 2>/dev/null)"
if [ -z "$GOOGLE_TOKEN" ]; then
  echo "Google is not signed in as $GOOGLE_ACCOUNT. Nothing was sent."
  echo "Run: $GOOGLE_LOGIN"
  exit 1
fi
# Every Drive call hands curl the token through a pipe.
gcurl_once() {
  curl -s -H @<(printf 'Authorization: Bearer %s\n' "$GOOGLE_TOKEN") "$@"
}
# gcurl is for calls that save the reply in REPLY_FILE and print the status code. gcloud's
# sign-in shares one per-minute Drive limit with other gcloud users, so a call can be turned
# away through no fault of this run. Drive did nothing with such a call, so it is safe to send
# again after a wait. Any other answer is returned at once.
drive_is_busy() {
  [ "$1" = "429" ] || { [ "$1" = "403" ] && grep -qE '"(userR|r)ateLimitExceeded"' "$REPLY_FILE"; }
}
gcurl() {
  local code wait
  for wait in ${DRIVE_WAITS:-10 20 40 60 60} last; do
    code="$(gcurl_once "$@")"
    { [ "$wait" != "last" ] && drive_is_busy "$code"; } || break
    echo "  Google Drive is busy. Trying again in $wait seconds." >&2
    sleep "$wait"
  done
  printf '%s' "$code"
}
code="$(gcurl -o "$REPLY_FILE" -w '%{http_code}' "https://www.googleapis.com/drive/v3/about?fields=user(emailAddress)")"
drive_email="$(jq -r '.user.emailAddress // empty' < "$REPLY_FILE" 2>/dev/null | tr '[:upper:]' '[:lower:]')"
if drive_is_busy "$code"; then
  echo "Google Drive is still busy (its per-minute limit). The sign-in is fine. Nothing was sent."
  echo "Run the same command again in a few minutes."
  exit 1
fi
if [ "$code" != "200" ] || [ -z "$drive_email" ]; then
  echo "Google Drive refused the sign-in for $GOOGLE_ACCOUNT ($code). Nothing was sent."
  echo "Sign in again with Drive access: $GOOGLE_LOGIN"
  exit 1
fi
if [ "$drive_email" != "$GOOGLE_ACCOUNT" ]; then
  echo "Google Drive is signed in as $drive_email, not $GOOGLE_ACCOUNT. Nothing was sent."
  echo "Run: $GOOGLE_LOGIN"
  exit 1
fi
echo "Signed in to Google Drive as $GOOGLE_ACCOUNT."

uploaded=0
in_drive=0
# Anything that could leave Drive in a state this run cannot vouch for stops the whole run.
die() {
  echo "$1"
  echo "The run stopped. So far: $uploaded uploaded to Drive, $in_drive already in Drive."
  exit 1
}

# drive_find <parent id> <name> <folder|file>: one line per match, "id <tab> size <tab> sha256".
# Drive's search quotes a name in single quotes, so a quote or backslash in it is escaped.
drive_find() {
  local quoted kind code
  quoted="$(printf '%s' "$2" | sed -e 's/\\/\\\\/g' -e "s/'/\\\\'/g")"
  kind="mimeType = '$FOLDER_TYPE'"
  [ "$3" = "file" ] && kind="mimeType != '$FOLDER_TYPE'"
  code="$(gcurl -G -o "$REPLY_FILE" -w '%{http_code}' "$DRIVE/files" \
    --data-urlencode "q='$1' in parents and name = '$quoted' and $kind and trashed = false" \
    --data-urlencode "fields=files(id,size,sha256Checksum)" \
    --data-urlencode "pageSize=100")"
  [ "$code" = "200" ] || return 1
  jq -r '.files[] | [.id, (.size // ""), ((.sha256Checksum // "") | ascii_downcase)] | @tsv' < "$REPLY_FILE"
}

# drive_folder <parent id> <name>: sets FOLDER_ID to the one folder of that name in the parent,
# reusing the folder Matt's migration made and creating one only when there is none.
drive_folder() {
  local found count code
  found="$(drive_find "$1" "$2" folder)" || die "Drive refused the search for the folder \"$2\"."
  count="$(printf '%s' "$found" | grep -c .)"
  [ "$count" -gt 1 ] && die "Drive has $count folders named \"$2\" in one place. Make it one, then run again."
  if [ "$count" -eq 1 ]; then
    FOLDER_ID="$(printf '%s' "$found" | cut -f1)"
    return
  fi
  code="$(gcurl -o "$REPLY_FILE" -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
    --data "$(jq -n --arg n "$2" --arg p "$1" --arg t "$FOLDER_TYPE" '{name: $n, mimeType: $t, parents: [$p]}')" \
    "$DRIVE/files?fields=id")"
  FOLDER_ID="$(jq -r '.id // empty' < "$REPLY_FILE" 2>/dev/null)"
  { [ "$code" = "200" ] && [ -n "$FOLDER_ID" ]; } || die "Drive refused to create the folder \"$2\" ($code)."
  echo "  made Drive folder $2"
}

# drive_check <file id> <size> <sha256> <name> <key>: Drive's copy must match the local file.
drive_check() {
  local code got_size got_sha
  code="$(gcurl -G -o "$REPLY_FILE" -w '%{http_code}' "$DRIVE/files/$1" --data-urlencode "fields=size,sha256Checksum")"
  [ "$code" = "200" ] || die "Could not read $4 for $5 back from Drive ($code)."
  got_size="$(jq -r '.size // empty' < "$REPLY_FILE")"
  got_sha="$(jq -r '.sha256Checksum // empty' < "$REPLY_FILE" | tr '[:upper:]' '[:lower:]')"
  # Drive leaves the checksum out for some files; then the bytes are read back and hashed here.
  [ -z "$got_sha" ] && got_sha="$(gcurl_once "$DRIVE/files/$1?alt=media" | shasum -a 256 | cut -d' ' -f1)"
  if [ "$got_size" != "$2" ] || [ "$got_sha" != "$3" ]; then
    die "Drive's copy of $4 for $5 does not match the local file (size $got_size, expected $2; SHA-256 $got_sha, expected $3)."
  fi
}

# drive_put <file> <folder id> <key>: puts the file in the ticket's folder, unless it is there.
# Same name and same content: skipped. Same name, other content: saved as
# name--<first 12 of its SHA-256>.ext, Matt's rule. Sets DRIVE_FILE_ID and DRIVE_FILE_NAME.
drive_put() {
  local file="$1" parent="$2" key="$3" name size sha mime alt candidate found count code session id
  name="$(basename "$file")"
  size="$(stat -f %z "$file")"
  sha="$(shasum -a 256 "$file" | cut -d' ' -f1)"
  mime="$(file --brief --mime-type "$file")"
  case "$name" in
    ?*.*) alt="${name%.*}--${sha:0:12}.${name##*.}" ;;
    *) alt="$name--${sha:0:12}" ;;
  esac
  for candidate in "$name" "$alt"; do
    found="$(drive_find "$parent" "$candidate" file)" || die "Drive refused the search for $candidate in $key's folder."
    count="$(printf '%s' "$found" | grep -c .)"
    [ "$count" -gt 1 ] && die "$key's Drive folder holds $count files named $candidate. Make it one, then run again."
    if [ "$count" -eq 1 ]; then
      if [ "$(printf '%s' "$found" | cut -f2)" = "$size" ] && [ "$(printf '%s' "$found" | cut -f3)" = "$sha" ]; then
        DRIVE_FILE_ID="$(printf '%s' "$found" | cut -f1)"
        DRIVE_FILE_NAME="$candidate"
        in_drive=$((in_drive + 1))
        echo "  $key  already in Drive  $candidate"
        return
      fi
      [ "$candidate" = "$alt" ] && die "$key's Drive folder already holds a different $alt."
      continue
    fi
    # A resumable upload: Drive answers the first call with the address that takes the bytes.
    code="$(gcurl -o "$REPLY_FILE" -D "$HEAD_FILE" -w '%{http_code}' -X POST \
      -H 'Content-Type: application/json; charset=UTF-8' \
      -H "X-Upload-Content-Type: $mime" -H "X-Upload-Content-Length: $size" \
      --data "$(jq -n --arg n "$candidate" --arg p "$parent" --arg t "$mime" '{name: $n, mimeType: $t, parents: [$p]}')" \
      "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=id")"
    session="$(tr -d '\r' < "$HEAD_FILE" | sed -n 's/^[Ll]ocation: *//p' | head -n 1)"
    case "$session" in
      https://www.googleapis.com/upload/drive/v3/files*) ;;
      *) die "Drive did not open an upload for $candidate on $key ($code)." ;;
    esac
    code="$(gcurl -o "$REPLY_FILE" -w '%{http_code}' -X PUT -H "Content-Type: $mime" --data-binary "@$file" "$session")"
    id="$(jq -r '.id // empty' < "$REPLY_FILE" 2>/dev/null)"
    { { [ "$code" = "200" ] || [ "$code" = "201" ]; } && [ -n "$id" ]; } || die "Drive did not take $candidate for $key ($code)."
    drive_check "$id" "$size" "$sha" "$candidate" "$key"
    DRIVE_FILE_ID="$id"
    DRIVE_FILE_NAME="$candidate"
    uploaded=$((uploaded + 1))
    echo "  $key  uploaded to Drive  $candidate"
    return
  done
}

SITE="${JIRA_SITE:-}"
if [ -z "$SITE" ]; then
  echo "No Jira site given. Nothing was sent."
  echo "Put it in front: JIRA_SITE=https://your-team.atlassian.net bash attach-mockups.sh <list.tsv>"
  exit 1
fi
SITE="https://${SITE#https://}"
SITE="${SITE%/}"
# A token made with "Create API token with scopes" is refused at the site address and works
# only through Atlassian's API gateway, so sign-in tries both and keeps whichever answers.
# The gateway address carries the site's cloud ID, which the site publishes without sign-in.
CLOUD_ID="$(curl -s "$SITE/_edge/tenant_info" | jq -r '.cloudId // empty' 2>/dev/null)"
GATEWAY="${CLOUD_ID:+https://api.atlassian.com/ex/jira/$CLOUD_ID}"

EMAIL="${JIRA_EMAIL:-}"
if [ -z "$EMAIL" ]; then
  printf "Atlassian email: "
  read -r EMAIL
fi
# Run from somewhere that cannot take typed input (the chat's ! prompt), the read above comes
# back empty. Stop here, before the Keychain is touched.
if [ -z "$EMAIL" ]; then
  echo
  echo "No email given. Nothing was sent."
  echo "Run it in a terminal tab, or put the email in front: JIRA_EMAIL=you@example.com bash attach-mockups.sh <list.tsv>"
  exit 1
fi

TOKEN="${JIRA_API_TOKEN:-}"
IN_KEYCHAIN="no"
if [ -z "$TOKEN" ]; then
  TOKEN="$(security find-generic-password -s "$KEYCHAIN_ITEM" -a "$EMAIL" -w 2>/dev/null || true)"
  [ -n "$TOKEN" ] && IN_KEYCHAIN="yes" && echo "Using the token saved in your Keychain."
fi
if [ -z "$TOKEN" ]; then
  printf "Atlassian API token (hidden): "
  read -rs TOKEN
  echo
  # A pasted token sometimes carries a stray space or line break; a real one has neither.
  TOKEN="$(printf '%s' "$TOKEN" | tr -d '[:space:]')"
  # The length says whether the paste landed without showing any of the token.
  echo "Got a ${#TOKEN}-character token."
  if [ "${#TOKEN}" -lt 100 ]; then
    echo "That is too short for an Atlassian API token (they run to about 190 characters), so it did not paste whole. Nothing was sent."
    exit 1
  fi
  printf "Save it in your Keychain for next time? [y/N] "
  read -r save
  if [ "$save" = "y" ] || [ "$save" = "Y" ]; then
    security add-generic-password -U -s "$KEYCHAIN_ITEM" -a "$EMAIL" -w "$TOKEN" && echo "Saved." && IN_KEYCHAIN="yes"
  fi
fi

# One sign-in check before touching any ticket.
BASE=""
reply=""
for base in "$SITE" "$GATEWAY"; do
  [ -n "$base" ] || continue
  code="$(curl -s -o "$REPLY_FILE" -w '%{http_code}' -u "$EMAIL:$TOKEN" "$base/rest/api/3/myself")"
  if [ "$code" = "200" ]; then
    BASE="$base"
    break
  fi
  reply="$code, $(head -c 160 "$REPLY_FILE" | tr '\n' ' ')"
done
if [ -z "$BASE" ]; then
  echo "Jira refused that email and token ($reply). Nothing was sent."
  # Only a refusal of the sign-in itself (401) means the token is bad. No network or a Jira
  # outage keeps it, so one bad moment in an unattended run does not end every later upload.
  if [ "$IN_KEYCHAIN" = "yes" ] && [ "$code" = "401" ]; then
    security delete-generic-password -s "$KEYCHAIN_ITEM" -a "$EMAIL" >/dev/null 2>&1 \
      && echo "Removed that token from your Keychain, so the next run asks for a new one."
  fi
  echo "Check that $EMAIL is the email you sign in to Jira with, and that the token was copied whole."
  echo "If it was made with 'Create API token with scopes', make one with plain 'Create API token' instead."
  exit 1
fi
who="$(jq -r '.displayName // empty' < "$REPLY_FILE" 2>/dev/null)"
echo "Signed in to Jira as ${who:-$EMAIL}."
[ "$BASE" = "$GATEWAY" ] && echo "(Through Atlassian's API gateway, because the token was made with scopes.)"

linked=0
link_there=0
failed=0
# jira_link <issue id> <key> <Drive file id> <name>: the file's link under the ticket's
# Attachments → Weblinks, in the form Matt's migration uses (title = file name, the Drive view
# URL, link ID system=jira-drive-attachments&driveFileId=<id>), so his tools see one link per
# file. A link to the same URL is left as it is; a new link counts only once it reads back.
jira_link() {
  local route="$BASE/rest/api/3/issue/$1/remotelink" url="https://drive.google.com/file/d/$3/view"
  local code link_id
  code="$(curl -s -o "$REPLY_FILE" -w '%{http_code}' -u "$EMAIL:$TOKEN" "$route")"
  if [ "$code" != "200" ]; then
    failed=$((failed + 1))
    echo "  $2  FAILED ($code)  could not read the ticket's links for $4"
    return
  fi
  if jq -e --arg u "$url" 'any(.[]; .object.url == $u)' < "$REPLY_FILE" >/dev/null 2>&1; then
    link_there=$((link_there + 1))
    echo "  $2  link already there  $4"
    return
  fi
  code="$(curl -s -o "$REPLY_FILE" -w '%{http_code}' -u "$EMAIL:$TOKEN" -X POST -H 'Content-Type: application/json' \
    --data "$(jq -n --arg g "system=jira-drive-attachments&driveFileId=$3" --arg u "$url" --arg t "$4" \
      '{globalId: $g, object: {url: $u, title: $t}}')" \
    "$route")"
  link_id="$(jq -r '.id // empty' < "$REPLY_FILE" 2>/dev/null)"
  if { [ "$code" != "200" ] && [ "$code" != "201" ]; } || [ -z "$link_id" ]; then
    failed=$((failed + 1))
    echo "  $2  FAILED ($code)  Jira refused the link for $4"
    return
  fi
  code="$(curl -s -o "$REPLY_FILE" -w '%{http_code}' -u "$EMAIL:$TOKEN" "$route/$link_id")"
  if [ "$code" != "200" ] \
    || [ "$(jq -r '.object.url // empty' < "$REPLY_FILE")" != "$url" ] \
    || [ "$(jq -r '.object.title // empty' < "$REPLY_FILE")" != "$4" ]; then
    failed=$((failed + 1))
    echo "  $2  FAILED ($code)  the new link for $4 did not read back"
    return
  fi
  linked=$((linked + 1))
  echo "  $2  linked  $4"
}

drive_folder "$DRIVE_ROOT" "${SITE#https://}"
SITE_FOLDER="$FOLDER_ID"
for key in $(cut -f1 "$LIST" | sort -u); do
  # The ticket's folder is named by its issue id and key, under its project's folder.
  code="$(curl -s -o "$REPLY_FILE" -w '%{http_code}' -u "$EMAIL:$TOKEN" "$BASE/rest/api/3/issue/$key?fields=project")"
  issue_id="$(jq -r '.id // empty' < "$REPLY_FILE" 2>/dev/null)"
  project="$(jq -r '.fields.project.key // empty' < "$REPLY_FILE" 2>/dev/null)"
  if [ "$code" != "200" ] || [ -z "$issue_id" ] || [ -z "$project" ]; then
    count="$(grep -c "^$key	" "$LIST")"
    failed=$((failed + count))
    echo "  $key  FAILED ($code)  Jira did not return the ticket; its $count file(s) were not sent"
    continue
  fi
  drive_folder "$SITE_FOLDER" "$project"
  drive_folder "$FOLDER_ID" "$issue_id--$key"
  ISSUE_FOLDER="$FOLDER_ID"
  while IFS= read -r file; do
    drive_put "$file" "$ISSUE_FOLDER" "$key"
    jira_link "$issue_id" "$key" "$DRIVE_FILE_ID" "$DRIVE_FILE_NAME"
  done < <(grep "^$key	" "$LIST" | cut -f2)
done

echo "Done: $uploaded uploaded to Drive, $in_drive already in Drive; $linked linked, $link_there links already there, $failed failed."
[ "$failed" -eq 0 ]
