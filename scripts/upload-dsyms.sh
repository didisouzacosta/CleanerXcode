#!/usr/bin/env bash
# Uploads the dSYMs of a Release archive to Sentinel (project cleanerxcode-macos, read from
# .sentryclirc with the server's URL), so crash reports from the distributed app can get readable
# stack traces. Run it for every archive you distribute, after `xcodebuild archive` (D9, C43).
#
# Usage: scripts/upload-dsyms.sh [--no-upload] <path to .xcarchive or a folder of dSYMs>
# With --no-upload, sentry-cli finds and processes the dSYMs and asks the server for its upload
# options (a read), then stops before sending anything: the release dry run uses it.
# After a real upload, the script asks Sentinel (debug-files/check) for every UUID the dSYMs carry
# and fails unless all of them are there.
#
# Needs sentry-cli 3 (scripts/release/install-sentry-cli.sh installs getsentry/tools/sentry-cli@3
# and trusts what Homebrew 7 needs for it; `getsentry/tools/sentry-cli` now installs the v4
# `sentry`, a different CLI whose `sentry-cli` link only says "sentry-cli is now sentry") and a
# Sentinel API token with the write scope in SENTRY_AUTH_TOKEN (CI: the SENTINEL_AUTH_TOKEN
# secret). The token never goes into the repository.
set -euo pipefail

readonly ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly USAGE="Usage: scripts/upload-dsyms.sh [--no-upload] <path to .xcarchive or a folder of dSYMs>"

no_upload=""

if [ $# -eq 2 ] && [ "$1" = "--no-upload" ]; then
  no_upload="--no-upload"
  shift
fi

if [ $# -ne 1 ] || [ "$1" = "--no-upload" ]; then
  echo "$USAGE" >&2
  exit 2
fi

# The v4 link answers "sentry-cli is now sentry" and exits 1, so it fails this check too.
if ! sentry-cli --version 2>/dev/null | head -n 1 | grep -Eq '^sentry-cli [0-9]+\.'; then
  answer="$(sentry-cli --version 2>&1 | head -n 1 || true)"
  echo "sentry-cli 3 not found or not working (sentry-cli --version: '$answer'): run scripts/release/install-sentry-cli.sh (getsentry/tools/sentry-cli@3)" >&2
  exit 1
fi

source_path="$1"
[ -d "$source_path/dSYMs" ] && source_path="$source_path/dSYMs"

if [ ! -d "$source_path" ]; then
  echo "No such folder: $source_path" >&2
  exit 1
fi

cd "$ROOT"

# Prints a [defaults] value of .sentryclirc.
setting() {
  sed -n "s/^$1 *= *//p" .sentryclirc | head -n 1
}

# sentry-cli 3.8 ignores the .sentryclirc url when the token comes from the environment, and then
# sends the Sentinel token to sentry.io (401): the URL must come from the environment too.
export SENTRY_URL="${SENTRY_URL:-$(setting url)}"

if [ -z "$SENTRY_URL" ]; then
  echo "No Sentinel url: set SENTRY_URL or the url line of .sentryclirc (empty would mean sentry.io)." >&2
  exit 1
fi

sentry-cli debug-files check "$source_path" >/dev/null 2>&1 || true

if [ -n "$no_upload" ]; then
  sentry-cli debug-files upload --wait-for 600 "$no_upload" "$source_path"
  exit 0
fi

# At most 10 minutes: a stuck assembly on the server must not hold the release job.
sentry-cli debug-files upload --wait-for 600 "$source_path"

ids="$(find "$source_path" -maxdepth 1 -name '*.dSYM' -exec dwarfdump --uuid {} + | awk '{ print tolower($2) }' | sort -u)"

if [ -z "$ids" ]; then
  echo "No dSYM UUIDs found in $source_path to check." >&2
  exit 1
fi

token="${SENTRY_AUTH_TOKEN:?SENTRY_AUTH_TOKEN is not set (the check reads the token from it, not from sentry-cli login)}"
body="$(printf '%s\n' "$ids" | python3 -I -c 'import json, sys; print(json.dumps({"debugIds": sys.stdin.read().split()}))')"

# The token goes to curl on stdin (-K -), never on the command line, where `ps` would show it.
answer="$(printf 'header = "Authorization: Bearer %s"\n' "$token" | curl -sS --fail-with-body --retry 3 --max-time 60 -K - \
  -X POST "$SENTRY_URL/api/0/projects/$(setting org)/$(setting project)/debug-files/check" \
  -H "Content-Type: application/json" -d "$body")"

# `processing` counts as stored: the server is still indexing what it received.
printf '%s' "$answer" | python3 -I -c '
import json, sys
answer = json.load(sys.stdin)
missing = [image["debugId"] for image in answer.get("images", []) if image.get("status") == "missing"]
print("Sentinel has {} of the {} dSYM UUIDs ({} still processing).".format(
    answer.get("found", 0), len(answer.get("images", [])), answer.get("processing", 0)))
if missing:
    sys.exit("Missing in Sentinel: " + ", ".join(missing))
'
