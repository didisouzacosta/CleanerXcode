#!/usr/bin/env bash
# Points the Homebrew cask in our tap (didisouzacosta/homebrew-tap, Casks/cleanerxcode.rb) at a
# new version (C48). docs/RELEASE.md (Homebrew tap) explains the key and the manual path.
#
# Usage: scripts/release/update-homebrew-cask.sh --version X.Y.Z --dmg <file> --url <public dmg url> [--push]
# Reads: HOMEBREW_TAP_DEPLOY_KEY (optional), the private half of a deploy key with write access
#        to the tap only.
#
# Without --push (the dry run) it only shows the cask a release would push and, with the key
# set, proves the key authenticates (git ls-remote). It never writes to the tap.
#
# With --push it checks that the public URL serves the same DMG, edits the cask, runs
# `brew audit --cask --online` and pushes `cleanerxcode X.Y.Z` to the tap's main. Without the key
# it skips with a warning (exit 0). Any failure warns, leaves the cask at the previous version
# and exits 1; the release step that calls it never blocks the release (continue-on-error).
set -euo pipefail

readonly TAP_REPOSITORY="didisouzacosta/homebrew-tap"
readonly TAP_NAME="didisouzacosta/tap"
readonly CASK_PATH="Casks/cleanerxcode.rb"
readonly TAP_REMOTE="git@github.com:$TAP_REPOSITORY.git"
readonly TOOLS="$(cd "$(dirname "$0")" && pwd)/release_tools.py"

# GitHub's ed25519 host key, pinned instead of trusting the first answer (no ssh-keyscan).
# Source: GitHub Docs, "GitHub's SSH key fingerprints", checked on 2026-12-01
# (SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU). If GitHub rotates it, update it here.
readonly GITHUB_HOST_KEY="github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1

version=""
dmg=""
url=""
push=false

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version) version="${2:-}"; shift 2 ;;
    --dmg) dmg="${2:-}"; shift 2 ;;
    --url) url="${2:-}"; shift 2 ;;
    --push) push=true; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

[ -n "$version" ] && [ -n "$dmg" ] && [ -n "$url" ] || {
  echo "Usage: $0 --version X.Y.Z --dmg <file> --url <public dmg url> [--push]" >&2
  exit 2
}

umask 077
tmp="$(mktemp -d)"
tapped=false

