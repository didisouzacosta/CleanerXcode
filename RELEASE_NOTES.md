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
