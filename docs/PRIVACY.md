# Privacy

CleanerXcode never asks for your name, email or an account, and never requires sign-in.

## Usage statistics (Himetrica)

- Release builds configured with a Himetrica key send usage statistics through [Himetrica](https://www.himetrica.com):
  - which cleanup categories ran and the result;
  - a coarse freed-space range (for example "1-10GB");
  - taps on the social, donate and update links.
- Each event also carries a random installation ID and a session ID created by the Himetrica SDK, plus the app and macOS versions. These IDs are not linked to your hardware, Apple ID or name.
- Like any web request, Himetrica sees the connection's IP address.
- Usage statistics never include file paths, file names, simulator names, hardware identifiers or exact sizes.
- **Turn it off** in Settings › General › Privacy, "Send anonymous usage statistics" (on by default).

## Crash and error reports (Sentinel, self-hosted)

- Version 1.1.2 sent no crash or error reports, because the SentinelKit SDK in 1.1.1 froze the window on "Clean". Since 1.1.3 the SDK is fixed and reports are sent again, as described below.
- Builds configured with a Sentinel DSN send crash reports to the project's own [Sentinel](https://github.com/didisouzacosta/sentinel-lab) server, which runs on Cloudflare (`sentinel.adrianosouzacosta.com.br`). No third-party crash service receives them.
- A crash is sent the next time you open the app: an uncaught exception is written down when it happens, unless it is thrown while the app handles a click, a menu command or another event; that one, like a native crash, comes from the crash report macOS hands to the app (MetricKit).
- When a cleanup fails, they also send one summary report with the failed categories and error types, and counts.
- Every report the app writes itself carries the items below; a crash that comes from MetricKit carries only the stack and the technical context:
  - the app's recent steps, as breadcrumbs: preferences restored, cleanup started and finished, and a failed update check or login item migration;
  - the technical context the SentinelKit SDK attaches: the app's bundle ID, name, version and build, the Mac model identifier (for example `Mac14,2`), architecture and memory size, and the macOS version and build;
  - for a crash, the stack and the load addresses of the binaries in it (the app's and the system's), so stack traces can be read.
- Before a report leaves your Mac:
  - paths inside your home folder become `~/…`;
  - temporary paths are replaced.
- The SDK collects no user name, computer name, hardware identifier, installation ID or session tracking. Like any web request, the server sees the connection's IP address.
- Crash reports are not covered by the "Send anonymous usage statistics" switch: a build with a DSN always sends them.

## Builds from source

The Himetrica key and the Sentinel DSN live in the git-ignored `CleanerXcode/Secrets.xcconfig`. A build without that file works fully and sends nothing.

## Other network requests

- To check for updates, the app reads its update feed (`appcast.xml`) from the project's download server: when the window opens, once a day, and when you choose Check for Updates…. The request carries the app and macOS versions in its user agent and nothing about you; the system profile that the update framework (Sparkle) can send is turned off. Builds without the update settings read [`resources/version.json`](../resources/version.json) from GitHub instead.
- Downloading a runtime runs Apple's own `xcodebuild -downloadPlatform`, which talks only to Apple.
- When you open "Download runtimes", at most once a day, the app reads Apple's public catalog of simulator runtimes from `devimages-cdn.apple.com`, to list the earlier versions. The request carries no data about you and no cookies; like any web request, Apple sees the connection's IP address. The list is kept in the app's caches folder.
