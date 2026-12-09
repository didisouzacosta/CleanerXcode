# v1.1.3 - Build 281

• Report crashes again, with the fixed SDK (1.1.3)

Crash and error reports are back. Version 1.1.2 had paused them because the crash reporting SDK froze the window on "Clean" in 1.1.1. The SDK is fixed (SentinelKit 0.2.1), so this version sends them again, as described in [PRIVACY.md](docs/PRIVACY.md). Anonymous usage statistics are unchanged.

One behavior to know: if the app hits an internal error while handling a click or a menu command, it now closes instead of carrying on in an unknown state. That crash is reported the next time you open the app.

## What changes
• **App:** Release builds start Sentinel again (environment `production`) whenever `SENTINEL_DSN` is set; the 1.1.2 `isDebug` guard is gone.
• **SDK:** `sentinel-ios` exact version 0.2.1 (`1fd51d3`, didisouzacosta/sentinel-ios#3). It removes the hook on `-[NSApplication reportException:]` that froze 1.1.1 and replaces no AppKit method. `NSApplicationCrashOnExceptions` stays a registered default, so an exception AppKit catches in its event loop ends the app; that crash now arrives only through MetricKit, without breadcrumbs or tags.
• **Tests:** `releaseBuildWithADSNStartsSentinelInTheProductionEnvironment` (failed on the 1.1.2 code, passes now) and `releaseBuildWithoutADSNKeepsSentinelOff`.
• **Docs:** `PRIVACY.md` (1.1.2 was the only paused version; event-loop exceptions and native crashes come from MetricKit, without breadcrumbs), `RELEASE.md`, the guide (with the post-release check and contingency) and the brief.

## Validation
• **Cause:** isolated by bisection in signed Release builds of v1.1.1 (hardened runtime, real bundle id and DSN): only the `reportException:` hook froze "Clean", even though it was never called.
• **This branch:** locally signed Release build (Apple Development, hardened runtime `flags=0x10000(runtime)`, real bundle id and DSN, Sentinel running): tapping "Clean" worked. `strings` finds no `reportException` in the binary.
• **Tests:** full suite 1154 passed, 0 failed. **Lint:** 0 violations. **Release build:** no warnings in `CleanerXcode/Sources`.
• **Review:** Manager review (AGENTS.md, level 2) asked to record the validation faithfully, add the post-release check and gate the merge on 1.1.2; done, and the re-review approved.
• **Not validated:** the notarized Developer ID artifact (this Mac has no Developer ID, and the dry run keeps no artifact), and MetricKit delivering crashes for the Developer ID app.

## Before merging (gate)
• [ ] The tag `v1.1.2` exists (release run 48363581962 finished). The version comes from the latest tag: merged earlier, this would ship as 1.1.2 with crash reports on, and `PRIVACY.md` would be wrong. If 1.1.2 is abandoned, rewrite the 1.1.2 sentences in `PRIVACY.md`, the guide, the brief and the test comment first, and review again.

## After merging
• [ ] Install 1.1.3 (Sparkle or DMG) and tap "Clean". If it freezes: run `rollback.yml` (it does not uninstall 1.1.3; Sparkle never downgrades) and ship a patch with Sentinel off in Release right away.
• [ ] Confirm the first Release events reach Sentinel's `production` environment.

Merging without a label publishes a **patch** release (1.1.3, once 1.1.2 is out).

🤖 Generated with [Claude Code](https://claude.com/claude-code)


# v1.1.2 - Build 279

• Fix the freeze when tapping Clean (1.1.2)

Version 1.1.1 could freeze the window right after you tapped **Clean**. This version fixes it.

To do that, crash and error reports are **paused** in the version you download: it sends none. They come back once the crash reporting SDK is fixed. Anonymous usage statistics are unchanged and can still be turned off in Settings › General › Privacy.

## What changes
• **App:** Release builds use `NullErrorReporter` even when `SENTINEL_DSN` is set, so SentinelKit 0.2.0 is never started. Debug builds with a DSN still start Sentinel.
• **Tests:** `releaseBuildKeepsSentinelOffEvenWithADSN` (written first, failed before the change) and `debugBuildWithoutADSNKeepsSentinelOff` (the no-DSN case now runs in Debug, where it still matters).
• **Docs:** `PRIVACY.md`, `RELEASE.md`, the guide and the brief say Release reports are paused since 1.1.2, and that Release comes back only with a fixed `sentinel-ios` checked on the Developer ID build.
• **`SENTINEL_DSN` secret:** kept on purpose. Release ignores it, so turning reports back on is a code change only. The dSYM upload does not depend on it (it reads the URL from `.sentryclirc`).

## Validation
• **Reproduced and fixed locally.** Two Release builds, both signed (Apple Development, hardened runtime `flags=0x10000(runtime)`) with the real bundle id and DSN; tapping Clean in the window:
  - `v1.1.1` unchanged: froze (no input handled after the tap);
  - this branch: cleaned normally and kept responding.
• **Tests:** full suite 1153/0; focused `AppContainerTests` and `ErrorReportingConfigurationTests` passed again after the review fixes. One earlier full run hit the known flaky `FSEventsChangeWatcherTests` timeout (real FSEvents), which passed in isolation.
• **Lint:** 0 violations. **Release build:** no warnings in the changed code.
• **Review:** Manager review (AGENTS.md, level 2) asked for the signed-build check, the doc updates and the no-DSN test; all done, and the re-review approved.
• **Not validated:** the notarized Developer ID artifact, which only exists after merge.

## After merging
• [ ] Download the 1.1.2 DMG, open the window, tap Clean and let it finish. If it freezes, run `rollback.yml` to 1.1.0 (267).
• [ ] Follow-up: the Settings text and the README still suggest crash reports are sent (needs pt-BR and zh-Hans strings).

Merging without a label publishes a **patch** release (1.1.2).

🤖 Generated with [Claude Code](https://claude.com/claude-code)


# v1.1.1 - Build 276

• Report crashes to the self-hosted Sentinel instead of Sentry (C43)

Phase 3 and the Sentinel part of phase 4 of `.ai/plans/2026-11-27-analytics-umami-sentinel.md` (Kaneo C43). Umami (phases 1A/1B) is not part of this PR; Himetrica stays.

## What changes
• **SDK:** `sentry-cocoa` 9.32.0 is replaced by `sentinel-ios` 0.2.0 (`SentinelKit`, no dependencies). `Sentry.framework` leaves the bundle.
• **Reporter:** `SentinelErrorReporter` sends the same `cleanup_partial_failure` event (same tags and extras, counts as text) and the same `cleanup` breadcrumbs. Crashes go whenever a DSN is set (D4).
• **Sanitizer:** `DiagnosticsSanitizer` is the `beforeSend`. It turns home paths into `~`, replaces temporary paths and truncates long text, in the message, tags, extras, fingerprint, breadcrumbs, exception values and frames. SentinelKit collects no user, host name, hardware hash or sessions.
• **DSN:** `SENTINEL_DSN` replaces `SENTRY_DSN`. It must carry the key and the project id, the same rules SentinelKit applies; otherwise the app keeps `NullErrorReporter`.
• **Crash test (Debug only):** launching with `-SentinelCrashTest exception|fatal` crashes the app 3 s after launch, to check crashes end to end. It is absent from Release; `nm` finds no symbol.
• **Release:**
  - dSYMs go to the Sentinel project `cleanerxcode-macos` (`.sentryclirc`) with `--wait-for 600`;
  - then `debug-files/check` confirms every UUID, with the token sent to curl through stdin;
  - CI secrets are now `SENTINEL_DSN` and `SENTINEL_AUTH_TOKEN`;
  - the dry run checks the token with `sentry-cli info` and warns when the DSN is missing.
• **Docs:** `PRIVACY.md`, `RELEASE.md`, the guide, the brief and the plan.

## Validation
• **Tests:** full suite 896/896; lint 0 violations; Release build with no warnings.
• **Exception crash (Debug build with the DSN):** `-SentinelCrashTest exception` arrived in Sentinel on the next launch, with function names, and with no `/Users/` path or user name.
• **Native crash (same build):** `-SentinelCrashTest fatal` arrived through MetricKit, with addresses only, because Sentinel does not symbolicate yet.
• **Not validated:** this was a Debug build, not a notarized Developer ID one, so MetricKit delivery on the distributed build has not been checked.
• **Review:** Manager review (AGENTS.md, level 2) found one blocking issue, a DSN without the key or the project id; it is fixed and the re-review closed it. Seven optional suggestions were applied.

## Before merging (gate)
• [x] `SENTINEL_DSN` secret created.
• [x] Release dry run on this branch is green ("Check the Sentinel token"): run 48144229835, after pointing sentry-cli at Sentinel through `SENTRY_URL` (the first run, 48141958065, sent the token to sentry.io and got 401).
• [ ] After the first release: `debug-files/check` reports every dSYM UUID as found. Then the owner deletes the old `SENTRY_DSN` and `SENTRY_AUTH_TOKEN` secrets.

Merging without a label publishes a **patch** release.

🤖 Generated with [Claude Code](https://claude.com/claude-code)



# v1.1.0 - Build 267

• Merge pull request #23 from didisouzacosta/feature/zh-hans

Add Simplified Chinese (zh-Hans) to the app (C49)

# v1.0.4 - Build 253

• Keep unused repository files out of the app bundle (C46)

## Summary
`resources/` was a synchronized folder of the `CleanerXcode` target, so `app-icon.png`, `preview.gif` (~5 MB), `download-button.png` and `version.json` were copied into `CleanerXcode.app/Contents/Resources`. The target's Resources phase also copied the root `README.md` and `RELEASE_NOTES.md`.

Nothing reads any of them from the bundle:
• `version.json`: the app fetches it from GitHub (`VERSION_FILE_URL`); `release.yml` and `rollback.yml` edit the repository copy.
• `RELEASE_NOTES.md`: `release.yml` edits the repository copy; the Sparkle notes come from the PR.
• Images: the README and the site point at them by repository path.
• `make-dmg.sh` uses `Contents/Resources/AppIcon.icns`, which comes from `AppIcon.icon` and is still there.

## Change
• `resources` leaves the target's `fileSystemSynchronizedGroups`; `README.md` and `RELEASE_NOTES.md` leave the Resources phase. No file moved; all still show in the navigator.
• New `Tests/App/AppBundleResourcesTests.swift`: the app bundle has none of the six files (positive control: the bundle is the `.app` and has `AppIcon.icns`).

## Validation
• Release build with exclusive DerivedData. `Contents/Resources` before: 10 entries. After: `AppIcon.icns`, `Assets.car`, `en.lproj`, `pt-BR.lproj`. App: 30 MB → 25 MB.
• New test failed before the change (6 of 6) and passes after it. The full suite passes: 884 tests, 1113 cases, 0 failures.
• `scripts/lint-swift.sh`: 0 violations.
• Manager review (AGENTS.md, Level 1): approved, no blocking findings.

Not exercised: a real Release workflow run (signing, notarization, Sparkle). The check that the workflow does not use these files was done by reading it.

**Release:** no label means this merge publishes a patch release (1.0.4) through Sparkle. Add `skip-release` if you'd rather ship it with the next change.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


# v1.0.3 - Build 250

• Merge branch 'brand/manual-de-marca': new brand and app icon (C44, C45)

C44 adds the "Espaço liberado" brand manual and vector files in docs/brand.
C45 switches the app icon to an Icon Composer document, the menu bar label
to the brand's template symbol, and the README and site icons to the new
logo.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>


# v1.0.2 - Build 244

• Merge pull request #17 from didisouzacosta/release/dmg-layout

Give the installer disk image a designed window

# v1.0.1 - Build 230

• Keep the DMG only on R2 (C42)

The README downloads latest/CleanerXcode.dmg from R2, and the GitHub
Release now carries only the tag, the notes and the Sparkle zip.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>


# v1.0.0

• A new window with a sidebar: the Overview, a page for each section (Xcode, Simulators, Temporary files, User data), Simulators and runtimes, and Settings.
• A native cleanup engine without shell scripts: each item shows its risk, only safe items are on by default, risky ones ask first and go to the Trash. Cancel at any time; the report offers Try Again.
• Download simulator runtimes for the selected Xcode, including earlier versions, with progress and time left.
• The menu bar size updates live after builds and archives.
• In-app updates with Sparkle: signed updates, release notes and a daily check you can turn off.
• English and Brazilian Portuguese.
• Replace Firebase and all Google frameworks with Himetrica usage statistics: no personal data, paths, names or exact sizes; events carry a random installation ID and a session ID. An opt-out switch is in Settings.
• Replace Crashlytics with Sentry crash and error reporting: home folder paths become `~`, temporary paths, user and computer names and the hardware-derived device hash are removed before sending, and session tracking is off.

# v0.7.0 - Build 114

• Run application like agent.
• Simplyfing cleaner status logic.

# v0.6.0 - Build 113

• Returning with Firebase Analytics.
• Improving Cleaner and Free Up Space calculation tasks.
• Fixing bug for cleanup action not working after any error.

# v0.5.1 - Build 112

• Fixing calculating free up space error.

# v0.5.0 - Build 111

• Remove Firebase and integrate with Mixpanel.

# v0.4.0 - Build 110

• Implement unit tests for CleanerStore, UpdateStore, Constants, Preferences, Analytics, StoragedValue and more.
• Improve navigation between screens using enum instead of boolean property.
• The state management of StateValue rethinked.

# v0.3.0 - Build 108

• Display if has updates.
• Improve consume of button improving the reusable.

# v0.2.0 - Build 107

• Launching at login.
• Adding launch at login preference in settings view.
• Update app icon.

# v0.1.1 - Build 106

• Update app icon.
• Update release notes.
• Improve free up space and used space state management using StateValue component.

# v0.1.0 - Build 105

• Adding hover effect in all buttons.
• Improving cleaner button action animation, adding a better effect on finished the clear.
• Improving the logic of clear.
• Fixing localization.

# v0.1.0 - Build 104

• Improving clear button animations.

# v0.1.0 - Build 103

• Display free up space in toolbar menu.
• Display free up space in clear button action.
• Display free up space in each clean option inside of settings.
• Add preference to display free up space in toolbar menu.
• Move social links to main view.
• Improve button action animation.
