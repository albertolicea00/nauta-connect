<div align="center">

<img src="../icon.svg" width="96" alt="NautaConnect logo"/>

# NautaConnect for macOS

**Connect, disconnect and track your Nauta session — right from the menu bar.**

![Platform](https://img.shields.io/badge/platform-macOS%2012%2B-000066)
![Swift](https://img.shields.io/badge/Swift-5.7-F05138?logo=swift&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)
![UI](https://img.shields.io/badge/UI-Espa%C3%B1ol%20%7C%20English-00CCFF)
![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen)

</div>

---

If you use the internet in Cuba, you know the ritual: open the ETECSA captive portal, log in, browse… and pray you never close that tab. Because if you do, there is no logout button anymore — and your precious hours keep burning.

**NautaConnect fixes that.** It lives quietly in your menu bar and gives you the whole Nauta session lifecycle in one click:

- 🔌 **One-click connect & disconnect** — no browser, no tabs, no portal roulette.
- ⏱ **Optional session timer in the menu bar** — choose an icon-only view in Settings.
- ⌛ **Remaining time at a glance** — queries your account's leftover hours directly from the portal.
- 🔐 **Your password stays in the macOS Keychain** — never in plain text, never logged, never sent anywhere but ETECSA.
- 🌐 **Español e inglés** — the app speaks both, switch anytime in Settings.
- 🪶 **Native menu bar app** — AppKit interface with the Go CLI bundled inside.

> Works with **Nauta Hogar** and **Nauta WiFi** accounts on any ETECSA network that authenticates through [secure.etecsa.net](https://secure.etecsa.net:8443/).

## Install

1. Download the DMG for Apple silicon (`arm64`) or Intel (`amd64`) from the [GitHub releases](https://github.com/albertolicea00/nauta-connect/releases).
2. Open the DMG and drag NautaConnect into Applications.
3. Click the Home Wi-Fi icon in your menu bar, open **Settings…**, enter your `usuario@nauta.com.cu` credentials, done.

In Settings, use **Account** to manage the stored password, **Appearance** to choose the menu bar icon and timer visibility, and **General** to change the language, set the retry limit, or enable launch at login on macOS 13 or later. The app and the Go CLI share one session, so you can connect from the menu and disconnect from a terminal.

For temporary portal failures, the menu shows the current attempt and a
countdown to the next one. Choose **Cancel Connection** to stop retrying.

If you connected through a browser, copy the full page source of the
portal's active session page. Then choose **Import Browser Session…** in the
menu bar and enter the username for that session.

To use the bundled CLI from your shell, open the **Terminal** tab in Settings.
Select `nauta`, `nautaconnect`, or both, then choose **Install Selected Aliases…**.
After confirming the change to your zsh configuration, open a new Terminal window.
Both command names support `up`, `login`, and `connect`. The alias points to the current location of
the app, so place the app in its final folder before enabling it.

To build locally, install Swift and Go, then run from the repository root:

```sh
./macos/scripts/build-app.sh
open macos/dist/NautaConnect.app
```

See [SPECS.md](SPECS.md) for architecture and testing.

## Roadmap

- [x] Connect / disconnect / session timer / remaining time
- [ ] Notifications before your time runs out
- [ ] [nauta.cu](https://www.nauta.cu/) user portal integration — account balance, recharges and transfers without leaving the menu bar
- [ ] Auto-detection of Nauta networks

## Sister projects

NautaConnect is a family of small native apps, one per platform, no shared bloat:

- **[nautaconnect-windows](https://github.com/albertolicea00/nautaconnect-windows)** — native system-tray app for Windows
- **[nautaconnect-extension](https://github.com/albertolicea00/nautaconnect--extension)** — Chrome & Firefox extension

## Contributing

Bugs, ideas and PRs are very welcome — see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Disclaimer

NautaConnect is an independent open-source project. It is **not** affiliated with, endorsed by, or supported by ETECSA. It simply automates the same requests your browser makes against the official portal. Use it with your own account, at your own risk.

## License

Licensed under the [MIT](../LICENSE) License.
