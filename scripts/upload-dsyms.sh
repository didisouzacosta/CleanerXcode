#!/usr/bin/env bash
# Uploads the dSYMs of a Release archive to Sentry (project cleanerxcode-macos in godolabs, read
# from .sentryclirc), so crash reports from the distributed app have readable stack traces. Run
# it for every archive you distribute, after `xcodebuild archive` (D9).
#
# Usage: scripts/upload-dsyms.sh [--no-upload] <path to .xcarchive or a folder of dSYMs>
# With --no-upload, sentry-cli finds and processes the dSYMs and asks the server for its upload
# options (a read), then stops before sending anything: the release dry run uses it.
#
# Needs sentry-cli 3 (scripts/release/install-sentry-cli.sh installs getsentry/tools/sentry-cli@3
# and trusts what Homebrew 7 needs for it; `getsentry/tools/sentry-cli` now installs the v4
# `sentry`, a different CLI whose `sentry-cli` link only says "sentry-cli is now sentry") and an
# auth token with the project:releases scope: run
# `sentry-cli login` once, or export SENTRY_AUTH_TOKEN. The token never goes into the repository.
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
sentry-cli debug-files check "$source_path" >/dev/null 2>&1 || true

if [ -n "$no_upload" ]; then
  sentry-cli debug-files upload --include-sources "$no_upload" "$source_path"
else
  sentry-cli debug-files upload --include-sources "$source_path"
fi
