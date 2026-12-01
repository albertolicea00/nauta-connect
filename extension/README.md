<div align="center">

<img src="../icon.svg" width="96" alt="NautaConnect logo"/>

# NautaConnect for Chrome & Firefox

**Open the official portal and check your Nauta session from the toolbar.**

![Chrome](https://img.shields.io/badge/Chrome-MV3-4285F4?logo=googlechrome&logoColor=white)
![Firefox](https://img.shields.io/badge/Firefox-115%2B-FF7139?logo=firefoxbrowser&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)
![UI](https://img.shields.io/badge/UI-Espa%C3%B1ol%20%7C%20English-00CCFF)
![No dependencies](https://img.shields.io/badge/dependencies-zero-000066)
![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen)

</div>

---

Click NautaConnect to open or focus the official ETECSA portal. Sign in and
disconnect using the controls on that page. While the session page stays
open, the toolbar popup shows the state and any time values visible there,
including sessions started directly in the browser.

The extension reads the page with a content script. The language preference
is stored locally. Chrome and Firefox share the same JavaScript.

## Install

**Chrome / Chromium / Edge / Brave**
1. Download the latest `nautaconnect-v0.1.0-chrome.zip` from [Releases](../../releases) and unzip it (or clone this repo).
2. Open `chrome://extensions`, enable **Developer mode**, click **Load unpacked**, pick the folder.

**Firefox**
1. Download `nautaconnect-v0.1.0-firefox.zip` from [Releases](../../releases).
2. Open `about:debugging#/runtime/this-firefox` → **Load Temporary Add-on** → pick the zip.

Then click the NautaConnect icon and choose **Open Nauta portal**. Sign in on the official page. Store listings are on the roadmap.

Everything technical — protocol, architecture, packaging — lives in **[SPECS.md](SPECS.md)**.

## Roadmap

- [x] Open the portal and read session state and visible timers
- [ ] Chrome Web Store & Firefox Add-ons listings
- [ ] Notifications before your time runs out
- [ ] [nauta.cu](https://www.nauta.cu/) user portal integration — balance, recharges and transfers from the popup

## Sister projects

NautaConnect is a family of small native apps, one per platform, no shared bloat:

- **[nautaconnect-macos](https://github.com/albertolicea00/nautaconnect-macos)** — native menu bar app for macOS
- **[nautaconnect-windows](https://github.com/albertolicea00/nautaconnect-windows)** — native system-tray app for Windows

## Contributing

Bugs, ideas and PRs are very welcome — see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Disclaimer

NautaConnect is an independent open-source project. It is **not** affiliated with, endorsed by, or supported by ETECSA. It simply automates the same requests your browser already makes against the official portal. Use it with your own account, at your own risk.

## License

Licensed under the [MIT](../LICENSE) License.
