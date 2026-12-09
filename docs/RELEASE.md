# Releases

Every merge to `main` publishes a new version by itself (C42). This page explains the pipeline, the settings it needs, and how to stop or undo a release.

## How it works

1. **Pull request:** `CI` (`.github/workflows/ci.yml`) runs lint, the release tools' tests, the unit tests and an unsigned Release build. It needs no secret, so pull requests from forks run it too. Make it a required check on `main`.
2. **Merge to `main`:** `Release` (`.github/workflows/release.yml`) runs:
   1. **Checks:** the same checks again.
   2. **Plan:**
      - The bump comes from the merged pull request's labels: `release:minor`, `release:major` or `skip-release`. No label means a patch.
      - The version is the latest `v*` tag plus that bump. If the project's `MARKETING_VERSION` is already newer, it is used as is, which is how `1.0.0` follows `v0.7.0`.
      - The build is the number of commits on `main`, never at or below the project's build or the highest build in the public `appcast.xml`. Sparkle compares builds, so they only grow. A missing feed (404) means nothing is published yet; any other answer stops the plan instead of guessing.
   3. **Release**, on the `xcode-27` runner with Xcode 27.2:
      - checks the settings, including the shape of the R2 keys;
      - archives with the Developer ID certificate;
      - re-signs Sparkle's helpers (the XPC services are removed because the app is not sandboxed);
      - notarizes and staples the app, then builds, signs, notarizes and staples the DMG;
      - checks both with `spctl`;
      - zips the app and signs the zip with Sparkle's EdDSA key;
      - verifies that signature with the `SUPublicEDKey` built into the app and checks that this key is `SPARKLE_PUBLIC_ED_KEY`. A mismatch stops the release before anything is published.
   4. **Publish**, in this order:
      - **R2:** the zip, the versioned DMG and `latest/CleanerXcode.dmg` (the README's download link);
      - **GitHub Release:** tag `vX.Y.Z` with the pull request's notes and the zip. The DMG is never attached to GitHub; it stays only on R2;
      - **`appcast.xml` on R2:** the feed Sparkle reads, plus a snapshot in `appcasts/`;
      - **`resources/version.json` and `RELEASE_NOTES.md` on `main`:** a `[skip ci]` commit that also removes the old `releases/CleanerXcode.dmg`. Apps 0.7 and 1.0 builds without Sparkle still read this file;
      - **Homebrew tap:** a `cleanerxcode X.Y.Z` commit on `main` of [`didisouzacosta/homebrew-tap`](https://github.com/didisouzacosta/homebrew-tap) that sets `version` and `sha256` in `Casks/cleanerxcode.rb`. The sha256 comes from the DMG this run built and must match the file served at the public URL; `brew audit --cask --online` must pass before the push. A failure, or a missing key, only warns: the release stays published and the cask keeps the previous version (see [Homebrew tap](#homebrew-tap));
      - **Sentinel:** the dSYMs, sent to the Sentinel project `cleanerxcode-macos` (server, organization and project in `.sentryclirc`) with sentry-cli 3 (`getsentry/tools/sentry-cli@3`, installed by `scripts/release/install-sentry-cli.sh`; `getsentry/tools/sentry-cli` now installs the v4 `sentry`, a different CLI). The script trusts two formulae, not the tap: `sentry-cli@3` and `getsentry/tools/sentry`, which is never installed but which Homebrew 7 loads while installing `@3` (its `link_overwrite "bin/sentry-cli"`). After the upload, `scripts/upload-dsyms.sh` asks Sentinel (`debug-files/check`) for every UUID the dSYMs carry. A failure only warns.
3. **In the app:**
   - a Release build with the feed and the key uses Sparkle: a daily check, the release notes and the install after the user confirms;
   - CleanerXcode › Check for Updates… and Settings › General › Updates.

   Any other build (Debug, or a fork without the settings) keeps reading `version.json`.

Run **Actions › Release › Run workflow** on `main`, with **Dry run** unchecked, to publish by hand and pick the bump. Without **Dry run**, a run on any other branch does nothing.

## The DMG window

`scripts/release/make-dmg.sh` builds the DMG. Opening it shows a 640 × 400 window: CleanerXcode on the left, Applications on the right, a dotted arrow between them and "Drag CleanerXcode into Applications to install it" below. The icons are 128 points, and the volume shows the app's icon. Installing is still a drag; Sparkle takes over for updates.

- **Background:** the source is `scripts/release/dmg/background.html`. The DMG uses `background.tiff` next to it, which holds a 1x and a 2x image and is committed. After changing the HTML, run `scripts/release/dmg/render-background.sh` (it needs Google Chrome) and commit the new TIFF. The release only copies the TIFF; it never runs a browser.
- **Positions:** the arrow and the text assume the icon centers set in `make-dmg.sh` (the app at 176, 180 and Applications at 464, 180, in points). Change them together.
- **Hidden items:** `.background` and `.VolumeIcon.icns` sit below the visible window, so they stay out of the design for people who show hidden files.
- **Finder:** Finder writes the window's layout (`.DS_Store`) through AppleScript, so the script needs a logged-in Finder that scripts may control. GitHub's macOS runner allows this: a [dry run](#dry-run) of this script passed on it on 2026-11-30 (run 46471941922). Each attempt gets 180 seconds, so an unanswered permission prompt counts as a failure instead of hanging the job. After three failed attempts, or when the saved layout lacks the icon positions, the window settings or the background, the script fails the release instead of shipping a plain window. A dry run therefore catches a layout step that fails, not a layout that only looks wrong: open the DMG to judge the look.
- **If the DMG step fails:** nothing is published, because the DMG is built before the first publishing step. Re-run the failed job from the run's page (**Re-run failed jobs**), or let the next merge release.
- **Try it locally:** `scripts/release/make-dmg.sh /Applications/CleanerXcode.app ~/Desktop/CleanerXcode-test.dmg`, then open the DMG. The first run asks to let your terminal control Finder.

## Dry run

A dry run builds, signs and notarizes a release from any branch without publishing it. Use it to try a change to the pipeline, the certificate or the secrets before it reaches `main`.

Start it in **Actions › Release › Run workflow**: pick the branch, check **Dry run** and, if you like, the bump. Or:

```bash
gh workflow run release.yml --ref <branch> -f dry_run=true    # add -f bump=minor to preview a minor
```

It runs:
- the checks (`ci.yml`) and the plan, with the same rules as a release (tags, the public appcast, the bump), so the log shows the version and build a release would use now;
- the archive with the Developer ID certificate, the re-signed Sparkle helpers, the notarized and stapled app and DMG, and the Sparkle-signed zip;
- the check of the update's signature with the key built into the app;
- read-only checks of the Sentinel token and of the R2 keys (it reads `appcast.xml`). The Sentinel check installs sentry-cli 3 with the release's script, runs `sentry-cli info` (the server accepts the token) and runs `scripts/upload-dsyms.sh --no-upload` on the archive, which proves the dSYMs are found and processed without sending anything. Without a token it only warns;
- a preview of the Homebrew cask: the diff a release would push to the tap, in the log and the run's summary. With `HOMEBREW_TAP_DEPLOY_KEY` set, it also checks that the key authenticates (`git ls-remote`, read-only); without it, a notice says a release would skip the cask.

It skips everything that publishes: the release notes, the R2 upload, the GitHub Release and its tag, `appcast.xml`, `version.json`, the push to the Homebrew tap and the dSYMs. The run's summary says so. The R2 check proves that the keys authenticate, not that they can write, and nothing tries the push of `version.json` or of the cask. The preview runs no `brew audit`: that check needs the new version in the public appcast, so it only runs in a release.

Good to know:
- Dry runs queue per branch in their own group, so they never replace a waiting release or rollback. A dry run on `main` shares the checks' queue with a release on `main`, so it can delay that release's checks by a few minutes.
- Leave *Dry run* unticked only on `main`. On another branch such a run skips every job, but it still takes the release queue's single waiting slot and can replace a release or rollback that is waiting.
- The version and build are a preview: the merge computes them again.
- It uses the real signing secrets and notarizes with Apple, so each run adds two submissions to the notary history. It keeps no artifacts: the signed build stays on the runner, which is discarded.
- It takes about as long as a release on the macOS runner.
- Only people with write access to the repository can start it.

## Settings to create

Create the secrets in **Settings › Secrets and variables › Actions › Secrets** and the variables in the **Variables** tab of the same page. Nothing here goes into the repository.

The quickest way is to run `scripts/release/setup-github-secrets.sh` in a terminal. It:
- creates the Sparkle keys (keychain account `cleanerxcode`);
- packages the Developer ID certificate;
- asks for each other value, without echoing it;
- saves everything with `gh`.

Secrets that already exist are kept unless you choose to replace them. The tables below say what each one is.

The script keeps its private files in `~/.cleanerxcode-release` (mode 700). Keep that folder and back it up on an encrypted disk or in a password manager: it holds the Developer ID private key and CSR you need to renew the certificate, and the `.p12` password.

Current values:
- `R2_BUCKET` = `cleanerxcode-downloads`;
- `DOWNLOADS_BASE_URL` = `https://cleanerxcode.adrianosouzacosta.com.br`, already connected to the bucket in Cloudflare.

### Apple (signing and notarization)

| Name | Type | Value |
| --- | --- | --- |
| `DEVELOPER_ID_CERTIFICATE_P12_BASE64` | Secret | Your "Developer ID Application" certificate with its private key, exported from Keychain Access as `.p12`, then `base64 -i cert.p12 \| pbcopy`. |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | Secret | The password you chose when exporting the `.p12`. |
| `APPLE_API_KEY_ID` | Secret | The key ID of an App Store Connect API key (Users and Access › Integrations › App Store Connect API, role Developer or higher). |
| `APPLE_API_ISSUER_ID` | Secret | The issuer ID shown on the same page. |
| `APPLE_API_PRIVATE_KEY` | Secret | The full contents of the downloaded `AuthKey_<ID>.p8`, including the BEGIN and END lines. |

Create the certificate at developer.apple.com › Certificates › "Developer ID Application" if you don't have one yet. It must belong to the project's team, `MM4N959BB5`, which the workflow and `scripts/release/ExportOptions.plist` use.

**Validity and renewal.** Developer ID Application certificates now last about 13 months. The current one (id `S3GT4KZ88Y`) expires on **2027-12-27**; check the date at developer.apple.com › Certificates. After it expires, the apps already published keep opening; only signing new versions fails. **Never revoke** the old certificate: revoking it stops new installs of every version it signed. About a month before it expires:
1. Run `scripts/release/setup-github-secrets.sh`. Answer N for the other secrets and y for `DEVELOPER_ID_CERTIFICATE_P12_BASE64`, then choose **2**.
2. The script reuses `~/.cleanerxcode-release/developer-id.key` and `developer-id.csr` (it creates a key only when there is none). Upload the CSR at developer.apple.com as a Developer ID Application certificate (G2 Sub-CA) and give the script the downloaded `.cer`.
3. The script builds a new `.p12` with a new password and saves both secrets.
4. Start a [dry run](#dry-run) to confirm signing and notarization.

The team stays `MM4N959BB5`.

### Sparkle (in-app updates)

| Name | Type | Value |
| --- | --- | --- |
| `SPARKLE_ED_PRIVATE_KEY` | Secret | The private EdDSA key. |
| `SPARKLE_PUBLIC_ED_KEY` | Variable | The public key, which is built into the app. |

To create the key pair, download `Sparkle-2.10.1.tar.xz` from Sparkle's GitHub releases, then:

```bash
./bin/generate_keys --account cleanerxcode            # stores the pair in your login keychain and prints the public key
./bin/generate_keys --account cleanerxcode -x sparkle-private-key.txt   # exports the private key for the secret
```

Keep a copy of the private key in a password manager and delete the exported file. **If the private key is lost, installed apps stop accepting updates.**

Don't replace the key pair either: installed apps only accept updates signed with the key they carry. Each release checks that the update verifies with the key built into the app and that this key is `SPARKLE_PUBLIC_ED_KEY`, but it cannot notice the variable and the secret being replaced together.

### Cloudflare R2 (downloads)

| Name | Type | Value |
| --- | --- | --- |
| `R2_ACCOUNT_ID` | Secret | Your Cloudflare account ID. |
| `R2_ACCESS_KEY_ID` | Secret | The S3 **Access Key ID** of an R2 API token with Object Read & Write on the bucket only: 32 hex characters. |
| `R2_SECRET_ACCESS_KEY` | Secret | Its S3 **Secret Access Key**: 64 hex characters. |
| `R2_BUCKET` | Variable | The bucket name, for example `cleanerxcode-downloads`. |
| `DOWNLOADS_BASE_URL` | Variable | The bucket's public address over https, without a trailing slash, for example `https://downloads.example.com`. The feed becomes `<DOWNLOADS_BASE_URL>/appcast.xml`. |

In Cloudflare:
1. **R2 › Create bucket.**
2. **Settings › Custom Domains:** connect your domain. The `r2.dev` address works for tests, but it is rate-limited.
3. **R2 › Manage API tokens:** create a token with Object Read & Write limited to this bucket. Cloudflare then shows the token value, the Access Key ID and the Secret Access Key, only once: save the last two. Neither is the token value; the workflow checks their shape before the build and stops at once if one does not fit.

### Analytics and crash reports

| Name | Type | Value |
| --- | --- | --- |
| `HIMETRICA_API_KEY` | Secret | The Himetrica key. Optional: empty turns analytics off. |
| `SENTINEL_DSN` | Secret | The DSN of the Sentinel project `cleanerxcode-macos`. Optional: empty turns crash reports off. Since the 1.1.2 hotfix the Release build ignores it (crash reports are paused until SentinelKit is fixed); keep the secret set on purpose, so turning them back on is a code change only. The DSN can only send events, so it is not a credential; it is a secret only so the build reads it like the other keys. |
| `SENTINEL_AUTH_TOKEN` | Secret | A Sentinel **API token** with the `write` scope (dashboard › Settings › API tokens), for the dSYMs. A [dry run](#dry-run) checks it with a read-only call. Optional: without it the upload is skipped with a warning. |

### Repository settings

- **Labels:** create `release:minor`, `release:major` and `skip-release`.
- **Workflow permissions** (Settings › Actions › General): keep the default "Read repository contents". Each workflow asks for the write access it needs.
- **Protecting `main`:** after publishing, the release pushes a `[skip ci]` commit to `main` with `resources/version.json` (apps 0.7 read it) and `RELEASE_NOTES.md`. A rule that requires pull requests or status checks rejects that push from the default `GITHUB_TOKEN`. Pick one:
  - **No rule on direct pushes:** nothing else to do. Pull requests still show the `CI` check, and the release runs it again before publishing.
  - **With a ruleset on `main`** (Settings › Rules › Rulesets) that requires pull requests and the `CI / Lint, tests and Release build` check: add yourself (or Repository admin) to its bypass list. Then create a fine-grained personal access token limited to this repository with Contents: Read and write, and save it as the secret below.

| Name | Type | Value |
| --- | --- | --- |
| `RELEASE_PUSH_TOKEN` | Secret (optional) | The token that pushes `version.json` when a rule blocks `GITHUB_TOKEN`. It is used only in that step and in the rollback. Fine-grained tokens expire: note the date and renew it before then, or the push fails after the next release. |

`RELEASE_PUSH_TOKEN` is not configured today: `main` has no ruleset, so the default `GITHUB_TOKEN` pushes. Create it only if you add a ruleset.

If that push fails anyway, the release is already out on R2 and GitHub; update `resources/version.json` by hand with the values from the run. The Homebrew cask step does not run after that failure either, so also update the cask by hand ([Homebrew tap](#homebrew-tap)).

### Homebrew tap

`brew install --cask didisouzacosta/tap/cleanerxcode` reads `Casks/cleanerxcode.rb` in [`didisouzacosta/homebrew-tap`](https://github.com/didisouzacosta/homebrew-tap). Each release updates it with `scripts/release/update-homebrew-cask.sh`, as the last publication.

| Name | Type | Value |
| --- | --- | --- |
| `HOMEBREW_TAP_DEPLOY_KEY` | Secret (optional) | The private half of an SSH deploy key with write access to `didisouzacosta/homebrew-tap` only. Only the cask preview (dry run) and the cask update (release) receive it. Without it the release skips the cask with a warning. |

The step:
- downloads `<DOWNLOADS_BASE_URL>/CleanerXcode-X.Y.Z.dmg` and stops if its sha256 differs from the DMG the run built;
- clones the tap over SSH with the key, which lives only in a temporary file (mode 600, removed at the end), against GitHub's pinned host key;
- edits only `version` and `sha256`, and refuses a cask in another format or a newer version than the release's;
- runs `brew audit --cask --online didisouzacosta/tap/cleanerxcode` (after `brew trust`, which Homebrew 7 requires for third-party taps). The audit downloads the DMG and compares the version with the appcast's, which is why it runs after the appcast is published;
- commits `cleanerxcode X.Y.Z` as `github-actions[bot]` and pushes to `main`. If the push is rejected because someone pushed meanwhile, it redoes the edit on the new `main`, up to three times. A cask already at that version and sha256 is left alone.

Any failure turns the step red with a warning and a line in the run's summary, while the job stays green: the release is already out, and the cask keeps the previous version until you fix it by hand (below) or the next release succeeds.

**Create the key** (once):
1. Generate the pair in a temporary folder, with no passphrase (the workflow cannot type one):
   ```bash
   ssh-keygen -t ed25519 -N "" -C "CleanerXcode release -> homebrew-tap" -f homebrew-tap-key
   ```
2. Save the private half as the secret, then delete the file:
   ```bash
   gh secret set HOMEBREW_TAP_DEPLOY_KEY -R didisouzacosta/CleanerXcode < homebrew-tap-key
   ```
3. In `didisouzacosta/homebrew-tap` › Settings › Deploy keys › Add deploy key, paste `homebrew-tap-key.pub`, tick **Allow write access** and save. `gh repo deploy-key add homebrew-tap-key.pub -R didisouzacosta/homebrew-tap -w -t "CleanerXcode release"` does the same, but GitHub then ties the key to the `gh` token's authorization: if that authorization is revoked, the key disappears too.
4. Delete both files and start a [dry run](#dry-run): the preview should say the key authenticates.

**Rotate** it the same way: add the new public key, replace the secret, start a dry run, then delete the old deploy key. **Revoke** it by deleting the deploy key in the tap's settings (and the secret here); releases then skip the cask with a warning.

A deploy key can push anything to the tap, so it could point the cask at another file. Keep it only in this secret. Optionally, protect the tap's `main` with a ruleset that blocks force pushes and deletion (deploy keys still push normal commits).

**Update the cask by hand** (a failed step, or no key):
1. Download the release's DMG from `<DOWNLOADS_BASE_URL>/CleanerXcode-X.Y.Z.dmg` and run `shasum -a 256` on it.
2. In the tap, set `version "X.Y.Z"` and that `sha256` in `Casks/cleanerxcode.rb`.
3. Check it with `brew audit --cask --online didisouzacosta/tap/cleanerxcode` (run `brew trust --cask didisouzacosta/tap/cleanerxcode` first), then commit `cleanerxcode X.Y.Z` and push.

## Stop or undo a release

- **Don't release a merge:** add the `skip-release` label before merging.
- **Undo:** run **Actions › Rollback › Run workflow** on `main` with the version and build to restore. It puts back:
  - that `appcast.xml`;
  - `latest/CleanerXcode.dmg` on R2, which the README downloads;
  - the "Latest" GitHub Release (tag, notes and zip; it has no DMG);
  - `version.json`.

  Sparkle never offers an older build, so people who already installed the bad version keep it until the next release. Ship a fixed patch for them.

  The rollback does not touch the Homebrew cask. To take the bad version out of Homebrew, revert its `cleanerxcode X.Y.Z` commit in `didisouzacosta/homebrew-tap` (`git revert <commit>`, then push). The next release moves the cask forward again.

  The restored feed no longer lists the reverted build. New runs on `main` still get a higher build from the commit count, but re-running an old run (the same commit) could reuse that number: start a new run instead.
- **Several merges in a row:** releases run one at a time. GitHub keeps only one waiting run per group, so if three merges land while a release runs, the middle one is skipped and its changes ship with the next. Its `release:minor` or `release:major` label is lost, so start a run by hand with that bump if it matters. A rollback started while a release waits replaces that waiting release. Dry runs use another queue, so they never replace a release; on `main` they can delay a release's checks by a few minutes.

## Test locally

```bash
python3 -B -m unittest discover -s scripts/release -p 'test_*.py'
```

`-B` keeps `__pycache__` out of the repository.

To preview the cask a release would push, without any credential and without writing to the tap, pass any file in place of the DMG:

```bash
printf test > /tmp/fake.dmg
scripts/release/update-homebrew-cask.sh --version 1.0.5 --dmg /tmp/fake.dmg --url https://example.invalid/x.dmg
```

To try Sparkle on your Mac, set `SPARKLE_FEED_URL` and `SPARKLE_PUBLIC_ED_KEY` in `CleanerXcode/Secrets.xcconfig` and build Release. Debug builds never use Sparkle, because they share the bundle id and would be replaced by the published version.
