#!/usr/bin/env bash
# Makes sure a working sentry-cli 3 is on PATH for the dSYM upload (scripts/upload-dsyms.sh) and
# the dry run's Sentinel check. docs/RELEASE.md (Publish › Sentinel) explains where it runs.
#
# Since 2026-12-06 the tap getsentry/tools renames `sentry-cli` to `sentry`, the v4 CLI (a
# different tool) whose `sentry-cli` link only prints "sentry-cli is now sentry" and exits 1.
# Homebrew 7 also refuses that renamed formula from an untrusted tap, which is how the 1.1.0
# release lost its dSYMs. The v3 CLI that upload-dsyms.sh uses is now getsentry/tools/sentry-cli@3,
# whose install also needs the `sentry` formula trusted (loaded, never installed).
#
# Usage: scripts/release/install-sentry-cli.sh
# A sentry-cli that already answers `sentry-cli --version` (2.x or 3.x) is kept and Homebrew is
# never called; otherwise it installs sentry-cli@3 and checks the result. Run it without
# SENTRY_AUTH_TOKEN in the environment (`env -u SENTRY_AUTH_TOKEN`): Homebrew does not need it.
set -euo pipefail

readonly FORMULA="getsentry/tools/sentry-cli@3"
# Never installed: Homebrew loads it while installing FORMULA (see the trust below).
readonly RENAMED_FORMULA="getsentry/tools/sentry"

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1

# Prints the `sentry-cli --version` line when it names a version; the v4 link fails here.
working_version() {
  local line

  line="$(sentry-cli --version 2>/dev/null | head -n 1)" || return 1
  printf '%s\n' "$line" | grep -Eq '^sentry-cli [0-9]+\.' || return 1
  printf '%s\n' "$line"
}

if found="$(working_version)"; then
  echo "Using $found ($(command -v sentry-cli))."
  exit 0
fi

# Homebrew 7 loads a third-party formula only once it is trusted. This trusts two formulae, not
# the whole tap: FORMULA, which it installs, and RENAMED_FORMULA, which it only loads. FORMULA's
# `link_overwrite "bin/sentry-cli"` makes the install look up the unversioned `sentry-cli`, which
# the tap renames to `sentry`, and an untrusted `sentry` fails the install (dry run 48072840011).
# An older Homebrew has no `brew trust` and needs none; `brew install` decides.
for trusted in "$FORMULA" "$RENAMED_FORMULA"; do
  brew trust --formula "$trusted" || echo "brew trust did not run for $trusted; brew install decides."
done

brew install "$FORMULA"

if ! found="$(working_version)"; then
  where="$(command -v sentry-cli || echo 'no sentry-cli on PATH')"
  answer="$(sentry-cli --version 2>&1 | head -n 1 || true)"
  echo "::error::sentry-cli does not work after brew install $FORMULA: $where answers '$answer'." >&2
  exit 1
fi

echo "Installed $found ($(command -v sentry-cli))."
