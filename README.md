<p align="center">
  <img src="resources/app-icon.png" width="160" alt="CleanerXcode icon" />
</p>

<h1 align="center">CleanerXcode</h1>

<p align="center">Free up the disk space Xcode keeps filling. Free and open source.</p>

<p align="center">
  <a href="https://github.com/didisouzacosta/CleanerXcode/releases/latest"><img src="https://img.shields.io/github/v/release/didisouzacosta/CleanerXcode?label=version&color=blue" alt="Latest version" /></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white" alt="macOS 26 or later" />
  <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License" /></a>
</p>

<p align="center">
  <img src="resources/preview.gif" width="720" alt="CleanerXcode demo: the overview measures the space, the Xcode, User data and Simulators pages list each item, and a cleanup frees 40.4 GB" />
</p>

<p align="center">
  <a href="https://cleanerxcode.adrianosouzacosta.com.br/latest/CleanerXcode.dmg">
    <img src="resources/download-button.png" width="180" alt="Download CleanerXcode" />
  </a>
</p>

<p align="center">
  <a href="https://cleanerxcode.adrianosouzacosta.com.br/">cleanerxcode.adrianosouzacosta.com.br</a>
</p>

---

## What it does

- **See it first:** every item shows its size and its risk, and the Clean button shows the total before anything is removed.
- **Clean in one click:** DerivedData, caches, Archives, Device Support, simulator data, temporary files and more.
- **Stay safe:** risky items start off, ask for confirmation and go to the Trash. You can cancel at any time, and a report shows what was removed, skipped or failed, with Try Again.
- **Manage simulators and runtimes:** remove duplicate or old simulators, delete runtimes, and download the ones your Xcode needs.
- **Menu bar:** see the space you can free and start a cleanup without opening the window.

The [user guide](docs/USER_GUIDE.md) explains each item, its risk and what happens when it is removed.

---

## What's new in 1.0

- **A new window:** a sidebar with the Overview, a page for each section (Xcode, Simulators, Temporary files, User data), Simulators and runtimes, and Settings.
- **A native cleanup engine:** no shell scripts. Each item says its risk, and only safe items are on by default.
- **Download runtimes:** pick iOS, watchOS, tvOS or visionOS, choose an earlier version to test on older systems, and follow the progress and the time left.
- **Live size in the menu bar:** it updates a few seconds after a build or an archive changes the folders.
- **English, Brazilian Portuguese and Simplified Chinese.**
- **Privacy first:** anonymous statistics that you can turn off, and crash reports without paths, names or exact sizes.

---

## Requirements

| macOS | Xcode | Price |
| --- | --- | --- |
| 26 or later | Any installed version | Free |

---

## Install

### Download

1. [Download CleanerXcode](https://cleanerxcode.adrianosouzacosta.com.br/latest/CleanerXcode.dmg).
2. Open the DMG and drag CleanerXcode to Applications.

### Homebrew

CleanerXcode is in the [didisouzacosta/tap](https://github.com/didisouzacosta/homebrew-tap) tap. With [Homebrew](https://brew.sh) installed, run:

```bash
brew install --cask didisouzacosta/tap/cleanerxcode
```

Homebrew adds the tap and installs the app in Applications. To remove the app, along with its caches and preferences:

```bash
brew uninstall --zap --cask cleanerxcode
```

### Updates

CleanerXcode updates itself: it checks for new versions once a day and installs them after you confirm. You can also use CleanerXcode › Check for Updates…, and turn the automatic checks off in Settings › General. This also applies when you install with Homebrew, so you don't need `brew upgrade`.

---

## Free and open source

- No ads, accounts or paid features.
- All the code is on GitHub under the [MIT license](LICENSE). Issues and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).
- [Donations](https://buy.stripe.com/4gM6oI9L8eNX6A99gWaEE01) are optional and help keep the project going.
- Only the analytics and crash-reporting keys stay out of the repository. A build without them works fully and sends nothing.

---

## Privacy

No sign-in and no personal data. Anonymous usage statistics (you can turn them off in Settings) and crash reports never include file paths, names or exact sizes. Details in [PRIVACY.md](docs/PRIVACY.md).

---

## Thanks

Dedicated to my son Orlando and my wife Gisele. Thanks to [Lesley](https://github.com/lesleyandrez) and [Nic](https://github.com/ngimelliUW) for all the help.
