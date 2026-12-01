<div align="center">

<img src="../icon.svg" width="96" alt="NautaConnect logo"/>

# NautaConnect for Windows

**Connect, disconnect and track your Nauta session — right from the system tray.**

![Platform](https://img.shields.io/badge/platform-Windows%207%2B-000066)
![C++](https://img.shields.io/badge/C%2B%2B-17-00599C?logo=cplusplus&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)
![UI](https://img.shields.io/badge/UI-Espa%C3%B1ol%20%7C%20English-00CCFF)
![Size](https://img.shields.io/badge/binary-%3C%201%20MB-brightgreen)
![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen)

</div>

---

If you use the internet in Cuba, you know the ritual: open the ETECSA captive portal, log in, browse… and pray you never close that tab. Because if you do, there is no logout button anymore — and your precious hours keep burning.

**NautaConnect fixes that.** It lives quietly in your system tray and gives you the whole Nauta session lifecycle in one click:

- 🔌 **One-click connect & disconnect** — no browser, no tabs, no portal roulette.
- ⏱ **Live session timer** — in the flyout and the tray tooltip, always one glance away.
- ⌛ **Remaining time at a glance** — queries your account's leftover hours directly from the portal.
- 🔐 **Your password stays in the Windows Credential Manager** — never in plain text files, never logged.
- 🌐 **Español e inglés** — the app speaks both, switch anytime in Settings.
- 🪶 **Native and portable** — a Win32 tray app and its bundled Go CLI. Extract both executables into the same folder.

> Works with **Nauta Hogar** and **Nauta WiFi** accounts on any ETECSA network that authenticates through [secure.etecsa.net](https://secure.etecsa.net:8443/).

## Install

1. Download `nautaconnect-v0.1.0-windows-amd64.exe.zip` from the GitHub release. Extract `nautaconnect-v0.1.0-windows-amd64.exe.zip` and keep `nautaconnect.exe` and `nauta.exe` together. The tray app uses the bundled CLI and shares its session with terminal commands. For a local build, see [SPECS.md](SPECS.md).
2. Put it anywhere (it's portable) and run it.
3. Right-click the ⤳ tray icon → **Settings…**, enter your `usuario@nauta.com.cu` credentials, done.

Building from source, the portal protocol, architecture and everything technical lives in **[SPECS.md](SPECS.md)**.

## Roadmap

- [x] Connect / disconnect / session timer / remaining time
- [ ] Notifications before your time runs out
- [ ] [nauta.cu](https://www.nauta.cu/) user portal integration — account balance, recharges and transfers without leaving the tray
- [ ] Start with Windows (optional)

## Sister projects

NautaConnect is a family of small native apps, one per platform, no shared bloat:

- **[nautaconnect-macos](https://github.com/albertolicea00/nautaconnect-macos)** — native menu bar app for macOS
- **[nautaconnect-extension](https://github.com/albertolicea00/nautaconnect-extension)** — Chrome & Firefox extension

## Contributing

Bugs, ideas and PRs are very welcome — see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Disclaimer

NautaConnect is an independent open-source project. It is **not** affiliated with, endorsed by, or supported by ETECSA. It simply automates the same requests your browser makes against the official portal. Use it with your own account, at your own risk.

## License

Licensed under the [MIT](../LICENSE) License.