cleanup() {
  if [ "$tapped" = true ]; then
    brew untrust --cask "$TAP_NAME/cleanerxcode" > /dev/null 2>&1 || true
    brew untap "$TAP_NAME" > /dev/null 2>&1 || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

summary() {
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    printf '%s\n' "$@" >> "$GITHUB_STEP_SUMMARY"
  fi
}

skip() {
  if [ "$push" = true ]; then
    echo "::warning::The Homebrew cask was not updated: $1. See docs/RELEASE.md (Homebrew tap)."
    summary "- Homebrew tap: not updated ($1)."
  else
    echo "::warning::The Homebrew cask preview failed: $1. See docs/RELEASE.md (Homebrew tap)."
    summary "- Homebrew cask preview failed ($1)."
  fi
  exit 1
}

# Edits the cask in $1 into $2 and prints updated or unchanged. A cask in another format, or a
# newer one, prints why and fails. GITHUB_ACTIONS is cleared for the tool so its message is plain
# text: the caller turns the failure into a warning, and an ::error:: annotation would contradict it.
edit_cask() {
  local result

  if ! result="$(GITHUB_ACTIONS= python3 "$TOOLS" homebrew-cask --cask "$1" --version "$version" --sha256 "$sha" --output "$2")"; then
    printf '%s\n' "$result"
    return 1
  fi

  printf '%s\n' "${result#status=}"
}

# The key lives only in a file inside $tmp (mode 600, removed on exit) and never in argv.
use_deploy_key() {
  printf '%s\n' "$HOMEBREW_TAP_DEPLOY_KEY" > "$tmp/key"
  unset HOMEBREW_TAP_DEPLOY_KEY
  printf '%s\n' "$GITHUB_HOST_KEY" > "$tmp/known_hosts"
  export GIT_SSH_COMMAND="ssh -F /dev/null -i '$tmp/key' -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile='$tmp/known_hosts'"
}

[ -f "$dmg" ] || skip "$dmg does not exist"
sha="$(shasum -a 256 "$dmg" | awk '{print $1}')"
echo "CleanerXcode $version: sha256 $sha"

if [ "$push" != true ]; then
  # Preview: the public cask, read without any credential, and the edit a release would push.
  curl -fsSL --retry 3 --retry-delay 5 --max-time 60 -o "$tmp/published.rb" \
    "https://raw.githubusercontent.com/$TAP_REPOSITORY/main/$CASK_PATH" \
    || skip "could not read the published cask"

  status="$(edit_cask "$tmp/published.rb" "$tmp/cleanerxcode.rb")" || { echo "$status"; skip "the cask could not be edited"; }
  diff -u --label "a/$CASK_PATH" --label "b/$CASK_PATH" "$tmp/published.rb" "$tmp/cleanerxcode.rb" > "$tmp/cask.diff" || true
  cat "$tmp/cask.diff"
  echo "A release would leave the cask $status."
  summary "" "Homebrew cask a release would push ($status):" "" '```diff' "$(cat "$tmp/cask.diff")" '```' ""

  if [ -z "${HOMEBREW_TAP_DEPLOY_KEY:-}" ]; then
    echo "::notice::HOMEBREW_TAP_DEPLOY_KEY is not set: a release would skip the Homebrew cask."
    exit 0
  fi

  use_deploy_key
  if git ls-remote "$TAP_REMOTE" HEAD > /dev/null; then
    echo "The deploy key authenticates to $TAP_REPOSITORY (write access is not tested)."
    exit 0
  fi

  echo "::warning::HOMEBREW_TAP_DEPLOY_KEY did not authenticate to $TAP_REPOSITORY: a release would not update the cask."
  exit 1
fi

if [ -z "${HOMEBREW_TAP_DEPLOY_KEY:-}" ]; then
  echo "::warning::HOMEBREW_TAP_DEPLOY_KEY is not set: the Homebrew cask was not updated."
  summary "- Homebrew tap: skipped (no HOMEBREW_TAP_DEPLOY_KEY)."
  exit 0
fi

# The cask must point at what people download, not only at the file this run built.
curl -fsSL --retry 5 --retry-all-errors --retry-delay 10 --max-time 300 -o "$tmp/published.dmg" "$url" \
  || skip "could not download $url"
published_sha="$(shasum -a 256 "$tmp/published.dmg" | awk '{print $1}')"
[ "$published_sha" = "$sha" ] || skip "$url has sha256 $published_sha, not $sha"
rm -f "$tmp/published.dmg"

use_deploy_key
git clone --quiet --depth 1 --branch main "$TAP_REMOTE" "$tmp/tap" || skip "could not clone $TAP_REPOSITORY"
git -C "$tmp/tap" config user.name "github-actions[bot]"
git -C "$tmp/tap" config user.email "41898282+github-actions[bot]@users.noreply.github.com"

# Homebrew 7 loads a cask from a third-party tap only after `brew trust`. An older Homebrew has
# no such command and needs none; if the trust is missing, the audit below fails and says so.
brew tap "$TAP_NAME" "$tmp/tap" || skip "brew tap failed"
tapped=true
brew trust --cask "$TAP_NAME/cleanerxcode" || echo "brew trust did not run; the audit decides."
tapped_cask="$(brew --repository "$TAP_NAME")/$CASK_PATH"

# Another push may land meanwhile (a manual edit): redo the edit on the new main and try again.
for attempt in 1 2 3; do
  status="$(edit_cask "$tmp/tap/$CASK_PATH" "$tmp/tap/$CASK_PATH")" || { echo "$status"; skip "the cask could not be edited"; }

  if git -C "$tmp/tap" diff --quiet; then
    echo "::notice::The Homebrew cask is already at $version."
    summary "- Homebrew tap: already at cleanerxcode $version."
    exit 0
  fi

  git -C "$tmp/tap" diff

  # --online also downloads the DMG and compares the version with the appcast's (livecheck),
  # which is why this runs after the appcast is published.
  cp "$tmp/tap/$CASK_PATH" "$tapped_cask"
  brew audit --cask --online "$TAP_NAME/cleanerxcode" || skip "brew audit failed"

  git -C "$tmp/tap" commit --quiet -am "cleanerxcode $version"

  if git -C "$tmp/tap" push --quiet origin HEAD:main; then
    echo "Pushed cleanerxcode $version to $TAP_REPOSITORY."
    summary "- Homebrew tap: cleanerxcode $version ($sha)."
    exit 0
  fi

  echo "Push to $TAP_REPOSITORY failed (attempt $attempt); redoing the edit on its main."
  git -C "$tmp/tap" fetch --quiet --depth 1 origin main || skip "could not fetch $TAP_REPOSITORY"
  git -C "$tmp/tap" reset --quiet --hard origin/main
done

skip "the push to the tap was rejected 3 times"
